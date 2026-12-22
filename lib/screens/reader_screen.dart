import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_language.dart';

import '../models/record.dart';
import '../models/section.dart';
import '../services/reader_store.dart';
import '../services/native_platform.dart';
import '../services/reader_recitation.dart';
import '../widgets/screen_actions.dart';
import '../widgets/app_dialog.dart';
import '../widgets/ayah_note_sheet.dart';
import '../widgets/settings_panel.dart';
import '../widgets/preference_sheet.dart';
import '../widgets/reader_header.dart';
import '../widgets/reader_scroll_controls.dart';
import '../widgets/surah_downloads.dart';
import '../widgets/surah_player.dart';
import '../widgets/verse_tile.dart';
import 'ayah_share_screen.dart';
import 'tafsir_screen.dart';

class ReaderScreen extends StatefulWidget {
  const ReaderScreen({
    required this.store,
    required this.section,
    this.resume = false,
    this.verseId,
    super.key,
  });

  final ReaderStore store;
  final Section section;
  final bool resume;
  final int? verseId;

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final center = GlobalKey();
  final header = GlobalKey();
  final viewport = GlobalKey();
  final _ayahKeys = <int, GlobalKey>{};
  int? _recitationAnchor;
  int? _lastPlayingId;
  bool _followRecitation = true;
  late final recitation = ReaderRecitation(store.offlineRecitation)
    ..addListener(_recitationChanged);
  final headerProgress = ValueNotifier<double>(0);
  late final scroll = ScrollController()..addListener(scheduleHeaderUpdate);
  bool headerUpdateScheduled = false;

  static const _speeds = [.5, .75, 1.0, 1.25, 1.5, 2.0, 2.5, 3.0];
  late final Ticker autoScrollTicker;
  ModalRoute<dynamic>? readerRoute;
  Duration? previousTick;
  int speedIndex = 2;
  bool scrollControlsOpen = false;
  bool atScrollEnd = false;

  void onAutoScrollTick(Duration elapsed) {
    if (!scroll.hasClients || readerRoute?.isCurrent == false) {
      pauseAutoScroll();
      return;
    }
    final position = scroll.position;
    if (!position.hasContentDimensions || position.outOfRange) {
      pauseAutoScroll();
      return;
    }
    final remaining = position.maxScrollExtent - position.pixels;
    if (remaining <= .1) {
      pauseAutoScroll(atEnd: true);
      return;
    }
    final previous = previousTick;
    previousTick = elapsed;
    if (previous == null) return;
    final seconds = ((elapsed - previous).inMicroseconds / 1000000).clamp(
      0.0,
      .05,
    );
    final advance = (26 * _speeds[speedIndex] * seconds).clamp(0.0, remaining);
    if (advance > 0) position.jumpTo(position.pixels + advance);
  }

  void startAutoScroll() {
    if (autoScrollTicker.isActive || !scroll.hasClients) return;
    final position = scroll.position;
    if (!position.hasContentDimensions ||
        position.maxScrollExtent - position.pixels <= .1) {
      setState(() => atScrollEnd = true);
      return;
    }
    previousTick = null;
    setState(() {
      atScrollEnd = false;
      _followRecitation = false;
      autoScrollTicker.start();
    });
  }

  void pauseAutoScroll({bool atEnd = false}) {
    if (!autoScrollTicker.isActive) return;
    autoScrollTicker.stop();
    previousTick = null;
    if (mounted) setState(() => atScrollEnd = atEnd);
  }

  void toggleScrollControls() {
    setState(() => scrollControlsOpen = !scrollControlsOpen);
    if (scrollControlsOpen) startAutoScroll();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    readerRoute = ModalRoute.of(context);
    if (readerRoute?.isCurrent == false && autoScrollTicker.isActive) {
      autoScrollTicker.stop();
      previousTick = null;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) pauseAutoScroll();
  }

  void scheduleHeaderUpdate() {
    if (headerUpdateScheduled) return;
    headerUpdateScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      headerUpdateScheduled = false;
      if (!mounted || !scroll.hasClients) return;
      final viewportBox = viewport.currentContext?.findRenderObject();
      if (viewportBox is! RenderBox || !viewportBox.hasSize) return;
      final hero = header.currentContext?.findRenderObject();
      if (hero is! RenderBox ||
          !hero.attached ||
          !hero.hasSize ||
          hero.size.height == 0) {
        headerProgress.value = 1;
        return;
      }
      final bottom = hero
          .localToGlobal(Offset(0, hero.size.height), ancestor: viewportBox)
          .dy;
      // Reveal compact details over the final portion of the hero's exit.
      final fadeDistance = hero.size.height * .62;
      headerProgress.value = (1 - bottom / fadeDistance).clamp(0.0, 1.0);
    });
  }

  late Future<List<Record>> loading = store.verses(section);
  late final initialExact = widget.resume
      ? number(store.settings, 'verse_id')
      : null;
  late final initialAyah =
      number(store.settings, 'ayah_id') ?? number(store.settings, 'ayah_no');
  int? selectedResume;
  ReaderStore get store => widget.store;
  Section get section => widget.section;

  @override
  void initState() {
    super.initState();
    autoScrollTicker = createTicker(onAutoScrollTick);
    WidgetsBinding.instance.addObserver(this);
    NativePlatform.channel.setMethodCallHandler((call) async {
      if (call.method == 'audioStatus' && mounted && call.arguments is Record) {
        recitation.handleStatus(call.arguments as Record);
      }
    });
  }

  void _recitationChanged() {
    if (!mounted) return;
    final id = recitation.currentId;
    if (id != _lastPlayingId &&
        id != null &&
        recitation.fullSurah &&
        _followRecitation) {
      _revealAyah(id);
    }
    _lastPlayingId = id;
    setState(() {});
    if (recitation.state == RecitationState.failed && !recitation.fullSurah) {
      message(context, context.ui('Recitation could not be played.'));
    }
  }

  void _revealAyah(int id, {bool force = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !_followRecitation ||
          recitation.currentId != id ||
          readerRoute?.isCurrent == false ||
          !scroll.hasClients) {
        return;
      }
      final target = _ayahKeys[id]?.currentContext;
      final box = target?.findRenderObject();
      final bounds = viewport.currentContext?.findRenderObject();
      if (target == null ||
          box is! RenderBox ||
          !box.attached ||
          !box.hasSize) {
        if (_recitationAnchor != id) setState(() => _recitationAnchor = id);
        return;
      }
      if (bounds is! RenderBox || !bounds.hasSize) return;
      final top = box.localToGlobal(Offset.zero, ancestor: bounds).dy;
      if (force || top < 0 || top > bounds.size.height * .54) {
        final position = scroll.position;
        final offset = (position.pixels + top - 12).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        );
        if (MediaQuery.disableAnimationsOf(context)) {
          position.jumpTo(offset);
        } else {
          unawaited(
            position.animateTo(
              offset,
              curve: Curves.easeOutCubic,
              duration: const Duration(milliseconds: 280),
            ),
          );
        }
      }
    });
  }

  void _showCurrentAyah() {
    final id = recitation.currentId;
    if (id == null) return;
    pauseAutoScroll();
    _followRecitation = true;
    _revealAyah(id, force: true);
    // The player itself does not need to rebuild when only following changes.
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _playSurah(List<Record> verses) {
    if (recitation.fullSurah && recitation.state != RecitationState.complete) {
      recitation.toggle();
      return;
    }
    pauseAutoScroll();
    _followRecitation = true;
    scrollControlsOpen = false;
    recitation.start(
      verses,
      surah: section.id,
      reciter: store.reciter,
      fullSurah: true,
    );
  }

  void _playAyah(Record verse) {
    final sameAyah = recitation.currentId == number(verse, 'id');
    if (recitation.fullSurah && recitation.state != RecitationState.complete) {
      if (sameAyah) {
        recitation.toggle();
      } else {
        pauseAutoScroll();
        _followRecitation = true;
        recitation.select(verse);
      }
    } else if (sameAyah) {
      recitation.stop();
    } else {
      recitation.start(
        [verse],
        surah: section.id,
        reciter: store.reciter,
        fullSurah: false,
      );
    }
  }

  ReaderHeader _readerHeader(List<Record> verses) {
    final state = recitation.fullSurah
        ? recitation.state
        : RecitationState.idle;
    final (label, icon) = switch (state) {
      RecitationState.playing ||
      RecitationState.loading => ('Pause Surah', Icons.pause_rounded),
      RecitationState.paused => ('Resume Surah', Icons.play_arrow_rounded),
      RecitationState.failed => ('Retry recitation', Icons.refresh_rounded),
      RecitationState.complete => ('Replay Surah', Icons.replay_rounded),
      _ => ('Play Surah', Icons.play_arrow_rounded),
    };
    return ReaderHeader(
      key: header,
      section: section,
      playbackLabel: context.ui(label),
      playbackIcon: icon,
      onPlayback: section.isPara ? null : () => _playSurah(verses),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    autoScrollTicker.dispose();
    scroll.dispose();
    headerProgress.dispose();
    NativePlatform.channel.setMethodCallHandler(null);
    recitation.dispose();
    super.dispose();
  }

  Future<void> mark(Record verse) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AppDialog(
        icon: Icons.history,
        title: context.ui('Mark as Last Read?'),
        content: Text(
          context.ui('Resume from this ayah the next time you open Last Read.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.ui('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.ui('Mark as Last Read')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await runAction(context, () async {
      await store.markLastRead(section, verse);
      if (mounted) message(context, context.ui('Marked as Last Read'));
    });
  }

  Future<void> editSettings() async {
    pauseAutoScroll();
    final previous = store.translation;
    await showPreferenceSheet(
      context: context,
      icon: Icons.tune,
      title: context.ui('Reading settings'),
      builder: (_) => SettingsPanel(store: store, readingOnly: true),
    );
    if (mounted && previous != store.translation) {
      final verses = store.verses(section);
      setState(() {
        loading = verses;
      });
    }
  }

  void editNote(Record verse) {
    pauseAutoScroll();
    final id = number(verse, 'id')!;
    final surahId = number(verse, 'sura');
    final title = context.sectionTitle(
      store.surahs.where((surah) => surah.id == surahId).firstOrNull ?? section,
    );
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => AyahNoteSheet(
        reference: '$title · ${context.ui('Ayah {0}', field(verse, 'aya'))}',
        note: store.noteFor(id),
        onSave: (value) => store.saveAyahNote(id, value),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: ValueListenableBuilder<double>(
          valueListenable: headerProgress,
          builder: (context, progress, _) =>
              ReaderBarTitle(section: section, progress: progress),
        ),
        actions: [
          if (!section.isPara)
            SurahDownloadButton(
              key: ValueKey((
                section.id,
                store.reciter,
                store.translation,
                loading,
              )),
              store: store,
              section: section,
              verses: loading,
              onOpen: pauseAutoScroll,
            ),
          IconButton(
            onPressed: editSettings,
            icon: const Icon(Icons.tune),
            tooltip: context.ui('Reading settings'),
          ),
        ],
      ),
      bottomNavigationBar: recitation.fullSurah
          ? SurahPlayer(
              title: context.sectionTitle(section),
              recitation: recitation,
              onShowAyah: _showCurrentAyah,
            )
          : null,
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: FutureBuilder<List<Record>>(
              future: loading,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: TextButton(
                      onPressed: () {
                        final retry = store.verses(section);
                        setState(() {
                          loading = retry;
                        });
                      },
                      child: Text(context.ui('Could not load verses. Retry')),
                    ),
                  );
                }
                final verses = snapshot.data;
                if (verses == null) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (verses.isEmpty) {
                  return Center(child: Text(context.ui('No verses found')));
                }
                final exact =
                    _recitationAnchor ??
                    selectedResume ??
                    widget.verseId ??
                    initialExact;
                final savedAyah = initialAyah;
                final matches =
                    exact == null && widget.resume && savedAyah != null
                    ? verses
                          .where((verse) => number(verse, 'aya') == savedAyah)
                          .toList()
                    : <Record>[];
                final index = exact == null
                    ? matches.length == 1
                          ? verses.indexOf(matches.single)
                          : -1
                    : verses.indexWhere(
                        (verse) => number(verse, 'id') == exact,
                      );
                final start = index < 0 ? 0 : index;
                scheduleHeaderUpdate();
                return Column(
                  children: [
                    if (matches.length > 1)
                      ListTile(
                        leading: const Icon(Icons.bookmark_outline),
                        title: Text(
                          context.ui(
                            'Choose the surah for saved Ayah {0}',
                            savedAyah,
                          ),
                        ),
                        subtitle: Wrap(
                          spacing: 8,
                          children: [
                            for (final verse in matches)
                              ActionChip(
                                label: Text(
                                  context.sectionTitle(
                                    store.surahs.firstWhere(
                                      (surah) =>
                                          surah.id == number(verse, 'sura'),
                                    ),
                                  ),
                                ),
                                onPressed: () async {
                                  final id = number(verse, 'id');
                                  await runAction(
                                    context,
                                    () => store.markLastRead(section, verse),
                                  );
                                  if (mounted) {
                                    setState(() => selectedResume = id);
                                  }
                                },
                              ),
                          ],
                        ),
                      ),
                    Expanded(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Listener(
                            onPointerDown: (_) => pauseAutoScroll(),
                            onPointerSignal: (_) {
                              pauseAutoScroll();
                              _followRecitation = false;
                            },
                            child: SizedBox.expand(
                              key: viewport,
                              child:
                                  NotificationListener<ScrollStartNotification>(
                                    onNotification: (notification) {
                                      if (notification.dragDetails != null) {
                                        _followRecitation = false;
                                      }
                                      return false;
                                    },
                                    child: CustomScrollView(
                                      key: ValueKey((
                                        selectedResume,
                                        _recitationAnchor,
                                      )),
                                      controller: scroll,
                                      center: center,
                                      slivers: [
                                        if (start > 0)
                                          SliverList.builder(
                                            itemCount: start + 1,
                                            itemBuilder: (context, index) =>
                                                index == start
                                                ? _readerHeader(verses)
                                                : verseTile(
                                                    verses[start - index - 1],
                                                  ),
                                          ),
                                        SliverList.builder(
                                          key: center,
                                          itemCount:
                                              verses.length -
                                              start +
                                              (start == 0 ? 1 : 0),
                                          itemBuilder: (context, index) =>
                                              start == 0 && index == 0
                                              ? _readerHeader(verses)
                                              : verseTile(
                                                  verses[start +
                                                      index -
                                                      (start == 0 ? 1 : 0)],
                                                ),
                                        ),
                                        const SliverToBoxAdapter(
                                          child: SizedBox(height: 60),
                                        ),
                                      ],
                                    ),
                                  ),
                            ),
                          ),
                          PositionedDirectional(
                            end: 16,
                            bottom: 10,
                            child: scrollControls(),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    ),
  );

  Widget scrollControls() {
    final speed = _speeds[speedIndex];
    final label = speed == speed.roundToDouble()
        ? speed.toStringAsFixed(0)
        : speed.toString();
    return ReaderScrollControls(
      expanded: scrollControlsOpen,
      playing: autoScrollTicker.isActive,
      atEnd: atScrollEnd,
      speed: '$label×',
      onToggle: toggleScrollControls,
      onPlayPause: autoScrollTicker.isActive
          ? pauseAutoScroll
          : startAutoScroll,
      onSlower: speedIndex == 0 ? null : () => setState(() => speedIndex--),
      onFaster: speedIndex == _speeds.length - 1
          ? null
          : () => setState(() => speedIndex++),
    );
  }

  Widget verseTile(Record verse) {
    final id = number(verse, 'id')!;
    final saved = store.bookmarkedIds.contains(id);
    return VerseTile(
      key: section.isPara
          ? ValueKey(id)
          : _ayahKeys.putIfAbsent(id, GlobalKey.new),
      verse: verse,
      section: section,
      store: store,
      saved: saved,
      running: recitation.currentId == id,
      buffering: recitation.state == RecitationState.loading,
      highlight: recitation.fullSurah && recitation.currentId == id,
      paused:
          recitation.fullSurah && recitation.state == RecitationState.paused,
      failed:
          recitation.fullSurah && recitation.state == RecitationState.failed,
      onShare: () {
        pauseAutoScroll();
        final surahId = number(verse, 'sura') ?? section.id;
        final surah = section.isPara
            ? store.surahs.where((surah) => surah.id == surahId).firstOrNull
            : section;
        final ayah = field(verse, 'aya');
        final reference = [
          if (surah != null) context.sectionTitle(surah),
          '$surahId:$ayah',
        ].join(' · ');
        Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => AyahShareScreen(
              arabic: field(verse, 'arabic'),
              translation: store.visibleTranslation(verse),
              reference: reference,
              translationId: store.translation,
              arabicFont: store.arabicFontFamily,
              arabicFontFallback: store.arabicFontFallback,
            ),
          ),
        );
      },
      onTafsir: () {
        pauseAutoScroll();
        showTafsir(context, verse, store);
      },
      onPlay: () => _playAyah(verse),
      onBookmark: () =>
          runAction(context, () => store.toggleBookmark(section, verse)),
      onMark: () => mark(verse),
      note: store.noteFor(id),
      onNote: () => editNote(verse),
    );
  }
}
