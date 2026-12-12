import 'package:material_ui/material_ui.dart';

import '../models/app_settings.dart';
import '../services/downloader_service.dart';
import '../theme/app_theme.dart';

class VideoPreviewCard extends StatelessWidget {
  const VideoPreviewCard({
    super.key,
    required this.preview,
    required this.platform,
  });

  final VideoInfoPreview preview;
  final String platform;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final best = preview.bestResolution;
    final duration = preview.formattedDuration;

    return Container(
      key: const Key('video_preview_card'),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Row(
        children: [
          _PreviewThumbnail(
            thumbnailUrl: preview.thumbnailUrl,
            duration: duration,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  preview.title.isNotEmpty ? preview.title : platform,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    platform,
                    if (best != null) 'até ${best.label}',
                    if (best?.formattedSize != null) best!.formattedSize!,
                  ].join(' • '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PreviewThumbnail extends StatelessWidget {
  const _PreviewThumbnail({
    required this.thumbnailUrl,
    required this.duration,
  });

  final String? thumbnailUrl;
  final String? duration;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final hasUrl = thumbnailUrl != null && thumbnailUrl!.isNotEmpty;

    return SizedBox(
      width: 84,
      height: 54,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Container(
              color: colorScheme.surfaceContainerHigh,
              child: hasUrl
                  ? Image.network(
                      thumbnailUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Icon(
                        Icons.play_circle_outline_rounded,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    )
                  : Icon(
                      Icons.play_circle_outline_rounded,
                      color: colorScheme.onSurfaceVariant,
                    ),
            ),
          ),
          if (duration != null)
            Positioned(
              right: 4,
              bottom: 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.78),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  duration!,
                  style: AppTheme.tabular(
                    const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class QualityPillSelector extends StatelessWidget {
  const QualityPillSelector({
    super.key,
    required this.selectedMaxHeight,
    required this.onChanged,
    this.preview,
    this.isLoadingPreview = false,
  });

  static const int _bestSentinel = -1;

  final int? selectedMaxHeight;
  final ValueChanged<int?> onChanged;
  final VideoInfoPreview? preview;
  final bool isLoadingPreview;

  String _currentLabel() {
    final resolutions = preview?.resolutions ?? const <VideoResolutionOption>[];
    if (resolutions.isNotEmpty) {
      final best = resolutions.first;
      if (selectedMaxHeight == null || selectedMaxHeight == best.height) {
        return 'Melhor (${best.label})';
      }
      final match = resolutions.where((r) => r.height == selectedMaxHeight);
      if (match.isNotEmpty) {
        return match.first.label;
      }
      return 'Melhor (${best.label})';
    }

    if (selectedMaxHeight == null) {
      return 'Melhor';
    }
    return 'Até ${selectedMaxHeight}p';
  }

  List<PopupMenuEntry<int>> _buildMenuItems() {
    final resolutions = preview?.resolutions ?? const <VideoResolutionOption>[];
    if (resolutions.isNotEmpty) {
      final best = resolutions.first;
      final bestSize = best.formattedSize;
      final bestText = bestSize != null
          ? 'Melhor (${best.label}) • $bestSize'
          : 'Melhor (${best.label})';

      return <PopupMenuEntry<int>>[
        PopupMenuItem<int>(
          value: _bestSentinel,
          child: Text(bestText),
        ),
        for (final option in resolutions.skip(1))
          PopupMenuItem<int>(
            value: option.height,
            child: Text(
              option.formattedSize != null
                  ? '${option.label} • ${option.formattedSize}'
                  : option.label,
            ),
          ),
      ];
    }

    return VideoQuality.values.map((quality) {
      return PopupMenuItem<int>(
        value: quality.maxHeight ?? _bestSentinel,
        child: Text(quality.label),
      );
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return PopupMenuButton<int>(
      key: const Key('quality_pill_selector'),
      tooltip: 'Qualidade do vídeo',
      onSelected: (value) {
        onChanged(value == _bestSentinel ? null : value);
      },
      itemBuilder: (_) => _buildMenuItems(),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: colorScheme.secondaryContainer.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(AppTheme.pillRadius),
          border: Border.all(
            color: colorScheme.outlineVariant,
            width: AppTheme.borderWidth,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isLoadingPreview)
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: colorScheme.onSecondaryContainer,
                ),
              )
            else
              Icon(
                Icons.hd_rounded,
                size: 16,
                color: colorScheme.onSecondaryContainer,
              ),
            const SizedBox(width: 6),
            Text(
              _currentLabel(),
              maxLines: 1,
              softWrap: false,
              style: AppTheme.tabular(
                theme.textTheme.labelLarge?.copyWith(
                  color: colorScheme.onSecondaryContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              Icons.arrow_drop_down_rounded,
              size: 18,
              color: colorScheme.onSecondaryContainer,
            ),
          ],
        ),
      ),
    );
  }
}
