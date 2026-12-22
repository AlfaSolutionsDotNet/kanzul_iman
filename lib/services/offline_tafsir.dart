import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'http_json.dart';
import 'offline_recitation.dart';

enum TafsirEdition {
  urdu(160, 'Urdu'),
  bengali(164, 'Bengali'),
  english(169, 'English'),
  arabic(14, 'Arabic');

  const TafsirEdition(this.id, this.language);

  final int id;
  final String language;

  static TafsirEdition forTranslation(int translation) => switch (translation) {
    1 => urdu,
    3 => bengali,
    _ => english,
  };
}

class OfflineTafsir extends ChangeNotifier {
  OfflineTafsir({Future<String> Function()? directory, this._fetch = fetchJson})
    : _directory = directory ?? offlineContentDirectory;

  final Future<String> Function() _directory;
  final Future<Map<String, dynamic>> Function(Uri, {HttpClient? client}) _fetch;
  final _progress = <(TafsirEdition, int), DownloadProgress>{};
  final _downloads = <(TafsirEdition, int), HttpClient>{};
  final _paused = <(TafsirEdition, int)>{};
  Future<String>? _root;
  ((TafsirEdition, int), Map<int, String>)? _cached;
  int _cacheVersion = 0;
  bool _disposed = false;

  Future<File> _file(TafsirEdition edition, int surah) async {
    _root ??= _directory();
    try {
      return File('${await _root!}/tafsir/${edition.id}/$surah.json');
    } catch (_) {
      _root = null;
      rethrow;
    }
  }

  Future<Map<int, String>> _saved(TafsirEdition edition, int surah) async {
    final key = (edition, surah);
    final cached = _cached;
    if (cached?.$1 == key) return cached!.$2;
    final version = _cacheVersion;
    final file = await _file(edition, surah);
    if (!await file.exists()) return const {};
    try {
      final contents = await compute(_decode, await file.readAsString());
      if (version == _cacheVersion) _cached = (key, contents);
      return contents;
    } on FileSystemException {
      return const {};
    } on FormatException {
      return const {};
    }
  }

  Future<({String text, bool offline})> read(
    TafsirEdition edition,
    int surah,
    int ayah,
  ) async {
    final saved = await _saved(
      edition,
      surah,
    ).catchError((Object _) => <int, String>{});
    if (saved[ayah] case final String text) {
      return (text: text, offline: true);
    }
    final row = await _fetchAyah(edition, surah, ayah);
    return (text: _text(row), offline: false);
  }

  DownloadProgress? progress(TafsirEdition edition, int surah) =>
      _progress[(edition, surah)];

  Future<void> inspect(TafsirEdition edition, int surah, Set<int> ayahs) async {
    final key = (edition, surah);
    if (ayahs.isEmpty || _progress.containsKey(key)) return;
    final saved = await _saved(edition, surah);
    if (_progress.containsKey(key)) return;
    _update(key, ayahs.where(saved.containsKey).length, ayahs.length);
  }

  Future<void> download(
    TafsirEdition edition,
    int surah,
    Set<int> ayahs,
  ) async {
    final key = (edition, surah);
    if (_disposed || ayahs.isEmpty || _downloads.containsKey(key)) return;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12);
    _downloads[key] = client;
    _paused.remove(key);
    var previous = 0;
    final texts = <int, String>{};
    var failed = false;
    _update(key, _progress[key]?.available ?? 0, ayahs.length, active: true);
    try {
      final saved = await _saved(edition, surah);
      texts.addEntries(
        saved.entries.where((entry) => ayahs.contains(entry.key)),
      );
      previous = texts.length;
      if (texts.length < ayahs.length && !_paused.contains(key)) {
        await _downloadChapter(key, ayahs, texts, client);
      }
    } catch (_) {
      failed = !_paused.contains(key);
    } finally {
      client.close(force: true);
      var count = previous;
      try {
        if (texts.length > previous) {
          final file = await _file(edition, surah);
          await file.parent.create(recursive: true);
          final temporary = File('${file.path}.part');
          await temporary.writeAsString(
            await compute(_encode, texts),
            flush: true,
          );
          await temporary.rename(file.path);
          _cacheVersion++;
          _cached = (key, texts);
          count = texts.length;
        }
      } catch (_) {
        failed = true;
      }
      _downloads.remove(key);
      _paused.remove(key);
      _update(key, count, ayahs.length, failed: failed);
    }
  }

  Future<void> _downloadChapter(
    (TafsirEdition, int) key,
    Set<int> ayahs,
    Map<int, String> texts,
    HttpClient client,
  ) async {
    final (edition, surah) = key;
    int? page = 1;
    while (page != null && !_paused.contains(key)) {
      final data = await _fetch(
        _endpoint(edition, 'by_chapter/$surah', {
          'per_page': '50',
          'page': '$page',
        }),
        client: client,
      );
      for (final row
          in (data['tafsirs'] as List).whereType<Map<String, dynamic>>()) {
        final ayah = _ayahNumber(row['verse_key'], surah);
        if (ayah == null || !ayahs.contains(ayah) || texts.containsKey(ayah)) {
          continue;
        }
        final text = _text(row);
        if (text.isNotEmpty) texts[ayah] = text;
      }
      _update(key, texts.length, ayahs.length, active: true);
      final next = (data['pagination'] as Map?)?['next_page'] as int?;
      page = next != null && next > page ? next : null;
    }
    for (final ayah in ayahs) {
      if (_paused.contains(key)) break;
      if (texts.containsKey(ayah)) continue;
      final row = await _fetchAyah(edition, surah, ayah, client: client);
      final passage = _text(row);
      if (passage.isEmpty) throw const FormatException('Empty Tafsir passage');
      texts[ayah] = passage;
      // A single passage may explain several Ayahs. Use only source-provided keys.
      if (row['verses'] case final Map verses) {
        for (final verse in verses.keys) {
          final covered = _ayahNumber(verse, surah);
          if (covered != null && ayahs.contains(covered)) {
            texts.putIfAbsent(covered, () => passage);
          }
        }
      }
      _update(key, texts.length, ayahs.length, active: true);
    }
  }

  void pause(TafsirEdition edition, int surah) {
    final key = (edition, surah);
    if (_downloads[key] case final HttpClient client) {
      _paused.add(key);
      client.close(force: true);
    }
  }

  Future<void> remove(TafsirEdition edition, int surah) async {
    final key = (edition, surah);
    if (_downloads.containsKey(key)) return;
    final file = await _file(edition, surah);
    if (await file.exists()) await file.delete();
    _cacheVersion++;
    if (_cached?.$1 == key) _cached = null;
    _progress.remove(key);
    if (!_disposed) notifyListeners();
  }

  Future<Map<String, dynamic>> _fetchAyah(
    TafsirEdition edition,
    int surah,
    int ayah, {
    HttpClient? client,
  }) async {
    final data = await _fetch(
      _endpoint(edition, 'by_ayah/$surah:$ayah'),
      client: client,
    );
    return data['tafsir'] as Map<String, dynamic>;
  }

  static Uri _endpoint(
    TafsirEdition edition,
    String path, [
    Map<String, String>? query,
  ]) => Uri.https(
    'api.qurancdn.com',
    '/api/v4/tafsirs/${edition.id}/$path',
    query,
  );

  static int? _ayahNumber(Object? key, int surah) {
    final prefix = '$surah:';
    return key is String && key.startsWith(prefix)
        ? int.tryParse(key.substring(prefix.length))
        : null;
  }

  static String _text(Map<String, dynamic> row) =>
      (row['text'] as String? ?? '')
          .replaceAll(
            RegExp(r'<(?:br\s*/?|/p|/h[1-6])>', caseSensitive: false),
            '\n\n',
          )
          .replaceAll(RegExp(r'<[^>]*>'), '')
          .replaceAll('&nbsp;', ' ')
          .replaceAll('&quot;', '"')
          .replaceAll('&#39;', "'")
          .replaceAll('&amp;', '&')
          .trim();

  static String _encode(Map<int, String> passages) {
    final unique = <String, int>{};
    final ayahs = {
      for (final entry in passages.entries)
        '${entry.key}': unique.putIfAbsent(entry.value, () => unique.length),
    };
    return jsonEncode({'text': unique.keys.toList(), 'ayahs': ayahs});
  }

  static Map<int, String> _decode(String source) {
    final data = jsonDecode(source);
    if (data is! Map || data['text'] is! List || data['ayahs'] is! Map) {
      throw const FormatException('Invalid Tafsir file');
    }
    final text = data['text'] as List;
    final passages = <int, String>{};
    for (final entry in (data['ayahs'] as Map).entries) {
      final ayah = int.tryParse(entry.key.toString());
      final index = entry.value;
      if (ayah != null && index is int && index >= 0 && index < text.length) {
        if (text[index] case final String passage) passages[ayah] = passage;
      }
    }
    return passages;
  }

  void _update(
    (TafsirEdition, int) key,
    int count,
    int total, {
    bool active = false,
    bool failed = false,
  }) {
    if (_disposed) return;
    _progress[key] = (
      available: count,
      total: total,
      percent: active && count == total ? 99 : count * 100 ~/ total,
      active: active,
      failed: failed,
    );
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final key in _downloads.keys) {
      pause(key.$1, key.$2);
    }
    super.dispose();
  }
}
