import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Official vector wordmark "BaixaAi — Traço Único" in Light and Midnight Purple variants.
///
/// Reproduces the official `0 0 360 88` SVG geometry (SPEC v1.3.2):
/// - Continuous single-stroke "B" mirroring [BrandLogo]
/// - Monoline rounded "aixa" in `tokens.textPrimary` with accent dot on the first "i"
/// - Diagonal gradient `monoAi` on the rounded-apex "A"
/// - Secondary accent final "i" topped with a downward download chevron
class BrandWordmark extends StatelessWidget {
  const BrandWordmark({
    super.key,
    this.width,
    this.height,
  });

  static const double viewBoxWidth = 360.0;
  static const double viewBoxHeight = 88.0;
  static const double aspectRatio = viewBoxWidth / viewBoxHeight;
  static const double _defaultHeight = 22.0;

  final double? width;
  final double? height;

  Size get resolvedSize {
    if (width != null && height != null) {
      return Size(width!, height!);
    }
    if (width != null) {
      return Size(width!, width! / aspectRatio);
    }
    final h = height ?? _defaultHeight;
    return Size(h * aspectRatio, h);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final size = resolvedSize;

    return Semantics(
      label: 'BaixaAi',
      container: true,
      child: SizedBox(
        width: size.width,
        height: size.height,
        child: CustomPaint(
          size: size,
          painter: BrandWordmarkPainter(
            textColor: tokens.textPrimary,
            gradientStart: tokens.logoGradientStart,
            gradientMid: tokens.logoGradientMid,
            gradientEnd: tokens.logoGradientEnd,
          ),
        ),
      ),
    );
  }
}

@visibleForTesting
class BrandWordmarkPainter extends CustomPainter {
  const BrandWordmarkPainter({
    required this.textColor,
    required this.gradientStart,
    required this.gradientMid,
    required this.gradientEnd,
  });

  final Color textColor;
  final Color gradientStart;
  final Color gradientMid;
  final Color gradientEnd;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(
      size.width / BrandWordmark.viewBoxWidth,
      size.height / BrandWordmark.viewBoxHeight,
    );

    final baseStrokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..color = textColor
      ..strokeWidth = 9.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // B: M51 68 H63 C71 68 76.5 62.8 76.5 55.8 C76.5 48.8 71 43.8 63 43.8
    //    H46 H60.5 C68 43.8 73.5 39 73.5 32.5 C73.5 26 68 21 60.5 21 H37.5 V68
    final bPath = Path()
      ..moveTo(51, 68)
      ..lineTo(63, 68)
      ..cubicTo(71, 68, 76.5, 62.8, 76.5, 55.8)
      ..cubicTo(76.5, 48.8, 71, 43.8, 63, 43.8)
      ..lineTo(46, 43.8)
      ..lineTo(60.5, 43.8)
      ..cubicTo(68, 43.8, 73.5, 39, 73.5, 32.5)
      ..cubicTo(73.5, 26, 68, 21, 60.5, 21)
      ..lineTo(37.5, 21)
      ..lineTo(37.5, 68);
    canvas.drawPath(bPath, baseStrokePaint);

    // First 'a': circle(107, 53.5, r=14.5) + M121.5 39 V68
    canvas.drawCircle(const Offset(107, 53.5), 14.5, baseStrokePaint);
    canvas.drawLine(
      const Offset(121.5, 39),
      const Offset(121.5, 68),
      baseStrokePaint,
    );

    // First 'i': M141 40 V68 + dot circle(141, 23, r=4.8)
    canvas.drawLine(
      const Offset(141, 40),
      const Offset(141, 68),
      baseStrokePaint,
    );
    final dotPaint = Paint()
      ..style = PaintingStyle.fill
      ..color = gradientStart;
    canvas.drawCircle(const Offset(141, 23), 4.8, dotPaint);

    // 'x': M162 40 L188 68 M188 40 L162 68
    final xPath = Path()
      ..moveTo(162, 40)
      ..lineTo(188, 68)
      ..moveTo(188, 40)
      ..lineTo(162, 68);
    canvas.drawPath(xPath, baseStrokePaint);

    // Second 'a': circle(222, 53.5, r=14.5) + M236.5 39 V68
    canvas.drawCircle(const Offset(222, 53.5), 14.5, baseStrokePaint);
    canvas.drawLine(
      const Offset(236.5, 39),
      const Offset(236.5, 68),
      baseStrokePaint,
    );

    // Gradient monoAi: (262, 20) -> (326, 70), stops 0%, 65%, 100%
    final aiShader = ui.Gradient.linear(
      const Offset(262, 20),
      const Offset(326, 70),
      [gradientStart, gradientMid, gradientEnd],
      const [0.0, 0.65, 1.0],
    );

    // 'A': M259 68 L275 26.5 C276.5 22.8 279.5 22.8 281 26.5 L297 68
    final aStrokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..shader = aiShader;

    final aPath = Path()
      ..moveTo(259, 68)
      ..lineTo(275, 26.5)
      ..cubicTo(276.5, 22.8, 279.5, 22.8, 281, 26.5)
      ..lineTo(297, 68);
    canvas.drawPath(aPath, aStrokePaint);

    // 'A' crossbar: M266.5 54.5 H289.5 (stroke-width 8.8)
    final aCrossbarPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8.8
      ..strokeCap = StrokeCap.round
      ..shader = aiShader;

    canvas.drawLine(
      const Offset(266.5, 54.5),
      const Offset(289.5, 54.5),
      aCrossbarPaint,
    );

    // Second 'i' stem: M318 40 V68 (stroke-width 9.2)
    final secondIStemPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9.2
      ..strokeCap = StrokeCap.round
      ..color = gradientEnd;

    canvas.drawLine(
      const Offset(318, 40),
      const Offset(318, 68),
      secondIStemPaint,
    );

    // Second 'i' download chevron: M309.5 21.5 L318 29.5 L326.5 21.5 (stroke-width 6.8)
    final chevronPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = gradientEnd;

    final chevronPath = Path()
      ..moveTo(309.5, 21.5)
      ..lineTo(318, 29.5)
      ..lineTo(326.5, 21.5);
    canvas.drawPath(chevronPath, chevronPaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant BrandWordmarkPainter oldDelegate) {
    return oldDelegate.textColor != textColor ||
        oldDelegate.gradientStart != gradientStart ||
        oldDelegate.gradientMid != gradientMid ||
        oldDelegate.gradientEnd != gradientEnd;
  }
}
