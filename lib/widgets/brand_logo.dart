import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Vector brand mark "B Traço Único" in Light and Midnight Purple variants.
class BrandLogo extends StatelessWidget {
  const BrandLogo({
    super.key,
    this.size = 32,
  });

  final double size;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final radius = size * 0.28;

    return Semantics(
      label: 'Logo BaixaAi',
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: tokens.logoBackground,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: tokens.border,
            width: AppTheme.borderWidth,
          ),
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

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final strokeWidth = (size.shortestSide * 0.115).clamp(2.2, 10.0);

    final rect = Offset.zero & size;
    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [startColor, midColor, endColor],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(rect);

    // Continuous single-stroke "B" curving into a subtle download-arrow tip.
    final path = Path()
      ..moveTo(w * 0.30, h * 0.78)
      ..lineTo(w * 0.30, h * 0.22)
      ..lineTo(w * 0.53, h * 0.22)
      ..cubicTo(
        w * 0.70,
        h * 0.22,
        w * 0.70,
        h * 0.48,
        w * 0.52,
        h * 0.49,
      )
      ..lineTo(w * 0.39, h * 0.49)
      ..lineTo(w * 0.56, h * 0.49)
      ..cubicTo(
        w * 0.75,
        h * 0.49,
        w * 0.75,
        h * 0.78,
        w * 0.54,
        h * 0.78,
      )
      ..lineTo(w * 0.46, h * 0.78);

    canvas.drawPath(path, strokePaint);

    // Accent tip dot / arrow end in endColor.
    final tipPaint = Paint()
      ..style = PaintingStyle.fill
      ..color = endColor;
    canvas.drawCircle(
      Offset(w * 0.44, h * 0.78),
      strokeWidth * 0.52,
      tipPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _SingleStrokeBPainter oldDelegate) {
    return oldDelegate.startColor != startColor ||
        oldDelegate.midColor != midColor ||
        oldDelegate.endColor != endColor;
  }
}
