import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/theme.dart';

class LaunchLogo extends StatefulWidget {
  final VoidCallback? onDone;
  const LaunchLogo({super.key, this.onDone});

  @override
  State<LaunchLogo> createState() => _LaunchLogoState();
}

class _LaunchLogoState extends State<LaunchLogo>
    with SingleTickerProviderStateMixin {
  static const _length = Duration(milliseconds: 2300);
  static const _longestFrame = Duration(milliseconds: 40);

  final _time = ValueNotifier(0.0);
  late final _ticker = createTicker(_advance);
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        _time.value = 1;
        widget.onDone?.call();
      } else {
        _ticker.start();
      }
    });
  }

  void _advance(Duration elapsed) {
    final passed = elapsed - _last;
    _last = elapsed;
    final step = passed > _longestFrame ? _longestFrame : passed;
    _time.value = math.min(
      1,
      _time.value + step.inMicroseconds / _length.inMicroseconds,
    );
    if (_time.value < 1) return;
    _ticker.stop();
    widget.onDone?.call();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final side = math.min(
      MediaQuery.sizeOf(context).shortestSide * 0.62,
      280.0,
    );
    return Semantics(
      label: 'Auvia',
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.square(side),
          painter: _LogoPainter(time: _time, isLight: AppColors.isLight),
        ),
      ),
    );
  }
}

class _LogoPainter extends CustomPainter {
  static const _dark = [Color(0xFF6F6C86), Color(0xFF4B4860)];
  static const _darkEdge = Color(0xFF353246);
  static const _white = [Color(0xFFF7F5FF), Color(0xFFD8D2EE)];
  static const _whiteEdge = Color(0xFFA9A0CB);
  static const _under = [Color(0xFFBDB4DB), Color(0xFF978CBB)];
  static const _star = [Color(0xFFA581FF), Color(0xFF4A1FC9)];
  static const _shades = [0.55, 0.72, 1.0, 0.82, 0.74, 0.34, 0.0, 0.18];

  static const _arrive = Cubic(0.4, 0.1, 0.16, 1);
  static const _middle = Offset(502, 526);
  static const _thickness = 46.0;
  static const _layers = 14;
  static const _fold = 138.0;
  static const _whiteBox = Rect.fromLTRB(432, 330, 830, 850);
  static const _darkBox = Rect.fromLTWH(-190, -250, 380, 490);
  static const _starAt = Offset(452, 552);

  static final _darkPage = Path()
    ..addRRect(RRect.fromRectAndRadius(_darkBox, const Radius.circular(66)));
  static final _whitePage = _drawWhitePage();
  static final _corner = _drawCorner();
  static final _wholePage = Path()
    ..addRRect(RRect.fromRectAndRadius(_whiteBox, const Radius.circular(66)));
  static final _flatCorner = _drawFlatCorner();
  static final _facets = [for (var i = 0; i < 8; i++) _drawFacet(i)];

  final ValueNotifier<double> time;
  final bool isLight;

  _LogoPainter({required this.time, required this.isLight})
    : super(repaint: time);

  static Path _drawWhitePage() {
    final Rect(left: l, top: t, right: r, bottom: b) = _whiteBox;
    const c = 66.0, f = _fold, round = Radius.circular(c);
    return Path()
      ..moveTo(l + c, t)
      ..lineTo(r - f - 18, t)
      ..quadraticBezierTo(r - f, t, r - f + 14, t + 14)
      ..lineTo(r - 14, t + f - 14)
      ..quadraticBezierTo(r, t + f, r, t + f + 18)
      ..lineTo(r, b - c)
      ..arcToPoint(Offset(r - c, b), radius: round)
      ..lineTo(l + c, b)
      ..arcToPoint(Offset(l, b - c), radius: round)
      ..lineTo(l, t + c)
      ..arcToPoint(Offset(l + c, t), radius: round)
      ..close();
  }

  static Path _drawFlatCorner() {
    final Rect(top: t, right: r) = _whiteBox;
    const f = _fold;
    return Path()
      ..moveTo(r - f, t)
      ..lineTo(r, t + f)
      ..lineTo(r - f + 60, t + f)
      ..quadraticBezierTo(r - f, t + f, r - f, t + f - 60)
      ..close();
  }

  static Path _drawCorner() {
    final Rect(top: t, right: r) = _whiteBox;
    const f = _fold;
    return Path()
      ..moveTo(r - f - 14, t + 1)
      ..quadraticBezierTo(r - f - 2, t + 2, r - f + 14, t + 14)
      ..lineTo(r - 14, t + f - 14)
      ..quadraticBezierTo(r - 2, t + f - 2, r - 1, t + f + 14)
      ..quadraticBezierTo(r - 8, t + f, r - 30, t + f)
      ..lineTo(r - f + 40, t + f)
      ..quadraticBezierTo(r - f, t + f, r - f, t + f - 40)
      ..lineTo(r - f, t + 30)
      ..quadraticBezierTo(r - f, t + 8, r - f - 14, t + 1)
      ..close();
  }

  static ({Path path, double slopeX, double slopeY}) _drawFacet(int i) {
    const tip = 222.0, waist = 88.0, height = 70.0;
    Offset at(double angle, double distance) =>
        Offset(math.cos(angle), math.sin(angle)) * distance;
    final tipAngle = ((i + 1) ~/ 2 - 1) * math.pi / 2;
    final sideAngle = (i ~/ 2) * math.pi / 2 - math.pi / 4;
    final end = at(tipAngle, tip);
    final side = at(sideAngle, waist);
    final bend = at(tipAngle, waist * math.sqrt2);
    final area = end.dx * side.dy - end.dy * side.dx;
    return (
      path: Path()
        ..moveTo(0, 0)
        ..lineTo(end.dx, end.dy)
        ..quadraticBezierTo(bend.dx, bend.dy, side.dx, side.dy)
        ..close(),
      slopeX: height * (side.dy - end.dy) / area,
      slopeY: height * (end.dx - side.dx) / area,
    );
  }

  double _part(double from, double to, Curve curve) =>
      curve.transform(((time.value - from) / (to - from)).clamp(0.0, 1.0));

  static double _facing(Matrix4 pose, Offset at) {
    Offset spot(double x, double y) =>
        MatrixUtils.transformPoint(pose, at + Offset(x, y));
    final zero = spot(0, 0);
    final x = spot(10, 0) - zero;
    final y = spot(0, 10) - zero;
    final area = x.dx * y.dy - x.dy * y.dx;
    return area / math.max(x.distance * y.distance, 0.001);
  }

  static Shader _fill(List<Color> colors, Rect box, double light) =>
      ui.Gradient.linear(box.topLeft, box.bottomRight, [
        for (final color in colors)
          Color.lerp(const Color(0xFF17142A), color, light)!,
      ]);

  void _on(Canvas canvas, Matrix4 pose, VoidCallback draw) {
    canvas
      ..save()
      ..transform(pose.storage);
    draw();
    canvas.restore();
  }

  void _page(
    Canvas canvas,
    Matrix4 pose,
    Path path,
    Rect box, {
    required List<Color> front,
    required List<Color> back,
    required Color edge,
    required double landed,
  }) {
    final facing = _facing(pose, box.center);
    final light = 0.62 + 0.38 * facing.abs().clamp(0.0, 1.0);
    if (landed > 0) {
      _on(canvas, pose, () {
        canvas.drawPath(
          path.shift(Offset(0, 16 + 50 * (1 - landed))),
          Paint()
            ..color = (isLight ? const Color(0xFF1B1638) : Colors.black)
                .withValues(alpha: 0.32 * landed)
            ..maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              22 + 40 * (1 - landed),
            ),
        );
      });
    }
    void layer(double depth, Paint paint) => _on(
      canvas,
      pose.clone()..translateByDouble(0, 0, depth, 1),
      () => canvas.drawPath(path, paint),
    );
    final side = Paint()
      ..color = Color.lerp(const Color(0xFF17142A), edge, light)!;
    for (var i = 1; i < _layers; i++) {
      final step = facing > 0 ? _layers - i : i;
      layer(_thickness * step / _layers, side);
    }
    layer(
      facing > 0 ? 0 : _thickness,
      Paint()..shader = _fill(facing > 0 ? front : back, box, light),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final camera = _part(0, 0.95, Curves.easeInOutCubic);
    final dark = _part(0, 0.6, _arrive);
    final white = _part(0.04, 0.64, _arrive);
    final fold = _part(0.46, 0.72, Curves.easeInOutCubic);
    final star = _part(0.56, 0.88, const Cubic(0.2, 1.25, 0.4, 1));
    final glow =
        _part(0.56, 0.72, Curves.easeOut) *
        (1 - _part(0.72, 1, Curves.easeInOut));
    final sweep = _part(0.72, 1, Curves.easeInOutSine);
    final press = math.sin(_part(0.5, 0.72, Curves.easeInOut) * math.pi);

    final scale = size.width / 720;
    final view = Matrix4.translationValues(size.width / 2, size.height / 2, 0)
      ..scaleByDouble(scale, scale, scale, 1)
      ..multiply(Matrix4.identity()..setEntry(3, 2, 0.0009))
      ..rotateX(-0.4 + 0.28 * camera)
      ..rotateY(-0.5 + 0.68 * camera)
      ..translateByDouble(-_middle.dx, -_middle.dy, 34 * press, 1);

    if (dark > 0) {
      final away = 1 - dark;
      _page(
        canvas,
        view.clone()
          ..translateByDouble(
            388 - 660 * away,
            476 - 200 * math.sin(dark * math.pi) - 260 * away,
            96 + 620 * away,
            1,
          )
          ..rotateY(-4.4 * away)
          ..rotateX(0.7 * away)
          ..rotateZ(-16 * math.pi / 180 - 0.5 * away),
        _darkPage,
        _darkBox,
        front: _dark,
        back: _dark,
        edge: _darkEdge,
        landed: _part(0.36, 0.6, Curves.easeOut),
      );
    }

    if (white > 0) {
      final away = 1 - white;
      final center = _whiteBox.center;
      final pose = view.clone()
        ..translateByDouble(
          center.dx + 640 * away,
          center.dy + 200 * math.sin(white * math.pi) + 260 * away,
          480 * away - 260 * math.sin(white * math.pi),
          1,
        )
        ..rotateY(4.4 * away)
        ..rotateX(-0.7 * away)
        ..rotateZ(0.5 * away)
        ..translateByDouble(-center.dx, -center.dy, 0, 1);
      _page(
        canvas,
        pose,
        fold == 0 ? _wholePage : _whitePage,
        _whiteBox,
        front: _white,
        back: _under,
        edge: _whiteEdge,
        landed: _part(0.4, 0.64, Curves.easeOut),
      );
      if (sweep > 0 && sweep < 1) _shine(canvas, pose, sweep);
      if (fold > 0) _foldCorner(canvas, pose, fold);
    }

    if (star > 0) _drawStar(canvas, view, star, glow);
  }

  void _shine(Canvas canvas, Matrix4 pose, double sweep) {
    final x = ui.lerpDouble(_whiteBox.left - 260, _whiteBox.right + 60, sweep)!;
    _on(canvas, pose, () {
      canvas.drawPath(
        _whitePage,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(x, _whiteBox.top),
            Offset(x + 200, _whiteBox.top + 90),
            [
              Colors.white.withValues(alpha: 0),
              Colors.white.withValues(alpha: 0.85),
              Colors.white.withValues(alpha: 0),
            ],
            const [0, 0.5, 1],
          ),
      );
    });
  }

  void _foldCorner(Canvas canvas, Matrix4 pose, double fold) {
    final hinge = Offset(_whiteBox.right - _fold, _whiteBox.top);
    final box = hinge & const Size.square(_fold);
    if (fold > 0.5) {
      _on(canvas, pose, () {
        canvas
          ..clipPath(_whitePage)
          ..drawPath(
            _corner.shift(const Offset(-6, 12)),
            Paint()
              ..color = Colors.black.withValues(alpha: 0.28 * (fold * 2 - 1))
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
          );
      });
    }
    final flap = pose.clone()
      ..translateByDouble(hinge.dx, hinge.dy, 0, 1)
      ..rotateZ(math.pi / 4)
      ..rotateX(math.pi * (1 - fold))
      ..rotateZ(-math.pi / 4)
      ..translateByDouble(-hinge.dx, -hinge.dy, 0, 1);
    final facing = _facing(flap, box.center);
    _on(
      canvas,
      flap,
      () => canvas.drawPath(
        fold > 0.75 ? _corner : _flatCorner,
        Paint()
          ..shader = _fill(
            facing > 0 ? _under : [_white.first, _white.first],
            box,
            0.75 + 0.25 * facing.abs().clamp(0.0, 1.0),
          ),
      ),
    );
  }

  void _drawStar(Canvas canvas, Matrix4 view, double star, double glow) {
    final away = 1 - star;
    final pose = view.clone()
      ..translateByDouble(_starAt.dx, _starAt.dy, -20 - 260 * away, 1)
      ..rotateY(-1.5 * away)
      ..rotateZ(-2.2 * away)
      ..scaleByDouble(star, star, star, 1);
    _on(canvas, view, () {
      canvas.drawCircle(
        _starAt,
        330,
        Paint()
          ..shader = ui.Gradient.radial(_starAt, 330, [
            _star.first.withValues(alpha: 0.6 * glow),
            _star.first.withValues(alpha: 0),
          ]),
      );
    });
    _on(canvas, pose, () {
      final shadow = Path();
      for (final facet in _facets) {
        shadow.addPath(facet.path, const Offset(4, 18));
      }
      canvas.drawPath(
        shadow,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.42 * star.clamp(0.0, 1.0))
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
      );
    });
    for (final outline in const [true, false]) {
      for (final (i, facet) in _facets.indexed) {
        final tilt = Matrix4.identity()
          ..setEntry(2, 0, facet.slopeX)
          ..setEntry(2, 1, facet.slopeY)
          ..setEntry(2, 3, -70);
        final paint = Paint()
          ..color = Color.lerp(_star.first, _star.last, _shades[i])!;
        if (outline) {
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = 9
            ..strokeJoin = StrokeJoin.round;
        }
        _on(
          canvas,
          pose.clone()..multiply(tilt),
          () => canvas.drawPath(facet.path, paint),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.isLight != isLight;
}
