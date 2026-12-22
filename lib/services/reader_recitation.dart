import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/record.dart';
import 'http_json.dart';
import 'native_platform.dart';
import 'offline_recitation.dart';

enum RecitationState { idle, loading, playing, paused, failed, complete }

class ReaderRecitation extends ChangeNotifier {
  ReaderRecitation(this.offline);

  final OfflineRecitation offline;
  List<Record> _verses = const [];
  int _index = 0;
  int _token = 0;
  int _surah = 0;
  String _reciter = '';
  bool _fullSurah = false;
  bool _submitted = false;
  bool _disposed = false;
  int _controlRevision = 0;
  RecitationState _state = RecitationState.idle;
  HttpClient? _client;
  Future<Map<int, Set<Uri>>>? _catalog;

  RecitationState get state => _state;
  bool get fullSurah => _fullSurah;
  int get total => _verses.length;
  bool get canGoBack => _index > 0 && _state != RecitationState.complete;
  bool get canGoNext => _index + 1 < total;
  int get position => _index + 1;
  Record? get current => switch (_state) {
    RecitationState.idle || RecitationState.complete => null,
    RecitationState.failed when !_fullSurah => null,
    _ => _verses[_index],
  };
  int? get currentId => current == null ? null : number(current!, 'id');

  void start(
    List<Record> verses, {
    required int surah,
    required String reciter,
    required bool fullSurah,
  }) {
    if (verses.isEmpty) return;
    _closeConnection();
    _verses = verses;
    _surah = surah;
    _reciter = reciter;
    _fullSurah = fullSurah;
    unawaited(_playAt(0));
  }

  void select(Record verse) {
    if (!_fullSurah) return;
    final id = number(verse, 'id');
    final index = _verses.indexWhere(
      (candidate) => number(candidate, 'id') == id,
    );
    if (index >= 0) unawaited(_playAt(index));
  }

  void previous() {
    if (canGoBack) {
      unawaited(_playAt(_index - 1, paused: _state == RecitationState.paused));
    }
  }

  void next() {
    if (canGoNext) {
      unawaited(_playAt(_index + 1, paused: _state == RecitationState.paused));
    }
  }

  void toggle() {
    switch (_state) {
      case RecitationState.loading || RecitationState.playing:
        _setPaused(true);
      case RecitationState.paused:
        _setPaused(false);
      case RecitationState.failed:
        unawaited(_playAt(_index));
      case RecitationState.complete:
        unawaited(_playAt(0));
      case RecitationState.idle:
        break;
    }
  }

  void handleStatus(Record event) {
    if (_disposed || !_submitted || number(event, 'token') != _token) return;
    switch (field(event, 'state')) {
      case 'playing':
        if (_state == RecitationState.loading) _update(RecitationState.playing);
      case 'ended':
        _submitted = false;
        if (_fullSurah && canGoNext) {
          unawaited(
            _playAt(
              _index + 1,
              paused: _state == RecitationState.paused,
              continuing: true,
            ),
          );
        } else if (_fullSurah) {
          _closeConnection();
          _update(RecitationState.complete);
        } else {
          _clear();
        }
      case 'error':
        _submitted = false;
        _update(RecitationState.failed);
    }
  }

  void _setPaused(bool paused) {
    final token = _token;
    final revision = ++_controlRevision;
    _update(paused ? RecitationState.paused : RecitationState.loading);
    if (!_submitted) return;
    unawaited(
      NativePlatform.channel
          .invokeMethod<void>('setRecitationPaused', {
            'token': token,
            'paused': paused,
          })
          .catchError((Object _) {
            if (_isCurrent(token) && revision == _controlRevision) _fail();
          }),
    );
  }

  Future<void> _playAt(
    int index, {
    bool paused = false,
    bool continuing = false,
  }) async {
    final token = ++_token;
    _index = index;
    _submitted = false;
    final verse = _verses[index];
    final reciter = _reciter;
    final surah = number(verse, 'sura') ?? _surah;
    final id = number(verse, 'id')!;
    _update(paused ? RecitationState.paused : RecitationState.loading);
    try {
      if (!continuing) await NativePlatform.channel.invokeMethod<void>('stop');
      if (!_isCurrent(token)) return;
      var url = await offline
          .audio(reciter, surah, id)
          .catchError((Object _) => null);
      if (!_isCurrent(token)) return;
      if (url == null && _fullSurah) {
        final catalog = _catalog ??= recitationTracks(
          reciter,
          surah,
          client: _connection,
        );
        try {
          url = (await catalog)[id]?.firstOrNull;
        } catch (_) {
          if (_isCurrent(token) && identical(_catalog, catalog)) {
            _catalog = null;
          }
        }
      }
      if (!_isCurrent(token)) return;
      if (url == null) {
        final data = await fetchJson(
          Uri.https('api.alquran.cloud', '/v1/ayah/$id/$reciter'),
          client: _connection,
        );
        final track = (data['data'] as Map<String, dynamic>)['audio'] as String;
        url = Uri.parse(track).replace(scheme: 'https');
      }
      if (!_isCurrent(token)) return;
      _submitted = true;
      await NativePlatform.channel.invokeMethod<void>('play', {
        'url': url.toString(),
        'token': token,
        'paused': _state == RecitationState.paused,
        'keepSession': _fullSurah && canGoNext,
      });
    } catch (_) {
      if (_isCurrent(token)) _fail();
    }
  }

  bool _isCurrent(int token) => !_disposed && token == _token;

  HttpClient get _connection =>
      _client ??= HttpClient()..connectionTimeout = const Duration(seconds: 12);

  void _closeConnection() {
    _client?.close(force: true);
    _client = null;
    _catalog = null;
  }

  void _fail() {
    _submitted = false;
    unawaited(_stopNative());
    _update(RecitationState.failed);
  }

  void _clear() {
    _token++;
    _closeConnection();
    _verses = const [];
    _fullSurah = false;
    _submitted = false;
    _update(RecitationState.idle);
  }

  void stop() {
    _clear();
    unawaited(_stopNative());
  }

  Future<void> _stopNative() => NativePlatform.channel
      .invokeMethod<void>('stop')
      .catchError((Object _) {});

  void _update(RecitationState state) {
    _state = state;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    stop();
    super.dispose();
  }
}
