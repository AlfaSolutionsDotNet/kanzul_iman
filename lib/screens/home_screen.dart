import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/app_language.dart';

import '../app/app_theme.dart';
import '../models/record.dart';
import '../models/section.dart';
import '../services/reader_store.dart';
import '../services/prayer_schedule.dart';
import 'prayer_times_screen.dart';
import 'bookmark_screen.dart';
import 'reader_screen.dart';
import 'qibla_screen.dart';
import 'quran_screen.dart';
import 'tasbih_screen.dart';
import '../widgets/settings_panel.dart';
import '../widgets/app_dialog.dart';
import '../widgets/geometric_pattern.dart';
import '../widgets/home_feature_icon.dart';
import '../widgets/quran_app_mark.dart';
import '../widgets/last_read_card.dart';
import '../widgets/quick_access.dart';
import 'quran_search_screen.dart';
import '../widgets/screen_actions.dart';

class Home extends StatefulWidget {
  const Home({required this.store, super.key});

  final ReaderStore store;

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  final prayer = PrayerSchedule();
  Timer? _prayerTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    prayer.addListener(_prayerChanged);
    unawaited(prayer.load());
  }

  void _prayerChanged() {
    if (!mounted) return;
    setState(() {});
    if (!prayer.hasLocation ||
        _prayerTimer != null ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    const minute = Duration.millisecondsPerMinute;
    final elapsed = DateTime.now().millisecondsSinceEpoch % minute;
    _prayerTimer = Timer(Duration(milliseconds: minute - elapsed), () {
      _prayerTimer = null;
      prayer.updateClock();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (prayer.hasLocation) prayer.updateClock();
    } else {
      _prayerTimer?.cancel();
      _prayerTimer = null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _prayerTimer?.cancel();
    prayer.dispose();
    super.dispose();
  }

  bool savingAppearance = false;

  Future<void> switchAppearance() async {
    if (savingAppearance) return;
    savingAppearance = true;
    try {
      await runAction(
        context,
        () => store.save('dark_mode', store.appearance.next.setting),
      );
    } finally {
      savingAppearance = false;
    }
  }

  Future<void> search() => Navigator.of(context).push<void>(
    MaterialPageRoute(builder: (_) => QuranSearchScreen(store: store)),
  );

  void openQuran() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          QuranScreen(store: store, onOpen: openReader, onSearch: search),
    ),
  );

  void openHomePage(WidgetBuilder builder) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (context) => Scaffold(
        body: SafeArea(child: Builder(builder: builder)),
      ),
    ),
  );

  ReaderStore get store => widget.store;

  void openReader(Section section, {bool resume = false}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            ReaderScreen(store: store, section: section, resume: resume),
      ),
    );
  }

  void resume() {
    final section = store.lastSection();
    if (section != null) {
      openReader(section, resume: true);
    } else {
      message(context, context.ui('Mark an ayah as Last Read to resume here.'));
    }
  }

  Future<void> rename() async {
    String name = field(store.settings, 'name');
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AppDialog(
        icon: Icons.edit_outlined,
        title: context.ui('Edit name'),
        content: TextFormField(
          initialValue: name,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            labelText: context.ui('Display name'),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
          onChanged: (text) => name = text,
          onFieldSubmitted: (text) => Navigator.pop(context, text.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.ui('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, name.trim()),
            child: Text(context.ui('Save')),
          ),
        ],
      ),
    );
    if (mounted && result != null && result.isNotEmpty) {
      await runAction(context, () => store.save('name', result));
    }
  }

  String _remaining(BuildContext context, Duration remaining) {
    final hours = remaining.inHours;
    final minutes = remaining.inMinutes % 60;
    return context.ui(
      '{0} left',
      hours > 0 ? '${hours}h ${minutes}m' : '${minutes}m',
    );
  }

  Widget _greetingHeader(
    BuildContext context,
    PrayerEntry? nextPrayer,
    DateTime now,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final nextStyle = theme.textTheme.labelSmall?.copyWith(
      color: colors.onSurfaceVariant,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.3,
      height: 1.05,
    );
    final prayerStyle = theme.textTheme.headlineSmall!.copyWith(
      color: colors.primary,
      fontWeight: FontWeight.bold,
    );
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                flex: 7,
                child: Text(
                  context.ui('Assalamualaikum'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'sans-serif',
                    fontSize: 17,
                    color: Color.lerp(colors.onSurface, colors.surface, .47),
                  ),
                ),
              ),
              if (nextPrayer != null)
                Expanded(
                  flex: 5,
                  child: Text(
                    context.ui('Next prayer'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: nextStyle,
                  ),
                ),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                flex: 7,
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        field(store.settings, 'name', context.ui('Username')),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 29,
                          height: 1.13,
                          fontFamily: 'sans-serif',
                          fontWeight: FontWeight.bold,
                          color: colors.onSurface,
                        ),
                      ),
                    ),
                    IgnoreBaseline(
                      child: IconButton(
                        onPressed: rename,
                        constraints: const BoxConstraints.tightFor(
                          width: 44,
                          height: 42,
                        ),
                        icon: Icon(
                          Icons.edit_outlined,
                          color: colors.secondary,
                        ),
                        tooltip: context.ui('Edit name'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                flex: nextPrayer == null ? 4 : 5,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    IgnoreBaseline(
                      child: Icon(
                        Icons.nightlight_outlined,
                        color: colors.secondary,
                        size: 19,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: nextPrayer == null
                          ? Text(
                              context.ui('Prayer schedule'),
                              style: prayerStyle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.end,
                            )
                          : _prayerName(
                              context.ui(nextPrayer.name),
                              prayerStyle.copyWith(fontSize: 30),
                            ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                margin: const EdgeInsets.only(top: 1),
                width: 27,
                height: 2,
                decoration: BoxDecoration(
                  color: colors.secondary,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              if (nextPrayer != null)
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        MaterialLocalizations.of(context).formatTimeOfDay(
                          TimeOfDay.fromDateTime(nextPrayer.time),
                          alwaysUse24HourFormat:
                              MediaQuery.alwaysUse24HourFormatOf(context),
                        ),
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontFamily: 'serif',
                          fontSize: 16,
                          height: 1.15,
                          fontWeight: FontWeight.w700,
                          color: colors.primary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _remaining(context, nextPrayer.time.difference(now)),
                        textAlign: TextAlign.end,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                          height: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _prayerName(String title, TextStyle style) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final measurement = TextPainter(
          text: TextSpan(text: title, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.localeOf(context),
          maxLines: 1,
        )..layout();
        final width = measurement.width;
        measurement.dispose();
        return Text(
          title,
          style: width > constraints.maxWidth
              ? style.copyWith(
                  fontSize: style.fontSize! * constraints.maxWidth / width,
                )
              : style,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.end,
        );
      },
    );
  }

  Widget landing(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final now = DateTime.now();
    final nextPrayer = prayer.next(now);

    return CustomScrollView(
      key: const PageStorageKey('dashboard'),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(13, 13, 13, 18),
          sliver: SliverList.list(
            children: [
              _greetingHeader(context, nextPrayer, now),
              const SizedBox(height: 11),
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 6),
                child: Text(
                  context.ui('Quick Access'),
                  style: TextStyle(
                    fontFamily: 'sans-serif',
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(height: 9),
              QuickAccess(store: store, onOpen: openReader),
              const SizedBox(height: 9),
              LastReadCard(store: store, onTap: resume),
            ],
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 20),
          sliver: SliverGrid.list(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 11,
              crossAxisSpacing: 11,
              mainAxisExtent: (width * .232).clamp(86.0, 115.0),
            ),
            children: [
              _tile(
                context,
                0,
                context.ui('Quran'),
                HomeFeature.quran,
                openQuran,
              ),
              _tile(
                context,
                1,
                context.ui('Tasbih'),
                HomeFeature.tasbih,
                () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => TasbihScreen(store: store),
                  ),
                ),
              ),
              _tile(
                context,
                2,
                context.ui('Qibla'),
                HomeFeature.qibla,
                () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => const QiblaScreen()),
                ),
              ),
              _tile(
                context,
                3,
                context.ui('Prayer Times'),
                HomeFeature.prayer,
                () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => PrayerTimesScreen(schedule: prayer),
                  ),
                ),
              ),
              _tile(
                context,
                4,
                context.ui('Bookmark'),
                HomeFeature.bookmark,
                () => openHomePage(
                  (context) => BookmarkList(
                    store: store,
                    onBack: () => Navigator.pop(context),
                  ),
                ),
              ),
              _tile(
                context,
                5,
                context.ui('Settings'),
                HomeFeature.settings,
                () => openHomePage(
                  (context) => SettingsPanel(
                    store: store,
                    onBack: () => Navigator.pop(context),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _tile(
    BuildContext context,
    int index,
    String label,
    HomeFeature feature,
    VoidCallback onTap,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = theme.extension<HomeColors>()!.tiles[index];
    const radius = BorderRadius.all(Radius.circular(16));
    final shade = 1 - (scheme.surface.computeLuminance() * 2).clamp(0.0, 1.0);
    final shadow = Color.lerp(
      scheme.onSurface.withAlpha(22),
      const Color(0x66000000),
      shade,
    )!;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(color: shadow, blurRadius: 10, offset: const Offset(0, 4)),
        ],
      ),
      child: Card(
        margin: EdgeInsets.zero,
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          side: BorderSide(
            color: Color.lerp(
              Colors.white.withAlpha(165),
              scheme.secondary.withAlpha(185),
              shade,
            )!,
            width: .65,
          ),
          borderRadius: radius,
        ),
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color.lerp(color, scheme.surface, .25)!, color],
            ),
          ),
          child: InkWell(
            onTap: onTap,
            child: CustomPaint(
              painter: const {0, 3, 4}.contains(index)
                  ? GeometricPattern(
                      scheme.secondary.withAlpha(
                        (112 - color.computeLuminance() * 220).round().clamp(
                          0,
                          112,
                        ),
                      ),
                      center: index == 4
                          ? Alignment.bottomRight
                          : Alignment.topRight,
                      radius: .67,
                    )
                  : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 17,
                  vertical: 8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(flex: 2, child: HomeFeatureIcon(feature)),
                    const SizedBox(height: 7),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          label,
                          maxLines: 1,
                          style: const TextStyle(
                            fontFamily: 'sans-serif',
                            fontWeight: FontWeight.bold,
                            fontSize: 17,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 68,
        titleSpacing: 18,
        title: Row(
          children: [
            const QuranAppMark(),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                context.ui('Quran App'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'serif',
                  fontWeight: FontWeight.bold,
                  fontSize: 27,
                  color: scheme.onSurface,
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: context.ui('Search sections'),
            onPressed: search,
            icon: const Icon(Icons.search),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 16),
            child: IconButton(
              tooltip: context.ui(
                'Switch theme to {0}',
                context.ui(store.appearance.next.label),
              ),
              onPressed: switchAppearance,
              icon: AnimatedSwitcher(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: ScaleTransition(scale: animation, child: child),
                ),
                child: Icon(
                  Icons.palette_outlined,
                  key: ValueKey(store.appearance),
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(top: false, child: landing(context)),
    );
  }
}
