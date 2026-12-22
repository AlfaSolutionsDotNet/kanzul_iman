import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app/app_language.dart';

import '../models/record.dart';
import '../models/section.dart';
import '../services/reader_store.dart';

class VerseTile extends StatelessWidget {
  const VerseTile({
    required this.verse,
    required this.section,
    required this.store,
    required this.saved,
    required this.running,
    required this.buffering,
    this.highlight = false,
    this.paused = false,
    this.failed = false,
    required this.onShare,
    required this.onTafsir,
    required this.onPlay,
    required this.onBookmark,
    required this.onMark,
    required this.onNote,
    required this.note,
    super.key,
  });

  final Record verse;
  final Section section;
  final ReaderStore store;
  final bool saved;
  final bool running;
  final bool buffering;
  final bool highlight;
  final bool paused;
  final bool failed;
  final VoidCallback onShare;
  final VoidCallback onTafsir;
  final VoidCallback onPlay;
  final VoidCallback onBookmark;
  final VoidCallback onMark;
  final VoidCallback onNote;
  final String? note;

  Widget _action(
    String label,
    IconData icon,
    VoidCallback onPressed,
    Color color,
  ) => IconButton(
    tooltip: label,
    onPressed: onPressed,
    icon: Icon(icon, color: color),
    iconSize: 21,
    constraints: const BoxConstraints.tightFor(width: 44, height: 44),
    padding: const EdgeInsets.all(8),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final arabic = field(verse, 'arabic');
    final translation = store.visibleTranslation(verse);
    final reference = section.isPara
        ? '${field(verse, 'sura')}:${field(verse, 'aya')}'
        : field(verse, 'aya');
    final rtlTranslation = store.translation == 1;
    final (playLabel, playIcon) = switch ((
      running,
      highlight,
      paused,
      failed,
    )) {
      (true, true, _, true) => ('Retry recitation', Icons.refresh_rounded),
      (true, true, true, _) => ('Resume recitation', Icons.play_circle_outline),
      (true, true, _, _) => ('Pause recitation', Icons.pause_circle_outline),
      (true, false, _, _) => ('Stop recitation', Icons.stop_circle_outlined),
      _ => ('Play recitation', Icons.play_circle_outline),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 3),
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          color: highlight ? colors.primary.withAlpha(26) : Colors.transparent,
          borderRadius: BorderRadius.circular(13),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Semantics(
                    label: context.ui('Ayah {0}', reference),
                    excludeSemantics: true,
                    child: Container(
                      constraints: const BoxConstraints(
                        minWidth: 34,
                        maxWidth: 90,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: highlight
                            ? colors.primary
                            : colors.secondaryContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        reference,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: highlight
                              ? colors.onPrimary
                              : colors.onSecondaryContainer,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    children: [
                      if (running && buffering)
                        SizedBox.square(
                          dimension: 44,
                          child: Center(
                            child: SizedBox.square(
                              dimension: 19,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                semanticsLabel: context.ui(
                                  'Loading recitation',
                                ),
                                color: colors.primary,
                              ),
                            ),
                          ),
                        )
                      else
                        _action(
                          context.ui(playLabel),
                          playIcon,
                          onPlay,
                          colors.primary,
                        ),
                      _action(
                        context.ui('Tafsir'),
                        Icons.menu_book_outlined,
                        onTafsir,
                        colors.primary,
                      ),
                      _action(
                        saved
                            ? context.ui('Remove bookmark')
                            : context.ui('Bookmark ayah'),
                        saved
                            ? Icons.bookmark_rounded
                            : Icons.bookmark_border_rounded,
                        onBookmark,
                        colors.primary,
                      ),
                      _action(
                        context.ui(note == null ? 'Add note' : 'Edit note'),
                        note == null
                            ? Icons.edit_note_outlined
                            : Icons.sticky_note_2_rounded,
                        onNote,
                        colors.primary,
                      ),
                      _action(
                        context.ui('Mark as Last Read'),
                        Icons.history,
                        onMark,
                        colors.primary,
                      ),
                      _action(
                        context.ui('Share ayah'),
                        Icons.share_outlined,
                        onShare,
                        colors.primary,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onLongPress: onMark,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(7, 8, 7, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      arabic,
                      textDirection: TextDirection.rtl,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontFamily: store.arabicFontFamily,
                        fontFamilyFallback: store.arabicFontFallback,
                        fontSize: store.arabicSize,
                        color: colors.onSurface,
                      ),
                    ),
                    if (translation.isNotEmpty) ...[
                      const SizedBox(height: 15),
                      Text(
                        translation,
                        textDirection: rtlTranslation
                            ? TextDirection.rtl
                            : TextDirection.ltr,
                        style: TextStyle(
                          fontFamily: rtlTranslation ? 'Nastaliq' : null,
                          fontSize: store.translationSize,
                          height: rtlTranslation ? null : 1.45,
                          color: colors.onSurface,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (note case final String body)
              Padding(
                padding: const EdgeInsets.fromLTRB(7, 0, 7, 12),
                child: Material(
                  color: colors.secondaryContainer,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    onTap: onNote,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.sticky_note_2_outlined,
                            size: 19,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              body,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: colors.onSecondaryContainer,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            Icons.edit_outlined,
                            size: 16,
                            color: colors.primary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            SizedBox(
              height: 20,
              child: CustomPaint(
                painter: _AyahDivider(colors.secondary.withAlpha(170)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AyahDivider extends CustomPainter {
  const _AyahDivider(this.color);

  final Color color;

  static final Path _rosette = Path()
    ..addPolygon(
      List.generate(16, (point) {
        final angle = point * math.pi / 8;
        final radius = point.isEven ? 7.5 : 4.8;
        return Offset(math.cos(angle) * radius, math.sin(angle) * radius);
      }),
      true,
    );

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final bounds = Offset.zero & size;
    final line = Paint()
      ..strokeWidth = .75
      ..shader = LinearGradient(
        colors: [color.withAlpha(0), color, color, color.withAlpha(0)],
        stops: const [0, .38, .62, 1],
      ).createShader(bounds);
    const gap = 13.0;
    if (center.dx > gap) {
      canvas.drawLine(
        Offset(0, center.dy),
        center - const Offset(gap, 0),
        line,
      );
      canvas.drawLine(
        center + const Offset(gap, 0),
        Offset(size.width, center.dy),
        line,
      );
    }
    canvas.save();
    canvas.translate(center.dx, center.dy);
    final ornament = Paint()
      ..color = color
      ..strokeWidth = .85
      ..style = PaintingStyle.stroke;
    canvas.drawPath(_rosette, ornament);
    canvas.drawCircle(Offset.zero, 1.5, ornament);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AyahDivider oldDelegate) => color != oldDelegate.color;
}
