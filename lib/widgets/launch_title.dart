import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme.dart';

class LaunchTitle extends StatefulWidget {
  final VoidCallback? onDone;
  const LaunchTitle({super.key, this.onDone});

  @override
  State<LaunchTitle> createState() => _LaunchTitleState();
}

class _LaunchTitleState extends State<LaunchTitle>
    with SingleTickerProviderStateMixin {
  static const _length = Duration(milliseconds: 1700);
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
    final width = math.min(MediaQuery.sizeOf(context).width * 0.62, 300.0);
    final light = AppColors.isLight;
    return Semantics(
      label: 'Auvia',
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size(width, width * 0.6),
          painter: _TitlePainter(
            time: _time,
            fontSize: width * 0.36,
            face: light
                ? [
                    Color.lerp(AppColors.accent, Colors.white, 0.34)!,
                    AppColors.accent,
                  ]
                : [Colors.white, AppColors.accentSoft],
            shine: Colors.white.withValues(alpha: light ? 0.7 : 1),
            near: Color.lerp(AppColors.accentDeep, Colors.black, 0.08)!,
            far: Color.lerp(
              AppColors.accentDeep,
              Colors.black,
              light ? 0.42 : 0.6,
            )!,
          ),
        ),
      ),
    );
  }
}

class _TitlePainter extends CustomPainter {
  static const _word = 'Auvia';
  static const _layers = 14;
  static const _turn = Cubic(0.16, 0.84, 0.3, 1);

  final ValueNotifier<double> time;
  final double fontSize;
  final List<Color> face;
  final Color shine;
  final Color near;
  final Color far;

  late final _whole = _text(_word, Paint());
  late final _starts = [
    for (var i = 0; i < _word.length; i++)
      _whole.getOffsetForCaret(TextPosition(offset: i), Rect.zero).dx,
    _whole.width,
  ];
  late final _sides = [
    for (var layer = 0; layer < _layers; layer++)
      [
        for (final letter in _word.split(''))
          _text(
            letter,
            Paint()..color = Color.lerp(near, far, layer / (_layers - 1))!,
          ),
      ],
  ];

  _TitlePainter({
    required this.time,
    required this.fontSize,
    required this.face,
    required this.shine,
    required this.near,
    required this.far,
  }) : super(repaint: time);

  TextPainter _text(String text, Paint paint) => TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: 'Manrope',
        fontSize: fontSize,
        fontWeight: FontWeight.w700,
        height: 1,
        letterSpacing: fontSize * 0.02,
        foreground: paint,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  double _part(double from, double to, Curve curve) =>
      curve.transform(((time.value - from) / (to - from)).clamp(0.0, 1.0));

  @override
  void paint(Canvas canvas, Size size) {
    final camera = _part(0, 0.94, Curves.easeInOutCubic);
    final settled = _part(0.3, 0.9, Curves.easeOutCubic);
    final sweep = _part(0.52, 1, Curves.easeInOutSine);
    final wide = _whole.width;
    final tall = _whole.height;

    final floor = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2 + tall * 0.66),
      width: wide * (0.5 + 0.42 * settled),
      height: tall * 0.1,
    );
    canvas.drawOval(
      floor,
      Paint()
        ..color = near.withValues(alpha: 0.42 * settled)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, tall * 0.09),
    );

    final view = Matrix4.translationValues(size.width / 2, size.height / 2, 0)
      ..multiply(Matrix4.identity()..setEntry(3, 2, 0.26 / wide))
      ..rotateX(-0.12 - 0.12 * camera)
      ..rotateY(0.62 - 0.76 * camera);

    final light = Rect.fromLTWH(
      -wide * 0.7 + sweep * wide * 2,
      0,
      wide * 0.5,
      tall,
    );
    for (var i = 0; i < _word.length; i++) {
      final enter = 0.07 * i;
      final turn = _part(enter, enter + 0.6, _turn);
      if (turn == 0) continue;
      final middle = (_starts[i] + _starts[i + 1]) / 2;
      final half = (_starts[i + 1] - _starts[i]) / 2;
      final pose = view.clone()
        ..translateByDouble(
          middle - wide / 2,
          (1 - turn) * tall * 0.45,
          (1 - turn) * wide * 0.9,
          1,
        )
        ..rotateY((1 - turn) * -1.9)
        ..rotateX((1 - turn) * 0.5);

      void layer(TextPainter letter, double depth) {
        canvas
          ..save()
          ..transform(
            (pose.clone()..translateByDouble(-half, -tall / 2, depth, 1))
                .storage,
          );
        letter.paint(canvas, Offset.zero);
        canvas.restore();
      }

      final thick = fontSize * 0.2;
      for (var l = _layers - 1; l >= 0; l--) {
        layer(_sides[l][i], thick * (l + 1) / _layers);
      }
      final span = Rect.fromLTWH(-_starts[i], 0, wide, tall);
      final front = _text(
        _word[i],
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: face,
          ).createShader(span),
      );
      layer(front, 0);
      if (sweep > 0 && sweep < 1) {
        layer(
          _text(
            _word[i],
            Paint()
              ..shader = LinearGradient(
                begin: const Alignment(-1, -0.4),
                end: const Alignment(1, 0.4),
                colors: [
                  shine.withValues(alpha: 0),
                  shine,
                  shine.withValues(alpha: 0),
                ],
              ).createShader(light.translate(-_starts[i], 0)),
          ),
          0,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_TitlePainter old) =>
      old.fontSize != fontSize ||
      old.face.first != face.first ||
      old.far != far;
}
