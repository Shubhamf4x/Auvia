import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme.dart';

class Trophy extends StatelessWidget {
  final double height;
  const Trophy({super.key, required this.height});

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size(height * 1.4, height),
        painter: _TrophyPainter(AppColors.textPrimary),
      ),
    );
  }
}

class _TrophyPainter extends CustomPainter {
  final Color color;
  const _TrophyPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.height / 200);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = color;

    final half = Path()
      ..moveTo(0, 12)
      ..lineTo(48, 12)
      ..quadraticBezierTo(53, 12, 53, 17)
      ..quadraticBezierTo(53, 24, 48, 24)
      ..lineTo(0, 24)
      ..moveTo(47, 24)
      ..cubicTo(47, 76, 38, 106, 9, 119)
      ..lineTo(9, 138)
      ..moveTo(49, 38)
      ..cubicTo(70, 28, 88, 38, 84, 60)
      ..cubicTo(80, 84, 58, 92, 37, 94)
      ..moveTo(47, 49)
      ..cubicTo(62, 41, 76, 45, 73, 59)
      ..cubicTo(70, 74, 56, 81, 41, 83)
      ..moveTo(0, 138)
      ..lineTo(18, 138)
      ..quadraticBezierTo(24, 138, 26, 152)
      ..lineTo(0, 152)
      ..moveTo(26, 152)
      ..lineTo(38, 152)
      ..lineTo(38, 176)
      ..lineTo(0, 176)
      ..moveTo(38, 176)
      ..lineTo(50, 176)
      ..lineTo(50, 190)
      ..lineTo(0, 190)
      ..moveTo(5, 82)
      ..lineTo(15, 106)
      ..lineTo(18, 96)
      ..lineTo(27, 97)
      ..lineTo(18, 76);

    canvas.translate(140, 0);
    for (final side in const [1.0, -1.0]) {
      canvas
        ..save()
        ..scale(side, 1)
        ..drawPath(half, line);
      _drawLaurel(canvas, line);
      canvas.restore();
    }
    canvas
      ..drawPath(_rosette(const Offset(0, 61), 25, 22, 12), line)
      ..drawPath(_star(const Offset(0, 61), 13), fill)
      ..drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTRB(-20, 159, 20, 169),
          const Radius.circular(3),
        ),
        line..strokeWidth = 2.4,
      );
    for (final (x, y, radius) in const [
      (-74.0, 14.0, 8.0),
      (78.0, 10.0, 6.0),
      (104.0, 34.0, 4.5),
      (-104.0, 38.0, 4.5),
    ]) {
      canvas.drawPath(_star(Offset(x, y), radius), fill);
    }
  }

  void _drawLaurel(Canvas canvas, Paint line) {
    const center = Offset(28, 92);
    const radius = 86.0;
    Offset at(double angle, [double extra = 0]) =>
        center + Offset(math.cos(angle), math.sin(angle)) * (radius + extra);

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -0.42,
      1.62,
      false,
      line,
    );
    for (var leaf = 0; leaf < 6; leaf++) {
      final angle = 1.05 - leaf * 0.27;
      for (final outward in const [11.0, -11.0]) {
        final base = at(angle);
        final tip = at(angle - 0.2, outward * 1.25);
        final middle = Offset.lerp(base, tip, 0.5)!;
        final along = tip - base;
        final bulge = Offset(-along.dy, along.dx) * 0.34;
        canvas.drawPath(
          Path()
            ..moveTo(base.dx, base.dy)
            ..quadraticBezierTo(
              middle.dx + bulge.dx,
              middle.dy + bulge.dy,
              tip.dx,
              tip.dy,
            )
            ..quadraticBezierTo(
              middle.dx - bulge.dx,
              middle.dy - bulge.dy,
              base.dx,
              base.dy,
            ),
          line,
        );
      }
    }
  }

  Path _rosette(Offset center, double outer, double inner, int petals) {
    final path = Path();
    Offset at(double turn, double radius) =>
        center + Offset.fromDirection(turn * 2 * math.pi / petals, radius);
    final start = at(0, inner);
    path.moveTo(start.dx, start.dy);
    for (var petal = 0; petal < petals; petal++) {
      final control = at(petal + 0.5, outer * 1.16);
      final end = at(petal + 1.0, inner);
      path.quadraticBezierTo(control.dx, control.dy, end.dx, end.dy);
    }
    return path..close();
  }

  Path _star(Offset center, double radius) {
    final path = Path()..moveTo(center.dx, center.dy - radius);
    for (final (x, y) in const [(1, 0), (0, 1), (-1, 0), (0, -1)]) {
      path.quadraticBezierTo(
        center.dx,
        center.dy,
        center.dx + x * radius,
        center.dy + y * radius,
      );
    }
    return path..close();
  }

  @override
  bool shouldRepaint(_TrophyPainter old) => old.color != color;
}
