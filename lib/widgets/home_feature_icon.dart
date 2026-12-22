import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

enum HomeFeature { quran, tasbih, qibla, prayer, bookmark, settings }

class HomeFeatureIcon extends StatelessWidget {
  const HomeFeatureIcon(this.feature, {this.color, super.key});

  final HomeFeature feature;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return CustomPaint(
      size: const Size(52, 45),
      painter: _FeaturePainter(
        feature,
        color ?? scheme.primary,
        scheme.secondary,
      ),
    );
  }
}

class _FeaturePainter extends CustomPainter {
  const _FeaturePainter(this.feature, this.ink, this.accent);

  final HomeFeature feature;
  final Color ink;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    final scale = math.min(size.width / 54, size.height / 48);
    canvas.translate(
      (size.width - 54 * scale) / 2,
      (size.height - 48 * scale) / 2,
    );
    canvas.scale(scale);
    final stroke = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.85
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    switch (feature) {
      case HomeFeature.quran:
        final page = Path()
          ..moveTo(27, 14)
          ..quadraticBezierTo(20, 6, 10, 8)
          ..lineTo(6, 30)
          ..quadraticBezierTo(19, 28, 27, 36)
          ..quadraticBezierTo(35, 28, 48, 30)
          ..lineTo(44, 8)
          ..quadraticBezierTo(34, 6, 27, 14)
          ..lineTo(27, 36);
        final cover = Path()
          ..moveTo(9, 10)
          ..lineTo(5, 11)
          ..lineTo(1, 35)
          ..quadraticBezierTo(18, 33, 25, 41)
          ..lineTo(29, 41)
          ..quadraticBezierTo(36, 33, 53, 35)
          ..lineTo(49, 11)
          ..lineTo(45, 10);
        canvas.drawPath(page, stroke);
        canvas.drawPath(cover, stroke);
      case HomeFeature.tasbih:
        canvas.save();
        canvas.translate(29, 19);
        canvas.rotate(-.43);
        for (var i = 0; i < 17; i++) {
          final angle = i * 2 * math.pi / 17;
          canvas.drawCircle(
            Offset(math.cos(angle) * 19, math.sin(angle) * 12),
            2.25,
            stroke,
          );
        }
        canvas.restore();
        canvas.drawPath(
          Path()
            ..moveTo(11, 28)
            ..quadraticBezierTo(9, 35, 8, 36)
            ..lineTo(1, 41)
            ..moveTo(9, 35)
            ..lineTo(4, 45)
            ..moveTo(10, 35)
            ..lineTo(8, 46),
          stroke,
        );
      case HomeFeature.qibla:
        final cube = Path()
          ..moveTo(4, 13)
          ..lineTo(23, 4)
          ..lineTo(43, 13)
          ..lineTo(43, 36)
          ..lineTo(23, 46)
          ..lineTo(4, 36)
          ..close()
          ..moveTo(4, 13)
          ..lineTo(23, 22)
          ..lineTo(43, 13)
          ..moveTo(23, 22)
          ..lineTo(23, 46);
        canvas.drawPath(cube, stroke);
        canvas.drawPath(
          Path()
            ..moveTo(5, 20)
            ..lineTo(23, 28)
            ..lineTo(42, 20),
          stroke
            ..color = accent
            ..strokeWidth = 3.2,
        );
      case HomeFeature.prayer:
        canvas.drawPath(
          Path()
            ..moveTo(10, 43)
            ..lineTo(10, 25)
            ..lineTo(43, 25)
            ..lineTo(43, 43)
            ..moveTo(8, 43)
            ..lineTo(45, 43)
            ..moveTo(15, 25)
            ..cubicTo(15, 17, 23, 17, 27, 10)
            ..cubicTo(31, 17, 39, 17, 39, 25)
            ..moveTo(23, 43)
            ..lineTo(23, 35)
            ..quadraticBezierTo(27, 29, 31, 35)
            ..lineTo(31, 43)
            ..moveTo(6, 39)
            ..lineTo(6, 19)
            ..moveTo(47, 39)
            ..lineTo(47, 19),
          stroke,
        );
        canvas.drawCircle(const Offset(42, 37), 8, Paint()..color = accent);
        canvas.drawCircle(const Offset(42, 37), 8, stroke);
        canvas.drawPath(
          Path()
            ..moveTo(42, 33)
            ..lineTo(42, 37)
            ..lineTo(46, 37),
          stroke,
        );
      case HomeFeature.bookmark:
        canvas.drawPath(
          Path()
            ..moveTo(9, 45)
            ..lineTo(9, 7)
            ..quadraticBezierTo(9, 5, 11, 5)
            ..lineTo(35, 5)
            ..quadraticBezierTo(37, 5, 37, 7)
            ..lineTo(37, 45)
            ..lineTo(23, 34)
            ..close(),
          stroke,
        );
      case HomeFeature.settings:
        final gear = Path();
        for (var i = 0; i < 40; i++) {
          final angle = i * 2 * math.pi / 40 - math.pi / 2;
          final radius = i % 5 == 0 || i % 5 == 4 ? 16.5 : 20.0;
          final x = 24 + math.cos(angle) * radius;
          final y = 24 + math.sin(angle) * radius;
          if (i == 0) {
            gear.moveTo(x, y);
          } else {
            gear.lineTo(x, y);
          }
        }
        canvas.drawPath(gear..close(), stroke);
        canvas.drawCircle(const Offset(24, 24), 7.5, stroke);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FeaturePainter oldDelegate) =>
      feature != oldDelegate.feature ||
      ink != oldDelegate.ink ||
      accent != oldDelegate.accent;
}
