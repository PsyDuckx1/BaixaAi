import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Vector brand mark "B Traço Único" — Edição Réveillon 2027.
///
/// Reproduces the official 48x48 `docs/favicon.svg` geometry:
/// - Rounded background (`rx=14`)
/// - Soft champagne radial halo above the top-right shoulder
/// - Continuous single-stroke "B" with diagonal champagne -> purple -> teal gradient
/// - Downward download arrow tip on the left stem in the secondary accent color
/// - Two toasting champagne flutes with tilted liquid level, glint cross, and sparkles
class BrandLogo extends StatelessWidget {
  const BrandLogo({
    super.key,
    this.size = 32,
  });

  final double size;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final radius = size * (14 / 48);

    return Semantics(
      label: 'Logo BaixaAi',
      child: Container(
        width: size,
        height: size,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: tokens.logoBackground,
          borderRadius: BorderRadius.circular(radius),
        ),
        child: CustomPaint(
          painter: _SingleStrokeBPainter(
            isDark: isDark,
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
    required this.isDark,
    required this.startColor,
    required this.midColor,
    required this.endColor,
  });

  final bool isDark;
  final Color startColor;
  final Color midColor;
  final Color endColor;

  static const double _viewBoxSize = 48.0;
  static const double _degToRad = math.pi / 180.0;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / _viewBoxSize, size.height / _viewBoxSize);

    // Soft radial champagne glow anchored behind the toasting glasses
    final glowColor = isDark ? const Color(0xFFF3D89A) : const Color(0xFFD6AE62);
    final glowPaint = Paint()
      ..shader = ui.Gradient.radial(
        const Offset(30.2, 9.4),
        12.8,
        [
          glowColor.withValues(alpha: isDark ? 0.30 : 0.24),
          glowColor.withValues(alpha: isDark ? 0.075 : 0.06),
          glowColor.withValues(alpha: 0.0),
        ],
        const [0.0, 0.60, 1.0],
      );
    canvas.drawCircle(const Offset(30.2, 9.4), 12.8, glowPaint);

    // B Traço Único (shifted slightly down/left to give room for the champagne flutes)
    final goldStop = isDark ? const Color(0xFFDEC694) : const Color(0xFFB08A48);

    canvas.save();
    canvas.translate(-0.8, 5.8);
    canvas.translate(24.0, 23.5);
    canvas.scale(0.93, 0.93);
    canvas.translate(-24.0, -23.5);

    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..shader = ui.Gradient.linear(
        const Offset(34, 12),
        const Offset(14, 36),
        [goldStop, startColor, midColor, endColor],
        const [0.0, 0.38, 0.78, 1.0],
      );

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

    // Two toasting champagne flutes
    _paintToastingFlutes(canvas);

    // Glint cross + core + champagne sparkle dots
    final glintColor = isDark ? const Color(0xFFF5CF76) : const Color(0xFF9E6F16);
    final glintCore = isDark ? const Color(0xFFFFF7DF) : const Color(0xFFFFF5DC);
    final dotSub = isDark ? const Color(0xFFE4C585) : const Color(0xFFB88934);

    final glintPaint = Paint()
      ..color = glintColor
      ..strokeWidth = 0.92
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawLine(const Offset(30.2, 1.45), const Offset(30.2, 5.55), glintPaint);
    canvas.drawLine(const Offset(28.601, 3.5), const Offset(31.799, 3.5), glintPaint);

    canvas.drawCircle(
      const Offset(30.2, 3.5),
      0.58,
      Paint()..color = glintCore,
    );

    canvas.drawCircle(
      const Offset(24.2, 5.0),
      0.52,
      Paint()..color = dotSub.withValues(alpha: 0.78),
    );
    canvas.drawCircle(
      const Offset(36.4, 6.8),
      0.56,
      Paint()..color = glintColor.withValues(alpha: 0.82),
    );
    canvas.drawCircle(
      const Offset(10.4, 39.2),
      0.52,
      Paint()..color = dotSub.withValues(alpha: 0.52),
    );
    canvas.drawCircle(
      const Offset(34.8, 39.6),
      0.45,
      Paint()..color = dotSub.withValues(alpha: 0.46),
    );

    canvas.restore();
  }

  void _paintToastingFlutes(Canvas canvas) {
    final glassColor = isDark ? const Color(0xFFDEC694) : const Color(0xFFB08A48);
    final glassFill = Paint()
      ..color = glassColor.withValues(alpha: isDark ? 0.14 : 0.16)
      ..style = PaintingStyle.fill;
    final liquidFill = Paint()
      ..color = glassColor.withValues(alpha: isDark ? 0.48 : 0.44)
      ..style = PaintingStyle.fill;
    final glassStroke = Paint()
      ..color = glassColor
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final bowlPath = Path()
      ..moveTo(-1.7, -9.6)
      ..lineTo(1.7, -9.6)
      ..lineTo(1.8, -3.6)
      ..cubicTo(1.8, -1.2, 0.9, -0.1, 0, -0.1)
      ..cubicTo(-0.9, -0.1, -1.8, -1.2, -1.8, -3.6)
      ..close();

    void drawFlute(double offsetX, double glassDeg, double liquidDeg) {
      canvas.save();
      canvas.translate(offsetX, 0);
      canvas.rotate(glassDeg * _degToRad);

      canvas.drawPath(bowlPath, glassFill);

      canvas.save();
      canvas.clipPath(bowlPath);
      canvas.translate(0, -4.5);
      canvas.rotate(liquidDeg * _degToRad);
      canvas.translate(0, 4.5);
      canvas.drawRect(const Rect.fromLTWH(-5, -5.2, 10, 8), liquidFill);
      canvas.restore();

      canvas.drawPath(bowlPath, glassStroke);
      canvas.drawLine(const Offset(0, 0), const Offset(0, 4.9), glassStroke);
      canvas.drawLine(const Offset(-1.95, 5.0), const Offset(1.95, 5.0), glassStroke);
      canvas.restore();
    }

    canvas.save();
    canvas.translate(30.2, 12.2);
    canvas.scale(0.84, 0.84);
    drawFlute(-5.15, 19.0, -16.2);
    drawFlute(5.15, -19.0, 16.2);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SingleStrokeBPainter oldDelegate) {
    return oldDelegate.isDark != isDark ||
        oldDelegate.startColor != startColor ||
        oldDelegate.midColor != midColor ||
        oldDelegate.endColor != endColor;
  }
}
