import 'dart:io';

import 'package:flutter/foundation.dart';

import 'http_json.dart';
import 'native_platform.dart';

typedef DownloadProgress = ({
  int available,
  int total,
  int percent,
  bool active,
  bool failed,
});

Future<String> offlineContentDirectory() async =>
    (await NativePlatform.channel.invokeMethod<String>('recitationDirectory'))!;

Future<Map<int, Set<Uri>>> recitationTracks(
  String reciter,
  int surah, {
  HttpClient? client,
}) async {
  final data = await fetchJson(
    Uri.https('api.alquran.cloud', '/v1/surah/$surah/$reciter'),
    client: client,
  );
  final edition = data['data'] as Map<String, dynamic>;
  return {
    for (final track in (edition['ayahs'] as List).cast<Map<String, dynamic>>())
      if (track['number'] case final int id)
        id:
            [
                  track['audio'],
                  if (track['audioSecondary'] case final List mirrors)
                    ...mirrors,
                ]
                .whereType<String>()
                .map(Uri.tryParse)
                .whereType<Uri>()
                .where((uri) => uri.scheme == 'https' && uri.host.isNotEmpty)
                .toSet(),
  };
}

class OfflineRecitation extends ChangeNotifier {
  OfflineRecitation({Future<String> Function()? directory})
    : _directory = directory ?? offlineContentDirectory;

  final Future<String> Function() _directory;
  Future<String>? _root;
  final _jobs = <(String, int), _Download>{};
  final _saved = <(String, int), DownloadProgress>{};
  bool _disposed = false;

  static const _timeout = Duration(seconds: 20);
  static final _edition = RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._-]*$');

  Future<Directory> _folder(String reciter, int surah) async {
    if (!_edition.hasMatch(reciter) || surah < 1 || surah > 114) {
      throw ArgumentError('Invalid recitation');
    }
    _root ??= _directory();
    try {
      return Directory('${await _root!}/$reciter/$surah');
    } catch (_) {
      _root = null;
      rethrow;
    }
  }

  Future<Uri?> audio(String reciter, int surah, int ayah) async {
    final folder = await _folder(reciter, surah);
    final file = File('${folder.path}/$ayah.mp3');
    return await file.exists() ? file.uri : null;
  }

  Future<int> available(String reciter, int surah, Set<int> ayahs) async {
    final folder = await _folder(reciter, surah);
    if (!await folder.exists()) return 0;
    var count = 0;
    await for (final entity in folder.list(followLinks: false)) {
      if (entity is! File || !entity.path.endsWith('.mp3')) continue;
      final filename = entity.uri.pathSegments.last;
      final id = int.tryParse(filename.substring(0, filename.length - 4));
      if (ayahs.contains(id)) count++;
    }
    return count;
  }

  DownloadProgress? progress(String reciter, int surah) =>
      _jobs[(reciter, surah)]?.progress ?? _saved[(reciter, surah)];

  Future<void> inspect(String reciter, int surah, Set<int> ayahs) async {
    final key = (reciter, surah);
    if (ayahs.isEmpty || progress(reciter, surah) != null) return;
    final count = await available(reciter, surah, ayahs);
    if (_disposed) return;
    _saved.putIfAbsent(
      key,
      () => (
        available: count,
        total: ayahs.length,
        percent: count * 100 ~/ ayahs.length,
        active: false,
        failed: false,
      ),
    );
    _update();
  }

  Future<void> download(String reciter, int surah, Set<int> ayahs) async {
    final key = (reciter, surah);
    if (_disposed || ayahs.isEmpty || _jobs[key]?.active == true) return;
    final job = _Download(ayahs.length);
    _jobs[key] = job;
    _update();

    try {
      final folder = await _folder(reciter, surah);
      await folder.create(recursive: true);
      final missing = <int>[];
      for (final ayah in ayahs) {
        if (await File('${folder.path}/$ayah.mp3').exists()) {
          job.available++;
        } else {
          missing.add(ayah);
        }
      }
      _update();
      if (missing.isEmpty || job.cancelled) return;

      final tracks = await recitationTracks(reciter, surah, client: job.client);
      if (job.cancelled) return;
      for (final ayah in missing) {
        if (job.cancelled) break;
        final file = File('${folder.path}/$ayah.mp3');
        final saved = await _downloadAyah(job, file, tracks[ayah] ?? const {});
        if (!saved) break;
        job.available++;
        job.fraction = 0;
        _update();
      }
    } catch (_) {
      job.failed = !job.cancelled;
    } finally {
      job.client.close(force: true);
      job.active = false;
      job.fraction = 0;
      _update();
    }
  }

  Future<bool> _downloadAyah(_Download job, File file, Set<Uri> urls) async {
    final partial = File('${file.path}.part');
    try {
      for (final url in urls) {
        if (job.cancelled) return false;
        try {
          final request = await job.client.getUrl(url).timeout(_timeout);
          final response = await request.close().timeout(_timeout);
          final type = response.headers.contentType?.mimeType;
          if (response.statusCode != HttpStatus.ok ||
              (type != null &&
                  !type.startsWith('audio/') &&
                  type != 'application/octet-stream')) {
            await response.timeout(_timeout).drain<void>();
            throw const HttpException('Could not fetch audio');
          }
          var received = 0;
          final output = await partial.open(mode: FileMode.write);
          try {
            await for (final chunk in response.timeout(_timeout)) {
              if (job.cancelled) return false;
              await output.writeFrom(chunk);
              received += chunk.length;
              if (response.contentLength > 0) {
                final before = job.percent;
                job.fraction = (received / response.contentLength).clamp(
                  0,
                  .99,
                );
                if (job.percent != before) _update();
              }
            }
          } finally {
            await output.close();
          }
          if (job.cancelled) return false;
          if (received == 0 ||
              (response.contentLength >= 0 &&
                  received != response.contentLength)) {
            throw const HttpException('Incomplete audio');
          }
          await partial.rename(file.path);
          return true;
        } catch (_) {
          job.fraction = 0;
        }
      }
      if (job.cancelled) return false;
      throw HttpException('Missing Ayah audio', uri: urls.firstOrNull);
    } finally {
      if (await partial.exists()) await partial.delete();
    }
  }

  void cancel(String reciter, int surah) => _jobs[(reciter, surah)]?.cancel();

  Future<void> remove(String reciter, int surah) async {
    final key = (reciter, surah);
    if (_jobs[key]?.active == true) return;
    final folder = await _folder(reciter, surah);
    if (await folder.exists()) await folder.delete(recursive: true);
    _jobs.remove(key);
    _saved.remove(key);
    _update();
  }

  void _update() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final job in _jobs.values) {
      job.cancel();
    }
    super.dispose();
  }
}

class _Download {
  _Download(this.total);

  final int total;
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
  int available = 0;
  double fraction = 0;
  bool active = true;
  bool failed = false;
  bool cancelled = false;

  int get percent => ((available + fraction) * 100 / total).floor();

  DownloadProgress get progress => (
    available: available,
    total: total,
    percent: percent,
    active: active,
    failed: failed,
  );

  void cancel() {
    cancelled = true;
    client.close(force: true);
  }
}
