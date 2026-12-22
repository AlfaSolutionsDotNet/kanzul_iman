import 'dart:math' as math;

import '../models/record.dart';

final _arabicMarks = RegExp(
  r'[\u0610-\u061a\u0640\u064b-\u065f\u0670\u06d6-\u06ed\u08d3-\u08ff\ufeff]',
);
final _wordCharacter = RegExp(r'[\p{L}\p{N}\p{M}]', unicode: true);
final _verseNumber = RegExp(r'﴿[^﴾]*﴾');

String _fold(String letter) {
  final code = letter.runes.single;
  if (code >= 0x660 && code <= 0x669) return '${code - 0x660}';
  if (code >= 0x6f0 && code <= 0x6f9) return '${code - 0x6f0}';
  if (code >= 0x966 && code <= 0x96f) return '${code - 0x966}';
  if (code >= 0x9e6 && code <= 0x9ef) return '${code - 0x9e6}';
  return switch (letter) {
    'أ' || 'إ' || 'آ' || 'ٱ' => 'ا',
    'ے' || 'ی' || 'ى' => 'ي',
    'ک' => 'ك',
    'ہ' || 'ھ' => 'ه',
    _ => letter.toLowerCase(),
  };
}

String normalizeQuranSearch(
  String source, {
  List<int>? positions,
  bool keepDaggerAlef = false,
}) {
  final buffer = StringBuffer();
  var offset = 0;
  int? separator;
  for (final rune in source.runes) {
    final letter = String.fromCharCode(rune);
    final start = offset;
    offset += letter.length;
    if (_arabicMarks.hasMatch(letter) && !(keepDaggerAlef && rune == 0x670)) {
      continue;
    }
    if (!_wordCharacter.hasMatch(letter)) {
      if (buffer.isNotEmpty) separator ??= start;
      continue;
    }
    if (separator != null) {
      buffer.write(' ');
      positions?.add(separator);
      separator = null;
    }
    final folded = _fold(letter);
    buffer.write(folded);
    if (positions != null) {
      for (var i = 0; i < folded.length; i++) {
        positions.add(start);
      }
    }
  }
  return buffer.toString();
}

final _arabicLetters = RegExp(r'[ء-ي]');
const _daggerAlef = '\u0670';

RegExp _arabicSearchPattern(String text) => RegExp(
  text.split('').map((letter) {
    if (letter == ' ') return ' ';
    return '${letter == 'ا' ? '[ا$_daggerAlef]' : RegExp.escape(letter)}$_daggerAlef*';
  }).join(),
);

String quranSearchName(String text) =>
    normalizeQuranSearch(text).replaceAll(' ', '');

(int, int)? quranSearchReference(String query) {
  final match = RegExp(
    r'^\s*([\p{Nd}]+)\s*[:：]\s*([\p{Nd}]+)\s*$',
    unicode: true,
  ).firstMatch(query);
  if (match == null) return null;
  final surah = int.tryParse(normalizeQuranSearch(match[1]!));
  final ayah = int.tryParse(normalizeQuranSearch(match[2]!));
  return surah == null || ayah == null ? null : (surah, ayah);
}

enum QuranSearchScope { all, sections, arabic, translation }

class IndexedAyah {
  IndexedAyah(Record verse)
    : id = number(verse, 'id')!,
      surah = number(verse, 'sura')!,
      aya = number(verse, 'aya')!,
      arabic = field(verse, 'arabic').replaceAll(_verseNumber, '').trim(),
      translation = field(verse, 'translation').trim() {
    arabicIndex = normalizeQuranSearch(arabic, keepDaggerAlef: true);
    translationIndex = normalizeQuranSearch(translation);
  }

  final int id;
  final int surah;
  final int aya;
  final String arabic;
  final String translation;
  late final String arabicIndex;
  late final String translationIndex;
}

List<IndexedAyah> indexQuranCorpus(List<Record> verses) =>
    verses.map(IndexedAyah.new).toList(growable: false);

typedef AyahMatch = ({IndexedAyah ayah, bool arabic, bool translation});

List<AyahMatch> searchQuranCorpus(
  List<IndexedAyah> corpus,
  String query,
  QuranSearchScope scope,
) {
  final reference = quranSearchReference(query);
  if (reference != null) {
    return [
      for (final ayah in corpus)
        if (ayah.surah == reference.$1 && ayah.aya == reference.$2)
          (ayah: ayah, arabic: true, translation: ayah.translation.isNotEmpty),
    ];
  }

  final phrase = normalizeQuranSearch(query);
  if (phrase.length < 2) return [];
  final terms = phrase.split(' ').toSet();
  final arabicTerms = terms.map(_arabicSearchPattern).toList(growable: false);
  final arabicPhrase = _arabicSearchPattern(phrase);
  final searchArabic =
      scope != QuranSearchScope.translation && _arabicLetters.hasMatch(phrase);
  final phraseHits = <AyahMatch>[];
  final otherHits = <AyahMatch>[];
  for (final ayah in corpus) {
    final arabic =
        searchArabic &&
        arabicTerms.every((term) => term.hasMatch(ayah.arabicIndex));
    final translation =
        scope != QuranSearchScope.arabic &&
        terms.every(ayah.translationIndex.contains);
    if (!arabic && !translation) continue;
    final hits =
        (arabic && arabicPhrase.hasMatch(ayah.arabicIndex)) ||
            (translation && ayah.translationIndex.contains(phrase))
        ? phraseHits
        : otherHits;
    hits.add((ayah: ayah, arabic: arabic, translation: translation));
  }
  return phraseHits..addAll(otherHits);
}

/// Original text segments keep diacritics and spacing intact after matching.
List<({String text, bool match})> searchExcerpt(
  String source,
  String query, {
  bool compact = true,
  bool name = false,
}) {
  final positions = <int>[];
  final phrase = normalizeQuranSearch(query);
  final useArabicPattern = !name && _arabicLetters.hasMatch(phrase);
  final normalized = normalizeQuranSearch(
    source,
    positions: positions,
    keepDaggerAlef: useArabicPattern,
  );
  if (phrase.isEmpty || positions.isEmpty) {
    return [(text: source, match: false)];
  }
  bool containsPhrase(String text) => useArabicPattern
      ? _arabicSearchPattern(text).hasMatch(normalized)
      : normalized.contains(text);
  final terms = containsPhrase(phrase) ? [phrase] : phrase.split(' ').toSet();
  final ranges = <(int, int)>[];
  if (name) {
    final squashed = normalized.replaceAll(' ', '');
    final index = squashed.indexOf(phrase.replaceAll(' ', ''));
    if (index >= 0) {
      final letters = [
        for (var i = 0; i < normalized.length; i++)
          if (normalized[i] != ' ') positions[i],
      ];
      final end = index + phrase.replaceAll(' ', '').length;
      ranges.add((
        letters[index],
        end < letters.length ? letters[end] : source.length,
      ));
    }
  } else {
    for (final term in terms) {
      final pattern = useArabicPattern
          ? _arabicSearchPattern(term)
          : RegExp(RegExp.escape(term));
      for (final match in pattern.allMatches(normalized)) {
        ranges.add((
          positions[match.start],
          match.end < positions.length ? positions[match.end] : source.length,
        ));
      }
    }
  }
  ranges.sort((a, b) => a.$1.compareTo(b.$1));
  var start = 0;
  var end = source.length;
  if (compact && source.length > 210) {
    final first = ranges.isEmpty ? 0 : ranges.first.$1;
    if (first > 55) {
      final boundary = source.indexOf(' ', first - 55);
      if (boundary >= 0 && boundary < first) start = boundary + 1;
    }
    final limit = math.max(start + 210, ranges.isEmpty ? 0 : ranges.first.$2);
    if (limit < source.length) {
      final boundary = source.indexOf(' ', limit);
      if (boundary >= 0) end = boundary;
    }
  }
  final parts = <({String text, bool match})>[
    if (start > 0) (text: '… ', match: false),
  ];
  var cursor = start;
  for (var i = 0; i < ranges.length; i++) {
    final (left, right) = ranges[i];
    if (left >= end) break;
    final from = math.max(start, left);
    if (from > cursor) {
      parts.add((text: source.substring(cursor, from), match: false));
    }
    var to = math.min(end, right);
    while (i + 1 < ranges.length && ranges[i + 1].$1 <= to) {
      to = math.min(end, math.max(to, ranges[++i].$2));
    }
    if (to > cursor) {
      parts.add((
        text: source.substring(math.max(cursor, from), to),
        match: true,
      ));
      cursor = to;
    }
  }
  if (cursor < end) {
    parts.add((text: source.substring(cursor, end), match: false));
  }
  if (end < source.length) parts.add((text: ' …', match: false));
  return parts;
}
