import 'package:material_ui/material_ui.dart';

import '../models/media_format.dart';
import '../theme/app_theme.dart';

class FormatSelector extends StatelessWidget {
  const FormatSelector({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final MediaFormat selected;
  final ValueChanged<MediaFormat> onChanged;

  String _compactLabel(MediaFormat format) => switch (format) {
        MediaFormat.mp4 => 'Vídeo',
        MediaFormat.audio => 'Áudio',
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < MediaFormat.values.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          _FormatPill(
            format: MediaFormat.values[i],
            label: _compactLabel(MediaFormat.values[i]),
            selected: MediaFormat.values[i] == selected,
            tokens: tokens,
            theme: theme,
            onTap: () => onChanged(MediaFormat.values[i]),
          ),
        ],
      ],
    );
  }
}

class _FormatPill extends StatelessWidget {
  const _FormatPill({
    required this.format,
    required this.label,
    required this.selected,
    required this.tokens,
    required this.theme,
    required this.onTap,
  });

  final MediaFormat format;
  final String label;
  final bool selected;
  final AppThemeTokens tokens;
  final ThemeData theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final icon = format == MediaFormat.mp4
        ? Icons.videocam_rounded
        : Icons.audiotrack_rounded;

    return Material(
      color: selected ? tokens.accent.withValues(alpha: 0.15) : tokens.card,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected ? tokens.accent : tokens.border,
          width: AppTheme.borderWidth,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? tokens.accent : tokens.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: selected ? tokens.accent : tokens.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
