import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_language.dart';
import '../models/section.dart';
import '../services/quran_search.dart';
import '../services/reader_store.dart';
import '../widgets/home_page_header.dart';
import '../widgets/home_surface.dart';
import '../widgets/section_card.dart';
import 'reader_screen.dart';

class QuranSearchScreen extends StatefulWidget {
  const QuranSearchScreen({required this.store, super.key});

  final ReaderStore store;

  @override
  State<QuranSearchScreen> createState() => _QuranSearchScreenState();
}

class _QuranSearchScreenState extends State<QuranSearchScreen> {
  final _query = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;
  late final _sections = [...widget.store.surahs, ...widget.store.paras];
  late final _surahs = {
    for (final surah in widget.store.surahs) surah.id: surah,
  };
  QuranSearchScope _scope = QuranSearchScope.all;
  Future<List<IndexedAyah>>? _corpus;
  int? _translation;
  int get _activeTranslation =>
      widget.store.showTranslation ? widget.store.translation : 0;
  String _search = '';
  int _limit = 30;
  int _request = 0;
  bool _loading = false;
  bool _failed = false;
  List<Section> _sectionHits = [];
  List<AyahMatch> _ayahHits = [];

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _edit(String _) {
    _debounce?.cancel();
    _request++;
    if (_query.text.trim().isEmpty) {
      _find();
    } else {
      _debounce = Timer(const Duration(milliseconds: 240), _find);
    }
  }

  Future<void> _find() async {
    _debounce?.cancel();
    final request = ++_request;
    final query = _query.text.trim();
    final name = quranSearchName(query);
    final reference = quranSearchReference(query);
    final sections =
        _scope == QuranSearchScope.all || _scope == QuranSearchScope.sections;
    final fetchAyahs =
        _scope != QuranSearchScope.sections &&
        (reference != null || normalizeQuranSearch(query).length >= 2);
    setState(() {
      _search = query;
      _limit = 30;
      _loading = fetchAyahs;
      _failed = false;
      _ayahHits = [];
      _sectionHits = !sections || reference != null || name.isEmpty
          ? []
          : _sections
                .where(
                  (section) =>
                      quranSearchName(section.title).contains(name) ||
                      quranSearchName(section.arabic).contains(name) ||
                      name == '${section.id}' ||
                      (section.isPara && name == 'para${section.id}'),
                )
                .toList();
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    if (!fetchAyahs) return;

    final translation = _activeTranslation;
    if (_translation != translation) {
      _translation = translation;
      _corpus = null;
    }
    final corpus = _corpus ??= widget.store.searchCorpus(translation);
    try {
      final rows = await corpus;
      if (!mounted || request != _request) return;
      final args = (rows, query, _scope);
      final hits = rows.length < 500
          ? _searchIndex(args)
          : await compute(_searchIndex, args);
      if (!mounted || request != _request) return;
      setState(() {
        _ayahHits = hits
            .where((match) => _surahs.containsKey(match.ayah.surah))
            .toList();
        _loading = false;
      });
    } catch (_) {
      if (_corpus == corpus) _corpus = null;
      if (!mounted || request != _request) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _open(Section section, {int? verseId}) async {
    FocusScope.of(context).unfocus();
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ReaderScreen(
          store: widget.store,
          section: section,
          verseId: verseId,
        ),
      ),
    );
    if (mounted && _translation != null && _translation != _activeTranslation) {
      if (!widget.store.showTranslation &&
          _scope == QuranSearchScope.translation) {
        _scope = QuranSearchScope.all;
      }
      _corpus = null;
      await _find();
    }
  }

  void _clear() {
    _query.clear();
    _find();
  }

  String _scopeLabel(BuildContext context, QuranSearchScope scope) =>
      context.ui(switch (scope) {
        QuranSearchScope.all => 'All',
        QuranSearchScope.sections => 'Surah and Para',
        QuranSearchScope.arabic => 'Arabic',
        QuranSearchScope.translation => 'Translation',
      });

  Widget _highlight(
    String text, {
    bool compact = true,
    bool name = false,
    TextDirection? direction,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Text.rich(
      TextSpan(
        children: [
          for (final part in searchExcerpt(
            text,
            _search,
            compact: compact,
            name: name,
          ))
            TextSpan(
              text: part.text,
              style: part.match
                  ? TextStyle(
                      backgroundColor: colors.secondaryContainer,
                      color: colors.onSecondaryContainer,
                      fontWeight: FontWeight.w600,
                    )
                  : null,
            ),
        ],
      ),
      textDirection: direction,
    );
  }

  Widget _resultCard({
    required VoidCallback onTap,
    required List<Widget> children,
  }) => HomeSurface(
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );

  Widget _sectionResult(Section section) {
    if (_search.isEmpty) {
      return SectionCard(section: section, onTap: () => _open(section));
    }
    return _resultCard(
      onTap: () => _open(section),
      children: [
        _highlight(context.sectionTitle(section), compact: false, name: true),
        if (section.arabic.isNotEmpty)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: _highlight(
              section.arabic,
              compact: false,
              name: true,
              direction: TextDirection.rtl,
            ),
          ),
      ],
    );
  }

  Widget _ayahResult(BuildContext context, AyahMatch hit) {
    final verse = hit.ayah;
    final section = _surahs[verse.surah]!;
    final translation = _translation ?? widget.store.translation;
    return _resultCard(
      onTap: () => _open(section, verseId: verse.id),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${context.sectionTitle(section)} · ${context.ui('Ayah {0}', verse.aya)}',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            const Icon(Icons.chevron_right, size: 20),
          ],
        ),
        if (hit.arabic) ...[
          const SizedBox(height: 8),
          DefaultTextStyle.merge(
            style: TextStyle(
              fontFamily: widget.store.arabicFontFamily,
              fontFamilyFallback: widget.store.arabicFontFallback,
              fontSize: 22,
            ),
            child: _highlight(verse.arabic, direction: TextDirection.rtl),
          ),
        ],
        if (hit.translation) ...[
          const SizedBox(height: 8),
          DefaultTextStyle.merge(
            style: TextStyle(
              fontFamily: switch (translation) {
                2 => 'NotoSansDevanagari',
                3 => 'NotoSansBengali',
                4 => 'Poppins',
                _ => 'NotoNastaliqUrdu',
              },
            ),
            child: _highlight(
              verse.translation,
              direction: translation == 1
                  ? TextDirection.rtl
                  : TextDirection.ltr,
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final blank = _search.isEmpty;
    final sections =
        blank &&
            (_scope == QuranSearchScope.all ||
                _scope == QuranSearchScope.sections)
        ? _sections
        : _sectionHits;
    final count = sections.length + _ayahHits.length;
    final visible = count.clamp(0, _limit);
    final translation = context.ui(switch (widget.store.translation) {
      2 => 'Hindi',
      3 => 'Bengali',
      4 => 'English',
      _ => 'Urdu',
    });

    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: CustomScrollView(
              controller: _scroll,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        HomePageHeader(
                          title: context.ui('Search Quran'),
                          onBack: () => Navigator.pop(context),
                          artwork: const Icon(
                            Icons.manage_search_outlined,
                            color: Colors.white,
                            size: 43,
                          ),
                        ),
                        const SizedBox(height: 12),
                        HomeSurface(
                          child: TextField(
                            controller: _query,
                            autofocus: true,
                            textInputAction: TextInputAction.search,
                            onChanged: _edit,
                            onSubmitted: (_) => _find(),
                            decoration: InputDecoration(
                              hintText: context.ui(
                                widget.store.showTranslation
                                    ? 'Surah, ayah, or translation'
                                    : 'Search Quran',
                              ),
                              prefixIcon: const Icon(Icons.search),
                              suffixIcon:
                                  ValueListenableBuilder<TextEditingValue>(
                                    valueListenable: _query,
                                    builder: (context, value, _) =>
                                        value.text.isEmpty
                                        ? const SizedBox.shrink()
                                        : IconButton(
                                            onPressed: _clear,
                                            tooltip: context.ui('Clear search'),
                                            icon: const Icon(Icons.close),
                                          ),
                                  ),
                              border: InputBorder.none,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 7,
                          children: [
                            for (final scope in QuranSearchScope.values)
                              if (widget.store.showTranslation ||
                                  scope != QuranSearchScope.translation)
                                ChoiceChip(
                                  label: Text(_scopeLabel(context, scope)),
                                  selected: scope == _scope,
                                  onSelected: (_) {
                                    if (scope == _scope) return;
                                    _scope = scope;
                                    _find();
                                  },
                                ),
                          ],
                        ),
                        if (widget.store.showTranslation &&
                            (_scope == QuranSearchScope.all ||
                                _scope == QuranSearchScope.translation))
                          Text(
                            context.ui('Translation: {0}', translation),
                            style: theme.textTheme.bodySmall,
                          ),
                        if (blank)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              context.ui(
                                'Try a phrase or an ayah reference like 2:255.',
                              ),
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (_loading)
                  const SliverToBoxAdapter(child: LinearProgressIndicator()),
                if (_failed || (!blank && !_loading && count == 0))
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                    sliver: SliverToBoxAdapter(
                      child: HomeSurface(
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            children: [
                              const Icon(Icons.search_off_outlined),
                              const SizedBox(height: 8),
                              Text(
                                context.ui(
                                  _failed
                                      ? 'Could not search ayahs.'
                                      : 'No matches found',
                                ),
                                textAlign: TextAlign.center,
                              ),
                              if (_failed)
                                TextButton(
                                  onPressed: _find,
                                  child: Text(context.ui('Retry')),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverList.builder(
                    itemCount: visible,
                    itemBuilder: (context, index) => Padding(
                      padding: const EdgeInsets.only(bottom: 9),
                      child: index < sections.length
                          ? _sectionResult(sections[index])
                          : _ayahResult(
                              context,
                              _ayahHits[index - sections.length],
                            ),
                    ),
                  ),
                ),
                if (visible < count)
                  SliverToBoxAdapter(
                    child: Center(
                      child: TextButton(
                        onPressed: () => setState(() => _limit += 30),
                        child: Text(context.ui('Show more results')),
                      ),
                    ),
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 16)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

List<AyahMatch> _searchIndex(
  (List<IndexedAyah>, String, QuranSearchScope) args,
) => searchQuranCorpus(args.$1, args.$2, args.$3);
