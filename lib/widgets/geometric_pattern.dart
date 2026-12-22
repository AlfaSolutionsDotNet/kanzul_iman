import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

class GeometricPattern extends CustomPainter {
  const GeometricPattern(
    this.color, {
    this.center = Alignment.topRight,
    this.radius = 1,
  });

  final Color color;
  final Alignment center;
  final double radius;

  static const double _spacing = 24;
  static final Path _motif = _buildMotif();

  static Path _buildMotif() {
    final path = Path();
    for (var point = 0; point < 16; point++) {
      final angle = point * math.pi / 8;
      final radius = point.isEven ? 11.0 : 7.2;
      final x = math.cos(angle) * radius;
      final y = math.sin(angle) * radius;
      if (point == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    return path
      ..moveTo(12, 7)
      ..lineTo(17, 12)
      ..lineTo(12, 17)
      ..lineTo(7, 12)
      ..close()
      ..moveTo(11, 0)
      ..lineTo(13, 0)
      ..moveTo(0, 11)
      ..lineTo(0, 13);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .65
      ..shader = RadialGradient(
        center: center,
        radius: radius,
        colors: [color, color.withAlpha(0)],
      ).createShader(bounds);

    final lattice = Path();
    for (double y = 0; y <= size.height + 11; y += _spacing) {
      for (double x = 0; x <= size.width + 11; x += _spacing) {
        lattice.addPath(_motif, Offset(x, y));
      }
    }
    canvas.save();
    canvas.clipRect(bounds);
    canvas.drawPath(lattice, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(GeometricPattern oldDelegate) =>
      color != oldDelegate.color ||
      center != oldDelegate.center ||
      radius != oldDelegate.radius;
}
