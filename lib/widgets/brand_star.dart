import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme.dart';

class BrandStar extends StatelessWidget {
  final double size;
  const BrandStar({super.key, required this.size});

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    return CustomPaint(
      size: Size.square(size),
      painter: _StarPainter(
        Color.lerp(AppColors.accentSoft, Colors.white, 0.3)!,
        AppColors.accentDeep,
      ),
    );
  }
}

class PulsingStar extends StatefulWidget {
  final double size;
  const PulsingStar({super.key, required this.size});

  @override
  State<PulsingStar> createState() => _PulsingStarState();
}

class _PulsingStarState extends State<PulsingStar>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScaleTransition(
    scale: Tween(
      begin: 0.68,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _pulse, curve: Curves.easeInOut)),
    child: BrandStar(size: widget.size),
  );
}

class _StarPainter extends CustomPainter {
  static const _shades = [0.55, 0.72, 1.0, 0.82, 0.74, 0.34, 0.0, 0.18];

  final Color light;
  final Color deep;
  const _StarPainter(this.light, this.deep);

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final tip = size.shortestSide / 2;
    final waist = tip * 0.4;
    Offset at(double angle, double distance) =>
        center + Offset(math.cos(angle), math.sin(angle)) * distance;

    for (var i = 0; i < 8; i++) {
      final tipAngle = ((i + 1) ~/ 2 - 1) * math.pi / 2;
      final waistAngle = (i ~/ 2) * math.pi / 2 - math.pi / 4;
      final end = at(tipAngle, tip);
      final bend = at(tipAngle, waist * math.sqrt2);
      final side = at(waistAngle, waist);
      final facet = Path()
        ..moveTo(center.dx, center.dy)
        ..lineTo(end.dx, end.dy)
        ..quadraticBezierTo(bend.dx, bend.dy, side.dx, side.dy)
        ..close();
      final paint = Paint()..color = Color.lerp(light, deep, _shades[i])!;
      canvas
        ..drawPath(facet, paint)
        ..drawPath(
          facet,
          paint
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = size.shortestSide * 0.018,
        );
    }
  }

  @override
  bool shouldRepaint(_StarPainter old) =>
      old.light != light || old.deep != deep;
}
