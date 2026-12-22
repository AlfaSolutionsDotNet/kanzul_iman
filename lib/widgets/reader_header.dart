import 'package:material_ui/material_ui.dart';

import '../app/app_language.dart';

import '../app/app_theme.dart';
import '../models/section.dart';
import 'geometric_pattern.dart';

class ReaderHeader extends StatelessWidget {
  const ReaderHeader({
    required this.section,
    this.playbackLabel,
    this.playbackIcon = Icons.play_arrow_rounded,
    this.onPlayback,
    super.key,
  });

  final Section section;
  final String? playbackLabel;
  final IconData playbackIcon;
  final VoidCallback? onPlayback;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hero = theme.extension<HomeColors>()?.hero ?? colors.primary;
    final accent = Color.lerp(Colors.white, colors.secondary, .40)!;
    final details = _readerDetails(context, section);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: hero.withAlpha(55),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [hero, Color.lerp(hero, colors.secondary, .20)!],
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: colors.secondary.withAlpha(150)),
            ),
            child: CustomPaint(
              painter: GeometricPattern(
                colors.secondary.withAlpha(115),
                center: const Alignment(1, -.55),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 13),
                child: Column(
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 62),
                      child: Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          textDirection: TextDirection.ltr,
                          children: [
                            Flexible(
                              flex: 5,
                              child: section.isPara
                                  ? Text(
                                      section.arabic,
                                      textDirection: TextDirection.rtl,
                                      textAlign: TextAlign.left,
                                      style: TextStyle(
                                        fontFamily: 'Arabic',
                                        fontSize: 34,
                                        color: accent,
                                      ),
                                    )
                                  : Image.asset(
                                      'assets/images/sname_${section.id}.png',
                                      width: 130,
                                      height: 55,
                                      fit: BoxFit.contain,
                                      alignment: Alignment.centerLeft,
                                      color: accent,
                                      excludeFromSemantics: true,
                                    ),
                            ),
                            const SizedBox(width: 22),
                            Flexible(
                              flex: 6,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                textDirection: TextDirection.ltr,
                                children: [
                                  Semantics(
                                    header: true,
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerRight,
                                      child: Text(
                                        context.sectionTitle(section),
                                        maxLines: 1,
                                        textAlign: TextAlign.right,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontFamily: 'serif',
                                          fontSize: 27,
                                          fontWeight: FontWeight.bold,
                                          height: 1.13,
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (details.isNotEmpty) ...[
                                    const SizedBox(height: 5),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerRight,
                                      child: Text(
                                        details,
                                        maxLines: 1,
                                        textAlign: TextAlign.right,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: Colors.white.withAlpha(
                                                218,
                                              ),
                                            ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (section.isPara)
                      _bismillah(accent, context)
                    else
                      _surahControls(context, accent),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _surahControls(BuildContext context, Color accent) {
    const radius = BorderRadius.all(Radius.circular(14));
    const padding = EdgeInsets.symmetric(horizontal: 10, vertical: 8);
    final fill = Colors.white.withAlpha(22);
    final outline = RoundedRectangleBorder(
      borderRadius: radius,
      side: BorderSide(color: accent.withAlpha(100)),
    );

    return IntrinsicHeight(
      child: Row(
        textDirection: TextDirection.ltr,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: onPlayback == null
                ? const SizedBox.shrink()
                : OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      backgroundColor: fill,
                      shape: outline,
                      side: outline.side,
                      padding: padding,
                      minimumSize: const Size(0, 48),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: onPlayback,
                    icon: Icon(playbackIcon, size: 20),
                    label: Text(playbackLabel!, textAlign: TextAlign.center),
                  ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: section.id == 9
                ? const SizedBox.shrink()
                : DecoratedBox(
                    decoration: ShapeDecoration(color: fill, shape: outline),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Padding(
                        padding: padding,
                        child: Center(child: _bismillahArt(context)),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _bismillah(Color accent, BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Colors.white.withAlpha(17),
      border: Border.all(color: accent.withAlpha(68)),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      child: _bismillahArt(context),
    ),
  );

  Widget _bismillahArt(BuildContext context) => Image.asset(
    'assets/images/bismillah.png',
    height: 29,
    fit: BoxFit.contain,
    color: Colors.white,
    semanticLabel: context.ui('Bismillah'),
  );
}

String _readerDetails(BuildContext context, Section section) {
  final type = switch (section.type.trim().toLowerCase()) {
    'مکی' || 'مكي' || 'makki' || 'meccan' => context.ui('Makki'),
    'مدنی' || 'مدني' || 'madani' || 'medinan' => context.ui('Madani'),
    _ => section.type.trim(),
  };
  return [
    if (section.isPara)
      context.ui('Para {0}', section.id)
    else if (type.isNotEmpty)
      type,
    if (section.verses > 0)
      context.ui(
        section.verses == 1 ? '{0} ayah' : '{0} ayahs',
        section.verses,
      ),
  ].join(' · ');
}

class ReaderBarTitle extends StatelessWidget {
  const ReaderBarTitle({
    required this.section,
    required this.progress,
    super.key,
  });

  final Section section;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final details = _readerDetails(context, section);
    final transition = Curves.easeInOut.transform(progress);
    return Stack(
      alignment: AlignmentDirectional.centerStart,
      children: [
        if (transition < 1)
          ExcludeSemantics(
            excluding: transition >= .5,
            child: Opacity(
              opacity: 1 - transition,
              child: Text(
                section.isPara
                    ? context.ui('Para {0}', section.id)
                    : context.sectionTitle(section),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        if (transition > 0)
          ExcludeSemantics(
            excluding: transition < .5,
            child: Opacity(
              key: const ValueKey('compact-reader-header'),
              opacity: transition,
              child: Transform.translate(
                offset: Offset(0, 6 * (1 - transition)),
                child: Row(
                  children: [
                    SizedBox(
                      width: 54,
                      height: 40,
                      child: section.isPara
                          ? FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                section.arabic,
                                textDirection: TextDirection.rtl,
                                style: TextStyle(
                                  fontFamily: 'Arabic',
                                  fontSize: 23,
                                  color: colors.primary,
                                ),
                              ),
                            )
                          : Image.asset(
                              'assets/images/sname_${section.id}.png',
                              fit: BoxFit.contain,
                              color: colors.primary,
                              excludeFromSemantics: true,
                            ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.sectionTitle(section),
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: colors.onSurface,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (details.isNotEmpty)
                              Text(
                                details,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
