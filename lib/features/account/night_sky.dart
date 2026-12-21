import 'dart:math' as math;

import 'package:flutter/material.dart';

class NightSky extends StatelessWidget {
  const NightSky({super.key});

  @override
  Widget build(BuildContext context) => const RepaintBoundary(
    child: CustomPaint(size: Size.infinite, painter: _NightSkyPainter()),
  );
}

class _NightSkyPainter extends CustomPainter {
  const _NightSkyPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final area = Offset.zero & size;
    canvas
      ..save()
      ..clipRect(area)
      ..drawRect(
        area,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF0B0822), Color(0xFF23124F), Color(0xFF170E38)],
            stops: [0, 0.42, 0.72],
          ).createShader(area),
      );

    final random = math.Random(7);
    for (var i = 0; i < 130; i++) {
      final center = Offset(
        random.nextDouble() * w,
        random.nextDouble() * h * 0.5,
      );
      canvas.drawCircle(
        center,
        0.4 + random.nextDouble() * 0.9,
        Paint()
          ..color = Colors.white.withValues(
            alpha: 0.25 + random.nextDouble() * 0.65,
          ),
      );
    }

    void ribbon(double y, double height, double phase, Color color) {
      final top = Path(), bottom = <Offset>[];
      for (var i = 0; i <= 40; i++) {
        final x = i / 40 * 1.4 - 0.2;
        final wave =
            math.sin(x * 4.2 + phase) * 0.035 +
            math.sin(x * 9 + phase * 2) * 0.012;
        final point = Offset(x * w, (y + wave - x * 0.07) * h);
        i == 0
            ? top.moveTo(point.dx, point.dy)
            : top.lineTo(point.dx, point.dy);
        bottom.add(point.translate(0, height * h * (0.75 + 0.25 * x)));
      }
      for (final point in bottom.reversed) {
        top.lineTo(point.dx, point.dy);
      }
      top.close();
      canvas.drawPath(
        top,
        Paint()
          ..blendMode = BlendMode.plus
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.045)
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              color.withValues(alpha: 0),
              color.withValues(alpha: 0.62),
              color.withValues(alpha: 0),
            ],
            stops: const [0, 0.62, 1],
          ).createShader(top.getBounds()),
      );
    }

    ribbon(0.10, 0.24, 0.4, const Color(0xFF7C5CFC));
    ribbon(0.18, 0.20, 2.1, const Color(0xFFB65CF0));
    ribbon(0.05, 0.17, 3.6, const Color(0xFF3F7BFF));

    void hills(double y, double height, double phase, Color color) {
      final path = Path()..moveTo(0, h);
      for (var i = 0; i <= 60; i++) {
        final x = i / 60;
        final rise =
            math.sin(x * 5 + phase) * 0.6 +
            math.sin(x * 11 + phase * 1.7) * 0.28 +
            math.sin(x * 23 + phase) * 0.09;
        path.lineTo(x * w, (y - rise * height) * h);
      }
      path
        ..lineTo(w, h)
        ..close();
      canvas.drawPath(path, Paint()..color = color);
    }

    hills(0.42, 0.030, 0.8, const Color(0xFF2B1A5E));
    hills(0.46, 0.026, 2.9, const Color(0xFF1A1040));
    hills(0.51, 0.022, 5.1, const Color(0xFF170E38));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_NightSkyPainter old) => false;
}
