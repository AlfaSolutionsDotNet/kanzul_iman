import 'package:material_ui/material_ui.dart';

import '../app/app_language.dart';
import '../app/app_theme.dart';
import '../models/record.dart';
import '../services/reader_store.dart';
import 'geometric_pattern.dart';

class LastReadCard extends StatelessWidget {
  static const _artwork = AssetImage('assets/images/last_read_quran.png');
  static final _paraPrefix = RegExp(r'^Para\s+\d+\s*[-–—]\s*');

  const LastReadCard({required this.store, required this.onTap, super.key});

  final ReaderStore store;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = theme.extension<HomeColors>()!;
    final ayah =
        number(store.settings, 'ayah_id') ?? number(store.settings, 'ayah_no');
    return Card(
      margin: EdgeInsets.zero,
      color: palette.paper,
      elevation: 2,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(19)),
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _CardPanel(
                palette.hero,
                palette.paper,
                theme.colorScheme.secondary,
                Directionality.of(context),
              ),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(24, 17, 13, 17),
                child: Row(
                  children: [
                    Expanded(
                      flex: 12,
                      child: DefaultTextStyle(
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontFamily: 'sans-serif',
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.menu_book_outlined,
                                  color: Colors.white,
                                  size: 21,
                                ),
                                SizedBox(width: 7),
                                Flexible(child: Text(context.ui('Last Read'))),
                              ],
                            ),
                            const SizedBox(height: 9),
                            Text(
                              ayah == null
                                  ? context.ui('Resume reading')
                                  : field(
                                      store.settings,
                                      'surah_name',
                                    ).replaceFirst(_paraPrefix, ''),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'serif',
                                fontSize: 31,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (ayah != null)
                              Text(context.ui('Ayah No: {0}', ayah)),
                            const SizedBox(height: 10),
                            DecoratedBox(
                              decoration: ShapeDecoration(
                                shape: CircleBorder(
                                  side: BorderSide(
                                    color: Color.lerp(
                                      Colors.white,
                                      theme.colorScheme.secondary,
                                      .6,
                                    )!,
                                    width: 1.5,
                                  ),
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(6),
                                child: Icon(
                                  Icons.arrow_forward,
                                  size: 17,
                                  color: Color.lerp(
                                    Colors.white,
                                    theme.colorScheme.secondary,
                                    .6,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 10,
                      child: Image(
                        image: _artwork,
                        height: 128,
                        fit: BoxFit.contain,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CardPanel extends CustomPainter {
  const _CardPanel(this.color, this.paper, this.accent, this.direction);

  final Color color;
  final Color paper;
  final Color accent;
  final TextDirection direction;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    if (direction == TextDirection.rtl) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    final w = size.width;
    final h = size.height;
    final edge = Path()
      ..moveTo(w * .64, 0)
      ..cubicTo(w * .51, h * .24, w * .60, h * .62, w * .39, h);
    final panel = Path.from(edge)
      ..lineTo(0, h)
      ..lineTo(0, 0)
      ..close();
    final bounds = Offset.zero & size;
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(.57, -.25),
          radius: .8,
          colors: [Color.lerp(paper, Colors.white, .42)!, paper],
        ).createShader(bounds),
    );
    canvas.drawPath(panel, Paint()..color = color);
    canvas.save();
    canvas.clipPath(panel);
    GeometricPattern(
      accent.withAlpha(115),
      center: const Alignment(.22, -.8),
      radius: 1.45,
    ).paint(canvas, Size(w * .66, h));
    canvas.restore();
    canvas.drawPath(
      edge,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CardPanel oldDelegate) =>
      color != oldDelegate.color ||
      paper != oldDelegate.paper ||
      accent != oldDelegate.accent ||
      direction != oldDelegate.direction;
}
