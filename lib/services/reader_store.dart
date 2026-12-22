import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../app/app_theme.dart';
import '../app/app_language.dart';
import '../models/record.dart';
import '../models/section.dart';
import 'native_platform.dart';
import 'offline_recitation.dart';
import 'offline_tafsir.dart';
import 'quran_search.dart';

class ReaderStore extends ChangeNotifier {
  Record settings = {};
  List<Section> surahs = [];
  List<Section> paras = [];
  List<Record> bookmarks = [];
  Set<int?> bookmarkedIds = {};
  final _bookmarkChanges = <int>{};
  final _notes = <int, String>{};
  final offlineRecitation = OfflineRecitation();
  final offlineTafsir = OfflineTafsir();
  AppLanguage language = AppLanguage.english;
  bool needsAppLanguage = false;
  int tasbih = 0;
  int _savedTasbih = 0;
  Future<void>? _tasbihWrite;
  String? tasbihStone;
  static const _defaultQuickAccess = [18, 36, 55, 56, 67, 109, 112, 113, 114];
  List<int> _quickAccess = _defaultQuickAccess;

  List<int> get quickAccessIds => _quickAccess;

  late final Future<List<Record>> reciters = rootBundle
      .loadString('assets/qari.txt')
      .then((source) {
        final data = jsonDecode(source) as Map<String, dynamic>;
        return records(data['data'])
            .where((item) => field(item, 'englishName').isNotEmpty)
            .toList(growable: false);
      });

  AppAppearance get appearance =>
      AppAppearance.fromSetting(number(settings, 'dark_mode'));
  int get translation => number(settings, 'translation') ?? 1;
  TafsirEdition get tafsirEdition => language == AppLanguage.arabic
      ? TafsirEdition.arabic
      : TafsirEdition.forTranslation(translation);
  bool get showTranslation => number(settings, 'show_translation') != 0;

  String visibleTranslation(Record verse) =>
      showTranslation ? field(verse, 'translation') : '';
  int get font => switch (number(settings, 'font')) {
    3 || 4 || 6 || 7 || 8 || 9 || 10 || 11 || null => 1,
    final value => value,
  };

  String get arabicFontFamily => switch (font) {
    1 => 'NoorHidayat',
    2 => 'NoorHira',
    5 => 'NooreHuda',
    _ => 'Arabic',
  };

  // Some Quranic marks are absent from the supplied typefaces.
  List<String>? get arabicFontFallback => switch (font) {
    5 => const ['NoorHidayat', 'Arabic'],
    _ => null,
  };

  double get arabicSize =>
      (number(settings, 'arabic_font_size') ?? 32).clamp(1, 60).toDouble();
  double get translationSize =>
      (number(settings, 'trans_font_size') ?? 22).clamp(1, 60).toDouble();
  String get reciter => field(settings, 'recitation', 'ar.alafasy');

  Future<void> load() async {
    final data = (await NativePlatform.channel.invokeMethod<Record>(
      'bootstrap',
    ))!;
    settings = data['settings'] as Record;
    language = AppLanguage.fromCode(data['appLanguage']);
    needsAppLanguage = data['needsAppLanguage'] == true;
    surahs = records(data['surahs']).map(Section.new).toList(growable: false);
    final savedShortcuts = data['quickAccess'];
    final surahIds = surahs.map((section) => section.id).toSet();
    _quickAccess = List.unmodifiable(
      (savedShortcuts is List
              ? savedShortcuts.whereType<int>()
              : _defaultQuickAccess)
          .where(surahIds.contains)
          .toSet(),
    );
    paras = records(data['paras'])
        .map((row) => Section(row, isPara: true))
        .toList(growable: false);
    _setBookmarks(data['bookmarks']);
    _notes.clear();
    if (data['notes'] case final List<dynamic> notes) {
      for (final row in records(notes)) {
        final id = number(row, 'ayah_id');
        if (id != null) _notes[id] = field(row, 'body');
      }
    }
    tasbih = _savedTasbih = data['tasbih'] as int;
    tasbihStone = data['tasbihStone'] as String?;
    notifyListeners();
  }

  Future<void> saveAppLanguage(AppLanguage selected) async {
    // Apply the default only on entry. Keep later manual choices on restart.
    if (selected == AppLanguage.arabic &&
        selected != language &&
        showTranslation) {
      await save('translation', 0);
    }
    await NativePlatform.channel.invokeMethod<void>('saveAppLanguage', {
      'code': selected.code,
    });
    language = selected;
    needsAppLanguage = false;
    notifyListeners();
  }

  Future<List<Record>> verses(Section section) async => records(
    await NativePlatform.channel.invokeMethod<List<Object?>>('verses', {
      'id': section.id,
      'para': section.isPara,
      'translation': translation,
    }),
  );

  Future<List<IndexedAyah>> searchCorpus(int translation) async {
    final verses = await NativePlatform.channel.invokeMethod<List<Object?>>(
      'searchCorpus',
      {'translation': translation},
    );
    return compute(indexQuranCorpus, records(verses));
  }

  Future<void> saveQuickAccess(List<int> ids) async {
    final next = List<int>.unmodifiable(ids.toSet());
    await NativePlatform.channel.invokeMethod<void>('saveQuickAccess', {
      'ids': next,
    });
    _quickAccess = next;
    notifyListeners();
  }

  Future<void> save(String key, Object value) async {
    settings = (await NativePlatform.channel.invokeMethod<Record>(
      'saveSetting',
      {'key': key, 'value': value},
    ))!;
    notifyListeners();
  }

  Future<void> markLastRead(Section section, Record verse) async {
    settings = (await NativePlatform.channel.invokeMethod<Record>(
      'saveLastRead',
      {
        'name': section.savedName,
        'section': section.id,
        'type': section.type,
        'verses': section.verses,
        'ayah': number(verse, 'aya'),
        'verseId': number(verse, 'id'),
      },
    ))!;
    notifyListeners();
  }

  Future<void> addBookmark(Section section, Record verse) async {
    _setBookmarks(
      await NativePlatform.channel.invokeMethod<List<Object?>>('addBookmark', {
        'id': number(verse, 'id'),
        'name': section.savedName,
        'verse': field(verse, 'arabic'),
        'translation': field(verse, 'translation'),
      }),
    );
    notifyListeners();
  }

  Future<void> toggleBookmark(Section section, Record verse) async {
    final id = number(verse, 'id');
    if (id == null || !_bookmarkChanges.add(id)) return;
    try {
      if (bookmarkedIds.contains(id)) {
        await deleteBookmark(id, byAyah: true);
      } else {
        await addBookmark(section, verse);
      }
    } finally {
      _bookmarkChanges.remove(id);
    }
  }

  Future<void> deleteBookmark(int id, {bool byAyah = false}) async {
    _setBookmarks(
      await NativePlatform.channel.invokeMethod<List<Object?>>(
        'deleteBookmark',
        {byAyah ? 'ayahId' : 'id': id},
      ),
    );
    notifyListeners();
  }

  String? noteFor(int ayahId) => _notes[ayahId];

  Future<void> saveAyahNote(int ayahId, String value) async {
    final body = value.trim();
    await NativePlatform.channel.invokeMethod<void>('saveAyahNote', {
      'id': ayahId,
      'body': body,
    });
    if (body.isEmpty) {
      _notes.remove(ayahId);
    } else {
      _notes[ayahId] = body;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    offlineRecitation.dispose();
    offlineTafsir.dispose();
    super.dispose();
  }

  void _setBookmarks(Object? value) {
    bookmarks = records(value);
    bookmarkedIds = bookmarks.map((row) => number(row, 'ayah_no')).toSet();
  }

  Future<void> setTasbih(int value) {
    tasbih = value;
    final pending =
        _tasbihWrite ??
        (_savedTasbih == value
            ? Future<void>.value()
            : (_tasbihWrite = _writeTasbih()));
    notifyListeners();
    return pending;
  }

  Future<void> _writeTasbih() async {
    try {
      while (_savedTasbih != tasbih) {
        final target = tasbih;
        try {
          await NativePlatform.channel.invokeMethod<int>('setTasbih', {
            'value': target,
          });
          _savedTasbih = target;
        } catch (_) {
          if (target != tasbih) continue;
          tasbih = _savedTasbih;
          notifyListeners();
          rethrow;
        }
      }
    } finally {
      _tasbihWrite = null;
    }
  }

  Future<void> setTasbihStone(String value) async {
    await NativePlatform.channel.invokeMethod<void>('setTasbihStone', {
      'value': value,
    });
    tasbihStone = value;
    notifyListeners();
  }

  Section? lastSection() {
    final id = number(settings, 'ind');
    if (id == null) return null;
    final options = field(settings, 'surah_name').startsWith('Para ')
        ? paras
        : surahs;
    return options.where((item) => item.id == id).firstOrNull;
  }
}
