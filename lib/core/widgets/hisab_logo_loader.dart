import 'dart:math' as math;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/widgets.dart';

enum HisabLoaderMotion {
  wedgeRelay(Duration(milliseconds: 1600)),
  receiptFeed(Duration(milliseconds: 2200));

  const HisabLoaderMotion(this.duration);
  final Duration duration;
}

/// Hisab's transparent, indeterminate activity indicator.
class HisabLogoLoader extends StatefulWidget {
  const HisabLogoLoader({
    super.key,
    this.size = 36,
    this.motion = HisabLoaderMotion.wedgeRelay,
    this.semanticsLabel,
  }) : assert(size > 0);

  const HisabLogoLoader.receipt({
    super.key,
    this.size = 36,
    this.semanticsLabel,
  }) : assert(size > 0),
       motion = HisabLoaderMotion.receiptFeed;

  final double size;
  final HisabLoaderMotion motion;
  final String? semanticsLabel;

  @override
  State<HisabLogoLoader> createState() => _HisabLogoLoaderState();
}

class _HisabLogoLoaderState extends State<HisabLogoLoader>
    with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(vsync: this);
  bool _reducedMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reducedMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _updateClock();
  }

  @override
  void didUpdateWidget(HisabLogoLoader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.motion != oldWidget.motion) {
      _clock.reset();
      _updateClock();
    }
  }

  void _updateClock() {
    if (_reducedMotion || !TickerMode.valuesOf(context).enabled) {
      _clock.stop();
    } else if (!_clock.isAnimating) {
      _clock.repeat(period: widget.motion.duration);
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label:
        widget.semanticsLabel ??
        (widget.motion == HisabLoaderMotion.receiptFeed
                ? 'receipt_scanning'
                : 'loading')
            .tr(),
    child: SizedBox.square(
      dimension: widget.size,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _HisabLogoPainter(widget.motion, _clock, _reducedMotion),
        ),
      ),
    ),
  );
}

class _HisabLogoPainter extends CustomPainter {
  _HisabLogoPainter(this.motion, this.clock, this.still)
    : super(repaint: clock);

  final HisabLoaderMotion motion;
  final Animation<double> clock;
  final bool still;

  static const _orange = Color(0xFFD64C24);
  static const _olive = Color(0xFF4F6338);
  static const _apricot = Color(0xFFFFAB8A);
  static final _rindInk = Paint()..color = _olive;
  static final _fruitInk = Paint()..color = _orange;
  static final _paperInk = Paint()..color = const Color(0xFFF8F1DF);
  static final _paperOutline = Paint()
    ..color = _olive
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = 1.8;
  static final _printInk = Paint()
    ..color = _olive
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 2;

  // Original 128-unit geometry from assets/brand/hisab.svg.
  static final _wedges = <Path>[
    Path()
      ..moveTo(56, 5)
      ..cubicTo(47, 4, 33, 11, 26, 19)
      ..relativeCubicTo(-3, 4, -2, 7, 2, 10)
      ..relativeLineTo(26, 21)
      ..relativeCubicTo(4, 3, 6, 1, 6, -3)
      ..lineTo(60, 14)
      ..relativeCubicTo(0, -6, -1, -8, -4, -9)
      ..close(),
    Path()
      ..moveTo(70, 5)
      ..relativeCubicTo(10, 0, 23, 6, 29, 14)
      ..relativeCubicTo(3, 4, 2, 7, -2, 10)
      ..lineTo(70, 50)
      ..relativeCubicTo(-4, 3, -6, 1, -6, -3)
      ..lineTo(64, 14)
      ..relativeCubicTo(0, -6, 2, -9, 6, -9)
      ..close(),
    Path()
      ..moveTo(20, 32)
      ..cubicTo(14, 33, 9, 44, 9, 54)
      ..relativeCubicTo(0, 7, 11, 11, 26, 12)
      ..relativeLineTo(18, 0)
      ..relativeCubicTo(6, 0, 7, -3, 4, -8)
      ..relativeCubicTo(-3, -5, -12, -13, -29, -24)
      ..relativeCubicTo(-3, -2, -5, -3, -8, -2)
      ..close(),
    Path()
      ..moveTo(101, 32)
      ..relativeCubicTo(-5, 0, -9, 4, -17, 10)
      ..lineTo(68, 57)
      ..relativeCubicTo(-5, 6, -5, 9, 1, 9)
      ..relativeCubicTo(9, 0, 17, 0, 23, -2)
      ..relativeCubicTo(3, -7, 8, -11, 16, -13)
      ..relativeLineTo(6, -2)
      ..relativeCubicTo(-2, -9, -7, -17, -13, -17)
      ..close(),
  ];
  static final _body = Path()
    ..moveTo(6, 57)
    ..relativeCubicTo(4, 9, 20, 14, 47, 14)
    ..relativeCubicTo(14, 0, 26, 0, 38, -2)
    ..relativeLineTo(0, 5)
    ..relativeCubicTo(-9, 1, -16, 6, -16, 15)
    ..relativeCubicTo(0, 8, 5, 13, 13, 13)
    ..relativeLineTo(17, 0)
    ..relativeCubicTo(-10, 12, -26, 20, -44, 20)
    ..cubicTo(31, 122, 5, 102, 5, 75)
    ..relativeCubicTo(0, -8, 0, -14, 1, -18)
    ..close();
  static final _leaf = Path()
    ..moveTo(95, 72)
    ..relativeCubicTo(-2, -11, 2, -17, 12, -20)
    ..relativeCubicTo(5, -1, 9, -2, 12, -5)
    ..relativeCubicTo(2, 11, -2, 19, -10, 22)
    ..relativeCubicTo(-6, 2, -10, 1, -14, 3)
    ..close();
  static final _clasp = Path()
    ..fillType = PathFillType.evenOdd
    ..moveTo(113, 72)
    ..relativeCubicTo(2, 1, 3, 4, 3, 7)
    ..relativeLineTo(0, 11)
    ..relativeCubicTo(0, 6, -3, 9, -9, 9)
    ..lineTo(88, 99)
    ..relativeCubicTo(-6, 0, -10, -4, -10, -10)
    ..relativeCubicTo(0, -6, 4, -10, 10, -11)
    ..relativeLineTo(13, -1)
    ..relativeCubicTo(6, 0, 10, -2, 12, -5)
    ..close()
    ..addOval(const Rect.fromLTWH(84, 83, 10, 10));
  static final _slip = Path()
    ..moveTo(0, 3)
    ..lineTo(4, 0)
    ..lineTo(8, 3)
    ..lineTo(12, 0)
    ..lineTo(16, 3)
    ..lineTo(20, 0)
    ..lineTo(24, 3)
    ..lineTo(28, 0)
    ..lineTo(32, 3)
    ..lineTo(32, 57)
    ..lineTo(0, 57)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width, size.height) / 148;
    if (scale <= 0) return;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    // Match the visible horizontal center of the master SVG's viewBox.
    canvas.translate(-62, -64);
    final phase = clock.value;
    if (!still && motion == HisabLoaderMotion.wedgeRelay) {
      _paintWedgeRelay(canvas, phase);
    } else {
      for (final wedge in _wedges) {
        canvas.drawPath(wedge, _fruitInk);
      }
      if (!still) _paintReceipt(canvas, phase);
    }
    canvas.drawPath(_body, _rindInk);
    canvas.drawPath(_leaf, _rindInk);
    canvas.drawPath(_clasp, _rindInk);
    canvas.restore();
  }

  void _paintWedgeRelay(Canvas canvas, double phase) {
    const peaks = [0.34, 0.50, 0.18, 0.66];
    const sideways = [-2.0, 2.0, -5.0, 5.0];
    const halfWidth = 0.19;
    final ink = Paint();
    for (var i = 0; i < _wedges.length; i++) {
      final distance = ((phase - peaks[i] + 0.5) % 1.0 - 0.5).abs();
      final lift = distance >= halfWidth
          ? 0.0
          : (1 + math.cos(math.pi * distance / halfWidth)) / 2;
      ink.color = Color.lerp(_orange, _apricot, 0.46 * lift)!;
      canvas.save();
      canvas.translate(sideways[i] * lift, -11 * lift);
      canvas.drawPath(_wedges[i], ink);
      canvas.restore();
    }
  }

  void _paintReceipt(Canvas canvas, double phase) {
    double ramp(double start, double end) {
      final x = ((phase - start) / (end - start)).clamp(0.0, 1.0).toDouble();
      return x * x * (3 - 2 * x);
    }

    final rise = ramp(0.05, 0.36) * (1 - ramp(0.60, 0.89));
    canvas.save();
    canvas.clipRect(const Rect.fromLTRB(-9, -10, 139, 70));
    canvas.translate(61 + 3 * rise, 73 - 58 * rise);
    canvas.rotate(-0.16 * rise);
    canvas.drawPath(_slip, _paperInk);
    canvas.drawPath(_slip, _paperOutline);
    for (final y in [12.0, 20.0, 28.0]) {
      canvas.drawLine(Offset(6, y), Offset(y == 28 ? 17 : 25, y), _printInk);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HisabLogoPainter oldDelegate) =>
      motion != oldDelegate.motion ||
      clock != oldDelegate.clock ||
      still != oldDelegate.still;
}
