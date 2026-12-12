import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Vector brand mark "B Traço Único" in Light and Midnight Purple variants.
///
/// Reproduces the official 48x48 SVG geometry (SPEC v1.3):
/// - Rounded background (`rx=14`)
/// - Continuous single-stroke "B" with diagonal linear gradient (34,12 -> 14,36)
/// - Downward download arrow tip on the left stem in the secondary accent color
class BrandLogo extends StatelessWidget {
  const BrandLogo({
    super.key,
    this.size = 32,
  });

  final double size;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final radius = size * (14 / 48);

    return Semantics(
      label: 'Logo BaixaAi',
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: tokens.logoBackground,
          borderRadius: BorderRadius.circular(radius),
        ),
        child: CustomPaint(
          painter: _SingleStrokeBPainter(
            startColor: tokens.logoGradientStart,
            midColor: tokens.logoGradientMid,
            endColor: tokens.logoGradientEnd,
          ),
        ),
      ),
    );
  }
}

class _SingleStrokeBPainter extends CustomPainter {
  const _SingleStrokeBPainter({
    required this.startColor,
    required this.midColor,
    required this.endColor,
  });

  final Color startColor;
  final Color midColor;
  final Color endColor;

  static const double _viewBoxSize = 48.0;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / _viewBoxSize, size.height / _viewBoxSize);

    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..shader = ui.Gradient.linear(
        const Offset(34, 12),
        const Offset(14, 36),
        [startColor, midColor, endColor],
        const [0.0, 0.70, 1.0],
      );

    // M23 35H28C31.8 35 34.5 32.5 34.5 29C34.5 25.5 31.8 23 28 23H20.5H27
    // C30.5 23 33 20.6 33 17.5C33 14.4 30.5 12 27 12H16V35
    final bPath = Path()
      ..moveTo(23, 35)
      ..lineTo(28, 35)
      ..cubicTo(31.8, 35, 34.5, 32.5, 34.5, 29)
      ..cubicTo(34.5, 25.5, 31.8, 23, 28, 23)
      ..lineTo(20.5, 23)
      ..lineTo(27, 23)
      ..cubicTo(30.5, 23, 33, 20.6, 33, 17.5)
      ..cubicTo(33, 14.4, 30.5, 12, 27, 12)
      ..lineTo(16, 12)
      ..lineTo(16, 35);

    canvas.drawPath(bPath, strokePaint);

    // M11.5 30.5L16 35L20.5 30.5
    final arrowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = endColor;

    final arrowPath = Path()
      ..moveTo(11.5, 30.5)
      ..lineTo(16, 35)
      ..lineTo(20.5, 30.5);

    canvas.drawPath(arrowPath, arrowPaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SingleStrokeBPainter oldDelegate) {
    return oldDelegate.startColor != startColor ||
        oldDelegate.midColor != midColor ||
        oldDelegate.endColor != endColor;
  }
}
