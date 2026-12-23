import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../widgets/brand_logo.dart';
import '../widgets/brand_wordmark.dart';

/// Splash screen animada exibida na abertura do app antes da [HomeScreen].
///
/// Respeita imediatamente o tema ativo (`#F6F6FA` no Modo Claro ou `#0D0A14`
/// no Midnight Purple) e anima a logo oficial **B Traço Único** com scale + fade.
class SplashScreen extends StatefulWidget {
  const SplashScreen({
    super.key,
    required this.onFinished,
    this.duration = const Duration(milliseconds: 750),
  });

  final VoidCallback onFinished;
  final Duration duration;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;
  late final Animation<double> _fadeAnimation;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );

    _scaleAnimation = Tween<double>(begin: 0.84, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeOutCubic,
      ),
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.72, curve: Curves.easeOut),
      ),
    );

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && !_completed && mounted) {
        _completed = true;
        widget.onFinished();
      }
    });

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ColoredBox(
      key: const Key('splash_screen_root'),
      color: tokens.background,
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  return CustomPaint(
                    painter: _SnowPainter(
                      progress: _controller.value,
                      color: isDark
                          ? const Color(0x55FFFFFF)
                          : const Color(0x557C5CFF),
                    ),
                  );
                },
              ),
            ),
          ),
          Center(
            child: FadeTransition(
              opacity: _fadeAnimation,
              child: ScaleTransition(
                scale: _scaleAnimation,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const BrandLogo(
                      key: Key('splash_brand_logo'),
                      size: 88,
                    ),
                    const SizedBox(height: 12),
                    const BrandWordmark(
                      key: Key('splash_brand_wordmark'),
                      width: 136,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Boas festas',
                      style: TextStyle(
                        fontSize: 12,
                        letterSpacing: 0.4,
                        color: tokens.textSecondary.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SnowFlake {
  const _SnowFlake(this.x, this.startY, this.radius, this.speed, this.drift);

  final double x;
  final double startY;
  final double radius;
  final double speed;
  final double drift;
}

class _SnowPainter extends CustomPainter {
  const _SnowPainter({
    required this.progress,
    required this.color,
  });

  final double progress;
  final Color color;

  static const List<_SnowFlake> _flakes = [
    _SnowFlake(0.08, 0.05, 2.2, 0.28, 0.015),
    _SnowFlake(0.18, 0.22, 1.6, 0.22, -0.012),
    _SnowFlake(0.27, 0.62, 2.6, 0.32, 0.018),
    _SnowFlake(0.35, 0.14, 1.8, 0.24, -0.014),
    _SnowFlake(0.46, 0.78, 2.0, 0.26, 0.012),
    _SnowFlake(0.55, 0.08, 2.5, 0.30, -0.016),
    _SnowFlake(0.64, 0.42, 1.7, 0.21, 0.014),
    _SnowFlake(0.73, 0.18, 2.8, 0.34, -0.020),
    _SnowFlake(0.82, 0.56, 1.9, 0.25, 0.013),
    _SnowFlake(0.91, 0.30, 2.3, 0.29, -0.015),
    _SnowFlake(0.14, 0.85, 1.8, 0.23, 0.010),
    _SnowFlake(0.69, 0.88, 2.2, 0.27, -0.012),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    for (final flake in _flakes) {
      final y = ((flake.startY + (progress * flake.speed)) % 1.0) * size.height;
      final x = (flake.x + (progress * flake.drift)) * size.width;
      canvas.drawCircle(Offset(x, y), flake.radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SnowPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.color != color;
  }
}
