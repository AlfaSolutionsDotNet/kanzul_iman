import 'package:material_ui/material_ui.dart';

class QuranAppMark extends StatelessWidget {
  const QuranAppMark({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return CustomPaint(
      size: const Size(50, 46),
      painter: _QuranAppMarkPainter(scheme.primary, scheme.secondary),
    );
  }
}

class _QuranAppMarkPainter extends CustomPainter {
  const _QuranAppMarkPainter(this.ink, this.accent);

  final Color ink;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 50, size.height / 46);
    final arch = Path()
      ..moveTo(8, 22)
      ..cubicTo(7, 8, 20, 12, 25, 2)
      ..cubicTo(30, 12, 43, 8, 42, 22);
    final outline = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(arch, outline);

    final page = Path()
      ..moveTo(25, 39)
      ..cubicTo(19, 33, 13, 33, 5, 33)
      ..lineTo(7, 23)
      ..cubicTo(14, 23, 22, 24, 25, 30)
      ..close();
    final fill = Paint()..color = ink;
    canvas.drawPath(page, fill);
    canvas.save();
    canvas.translate(50, 0);
    canvas.scale(-1, 1);
    canvas.drawPath(page, fill);
    canvas.restore();

    final leaves = Path()
      ..moveTo(4, 24)
      ..lineTo(2, 36)
      ..quadraticBezierTo(17, 34, 25, 42)
      ..quadraticBezierTo(33, 34, 48, 36)
      ..lineTo(46, 24);
    canvas.drawPath(leaves, outline..color = ink);
    final cover = Path()
      ..moveTo(1, 39)
      ..quadraticBezierTo(17, 37, 25, 45)
      ..quadraticBezierTo(33, 37, 49, 39);
    canvas.drawPath(cover, outline..color = accent);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_QuranAppMarkPainter oldDelegate) =>
      ink != oldDelegate.ink || accent != oldDelegate.accent;
}
