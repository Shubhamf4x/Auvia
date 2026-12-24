import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme.dart';

class Orb extends StatefulWidget {
  final double size;
  final bool thinking;
  final bool grounded;

  const Orb({
    super.key,
    required this.size,
    this.thinking = false,
    this.grounded = false,
  });

  @override
  State<Orb> createState() => _OrbState();
}

class _OrbState extends State<Orb> with SingleTickerProviderStateMixin {
  late final _life = AnimationController(vsync: this);

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(Orb old) {
    super.didUpdateWidget(old);
    if (old.thinking != widget.thinking) _start();
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  void _start() {
    if (widget.thinking) {
      _life
        ..duration = const Duration(milliseconds: 1800)
        ..repeat();
    } else {
      _greet();
    }
  }

  void _greet() => _life
    ..duration = const Duration(milliseconds: 1500)
    ..forward(from: 0);

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final art = RepaintBoundary(
      child: CustomPaint(
        size: Size(widget.size, widget.size * (widget.grounded ? 1.22 : 1)),
        painter: _OrbPainter(
          life: _life,
          thinking: widget.thinking,
          grounded: widget.grounded,
          colors: AppColors.orb,
        ),
      ),
    );
    return ExcludeSemantics(
      child: widget.grounded ? GestureDetector(onTap: _greet, child: art) : art,
    );
  }
}

class _OrbPainter extends CustomPainter {
  final Animation<double> life;
  final bool thinking;
  final bool grounded;
  final List<Color> colors;

  _OrbPainter({
    required this.life,
    required this.thinking,
    required this.grounded,
    required this.colors,
  }) : super(repaint: life);

  double _blink(double at) =>
      (1 - (life.value - at).abs() / 0.07).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    final [light, mid, deep, warm] = colors;
    final turn = life.value * 2 * math.pi;
    final d = size.width;
    final r = d / 2;
    final hop = grounded
        ? math.sin(life.value * math.pi) * (1 - life.value) * d * 0.09
        : 0.0;
    final center = Offset(r, r - hop);
    final ball = Rect.fromCircle(center: center, radius: r);

    if (grounded) {
      final floor = Rect.fromCenter(
        center: Offset(r, d * 1.1),
        width: d * 0.72,
        height: d * 0.13,
      );
      canvas.drawOval(
        floor,
        Paint()
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, d * 0.055)
          ..shader = LinearGradient(
            colors: [
              warm.withValues(alpha: 0.5),
              mid.withValues(alpha: 0.5),
              deep.withValues(alpha: 0.4),
            ],
          ).createShader(floor),
      );
    }

    void blob(double x, double y, double radius, Color color, double alpha) {
      final spot = Rect.fromCircle(
        center: center + Offset(x, y) * r,
        radius: radius * r,
      );
      canvas.drawRect(
        ball,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: alpha),
              color.withValues(alpha: alpha * 0.55),
              color.withValues(alpha: 0),
            ],
            stops: const [0, 0.45, 1],
          ).createShader(spot),
      );
    }

    final sway = thinking ? math.sin(turn) * 0.16 : 0.0;
    canvas
      ..save()
      ..clipPath(Path()..addOval(ball))
      ..drawRect(ball, Paint()..color = mid);
    blob(0.75 - sway, 0.25, 1.25, deep, 1);
    blob(-0.55 + sway, 0.85, 1.15, warm, 0.95);
    blob(-0.6, -0.55 + sway, 1.15, light, 0.95);
    blob(-0.25, -0.85, 0.75, Colors.white, 0.6);
    canvas
      ..drawOval(
        ball.deflate(d * 0.01),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = d * 0.05
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, d * 0.03)
          ..color = Colors.white.withValues(alpha: 0.42),
      )
      ..restore();

    final open = 1 - 0.88 * math.max(_blink(0.35), _blink(0.62));
    final gaze = Offset(thinking ? math.sin(turn) * 0.1 : 0.04, -0.06) * r;
    for (final side in const [-1.0, 1.0]) {
      final eye = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: center + gaze + Offset(side * r * 0.25, 0),
          width: r * 0.2,
          height: r * 0.44 * open,
        ),
        Radius.circular(r * 0.1),
      );
      if (d >= 40) {
        canvas.drawRRect(
          eye,
          Paint()
            ..color = Colors.white.withValues(alpha: 0.75)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.08),
        );
      }
      canvas.drawRRect(eye, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_OrbPainter old) =>
      old.colors != colors ||
      old.thinking != thinking ||
      old.grounded != grounded;
}
