import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Vector brand mark "B Traço Único" in Light and Midnight Purple variants.
///
/// Reproduces the official 48x48 SVG geometry (SPEC v1.3):
/// - Rounded background (`rx=14`)
/// - Continuous single-stroke "B" with diagonal linear gradient (34,12 -> 14,36)
/// - Downward download arrow tip on the left stem in the secondary accent color
/// - Seasonal Santa hat anchored consistently on the top-right shoulder of "B"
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
    canvas.translate(0, 2);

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

    // Gorrinho de Natal ancorado no mesmo ponto do ombro superior direito do B
    _paintSantaHat(canvas);

    canvas.restore();
  }

  void _paintSantaHat(Canvas canvas) {
    canvas.save();
    canvas.translate(17.5, -2.5);
    canvas.translate(16, 25);
    canvas.rotate(12 * 3.141592653589793 / 180.0);
    canvas.scale(0.56, 0.56);
    canvas.translate(-16, -25);

    final conePath = Path()
      ..moveTo(5, 24)
      ..cubicTo(6.5, 14, 13, 5.5, 23, 5.5)
      ..cubicTo(27, 5.5, 31.5, 8.5, 35.5, 15)
      ..lineTo(37.5, 19.5)
      ..lineTo(31.2, 18.2)
      ..cubicTo(29.2, 14, 26, 11.6, 22, 12.2)
      ..cubicTo(24.5, 15, 26.2, 19, 26.8, 24)
      ..close();
    canvas.drawPath(
      conePath,
      Paint()
        ..color = const Color(0xFFDC2626)
        ..style = PaintingStyle.fill,
    );

    final shadowPath = Path()
      ..moveTo(22, 12.2)
      ..cubicTo(26, 11.6, 29.2, 14, 31.2, 18.2)
      ..lineTo(37.5, 19.5)
      ..lineTo(35.5, 15)
      ..cubicTo(32.8, 10.5, 29.5, 7.8, 25.5, 6.4)
      ..cubicTo(27.2, 8.8, 26.8, 11, 22, 12.2)
      ..close();
    canvas.drawPath(
      shadowPath,
      Paint()
        ..color = const Color(0xFFB91C1C)
        ..style = PaintingStyle.fill,
    );

    final cuffShadow = Path()
      ..moveTo(5, 24)
      ..lineTo(26.8, 24)
      ..lineTo(26.8, 22.4)
      ..lineTo(5.2, 22.4)
      ..close();
    canvas.drawPath(
      cuffShadow,
      Paint()
        ..color = const Color(0x47991B1B)
        ..style = PaintingStyle.fill,
    );

    final whiteFill = Paint()
      ..color = const Color(0xFFF8FAFC)
      ..style = PaintingStyle.fill;
    final whiteStroke = Paint()
      ..color = const Color(0xFFCBD5E1)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;

    final brimPath = Path()
      ..moveTo(4.8, 22.8)
      ..cubicTo(10, 21.8, 21.8, 21.8, 27.2, 22.8)
      ..cubicTo(29.2, 23.2, 29.5, 27.2, 27.2, 27.8)
      ..cubicTo(21.8, 28.8, 10, 28.8, 4.8, 27.8)
      ..cubicTo(2.6, 27.2, 2.8, 23.2, 4.8, 22.8)
      ..close();
    canvas.drawPath(brimPath, whiteFill);
    canvas.drawPath(brimPath, whiteStroke);

    canvas.drawCircle(const Offset(38, 20.8), 4.1, whiteFill);
    canvas.drawCircle(const Offset(38, 20.8), 4.1, whiteStroke);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SingleStrokeBPainter oldDelegate) {
    return oldDelegate.startColor != startColor ||
        oldDelegate.midColor != midColor ||
        oldDelegate.endColor != endColor;
  }
}
