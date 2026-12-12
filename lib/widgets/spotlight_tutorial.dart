import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

class SpotlightStep {
  const SpotlightStep({
    required this.targetKey,
    required this.title,
    required this.description,
    required this.icon,
    this.borderRadius = 16,
  });

  final GlobalKey targetKey;
  final String title;
  final String description;
  final IconData icon;
  final double borderRadius;
}

class SpotlightTutorialOverlay extends StatefulWidget {
  const SpotlightTutorialOverlay({
    super.key,
    required this.steps,
    required this.onFinish,
    required this.onSkip,
  });

  final List<SpotlightStep> steps;
  final VoidCallback onFinish;
  final VoidCallback onSkip;

  @override
  State<SpotlightTutorialOverlay> createState() =>
      _SpotlightTutorialOverlayState();
}

class _SpotlightTutorialOverlayState extends State<SpotlightTutorialOverlay> {
  int _currentIndex = 0;
  Rect? _targetRect;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureCurrentTarget());
  }

  void _measureCurrentTarget() {
    if (!mounted || widget.steps.isEmpty) return;
    final step = widget.steps[_currentIndex];
    final targetContext = step.targetKey.currentContext;
    if (targetContext == null) {
      setState(() => _targetRect = null);
      return;
    }

    final renderObject = targetContext.findRenderObject();
    final overlayBox = context.findRenderObject() as RenderBox?;
    if (renderObject is! RenderBox ||
        !renderObject.hasSize ||
        overlayBox == null ||
        !overlayBox.hasSize) {
      setState(() => _targetRect = null);
      return;
    }

    final topLeft = renderObject.localToGlobal(
      Offset.zero,
      ancestor: overlayBox,
    );
    final rect = (topLeft & renderObject.size).inflate(6);
    if (!mounted) return;
    setState(() {
      _targetRect = rect;
    });
  }

  void _goToStep(int nextIndex) {
    setState(() {
      _currentIndex = nextIndex;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureCurrentTarget());
  }

  void _next() {
    if (_currentIndex + 1 >= widget.steps.length) {
      widget.onFinish();
      return;
    }
    _goToStep(_currentIndex + 1);
  }

  void _previous() {
    if (_currentIndex <= 0) return;
    _goToStep(_currentIndex - 1);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.steps.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final step = widget.steps[_currentIndex];
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    final isLast = _currentIndex == widget.steps.length - 1;

    final cutoutRect = _targetRect;
    final showBelow = cutoutRect == null ||
        cutoutRect.center.dy < size.height * 0.52;

    return Positioned.fill(
      key: const Key('spotlight_tutorial_overlay'),
      child: Material(
        type: MaterialType.transparency,
        child: Stack(
          children: [
            // Full-screen touch blocker so background cannot scroll or be tapped.
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {},
                onVerticalDragStart: (_) {},
                onHorizontalDragStart: (_) {},
                child: ClipPath(
                  clipper: _SpotlightHoleClipper(
                    holeRect: cutoutRect,
                    borderRadius: step.borderRadius,
                  ),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                    child: Container(
                      color: Colors.black.withValues(alpha: 0.66),
                    ),
                  ),
                ),
              ),
            ),
            if (cutoutRect != null)
              Positioned.fromRect(
                rect: cutoutRect,
                child: IgnorePointer(
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(step.borderRadius),
                      border: Border.all(
                        color: tokens.accentSecondary,
                        width: 2,
                      ),
                    ),
                  ),
                ),
              ),
            Positioned(
              left: 16,
              right: 16,
              top: showBelow
                  ? (cutoutRect != null
                      ? (cutoutRect.bottom + 14)
                          .clamp(padding.top + 16, size.height - 230)
                      : size.height * 0.34)
                  : null,
              bottom: showBelow
                  ? null
                  : (size.height - cutoutRect.top + 14)
                      .clamp(padding.bottom + 16, size.height - 230),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: tokens.card,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: tokens.border,
                    width: AppTheme.borderWidth,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: tokens.accent.withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: tokens.accent.withValues(alpha: 0.35),
                              width: AppTheme.borderWidth,
                            ),
                          ),
                          child: Icon(
                            step.icon,
                            size: 18,
                            color: tokens.accent,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            step.title,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: tokens.textPrimary,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.elevated,
                            borderRadius:
                                BorderRadius.circular(AppTheme.pillRadius),
                            border: Border.all(
                              color: tokens.border,
                              width: AppTheme.borderWidth,
                            ),
                          ),
                          child: Text(
                            '${_currentIndex + 1} de ${widget.steps.length}',
                            style: AppTheme.tabular(
                              theme.textTheme.labelSmall?.copyWith(
                                color: tokens.textSecondary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      step.description,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: tokens.textSecondary,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        TextButton(
                          key: const Key('spotlight_skip_button'),
                          onPressed: widget.onSkip,
                          child: const Text('Pular'),
                        ),
                        const Spacer(),
                        if (_currentIndex > 0) ...[
                          OutlinedButton(
                            onPressed: _previous,
                            child: const Text('Voltar'),
                          ),
                          const SizedBox(width: 8),
                        ],
                        FilledButton(
                          key: const Key('spotlight_next_button'),
                          onPressed: _next,
                          child: Text(isLast ? 'Concluir' : 'Próximo'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SpotlightHoleClipper extends CustomClipper<Path> {
  const _SpotlightHoleClipper({
    required this.holeRect,
    required this.borderRadius,
  });

  final Rect? holeRect;
  final double borderRadius;

  @override
  Path getClip(Size size) {
    final full = Path()..addRect(Offset.zero & size);
    final hole = holeRect;
    if (hole == null) return full;

    final cutout = Path()
      ..addRRect(
        RRect.fromRectAndRadius(hole, Radius.circular(borderRadius)),
      );
    return Path.combine(PathOperation.difference, full, cutout);
  }

  @override
  bool shouldReclip(covariant _SpotlightHoleClipper oldClipper) {
    return oldClipper.holeRect != holeRect ||
        oldClipper.borderRadius != borderRadius;
  }
}
