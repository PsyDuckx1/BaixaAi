import 'package:material_ui/material_ui.dart';

import '../models/download_item.dart';
import '../services/download_error_advisor.dart';
import '../theme/app_theme.dart';

class DownloadItemCard extends StatelessWidget {
  const DownloadItemCard({
    super.key,
    required this.item,
    required this.onOpen,
    required this.onShare,
    required this.onDelete,
    this.onRetry,
    this.onCancel,
    this.onSaveToGallery,
    this.onUpdateEngine,
    this.isUpdatingEngine = false,
  });

  final DownloadItem item;
  final VoidCallback onOpen;
  final VoidCallback onShare;
  final VoidCallback onDelete;
  final VoidCallback? onRetry;
  final VoidCallback? onCancel;
  final VoidCallback? onSaveToGallery;
  final VoidCallback? onUpdateEngine;
  final bool isUpdatingEngine;

  String? _formatDuration(int? seconds) {
    if (seconds == null || seconds <= 0) return null;
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final secs = seconds % 60;
    final mm = minutes.toString().padLeft(hours > 0 ? 2 : 1, '0');
    final ss = secs.toString().padLeft(2, '0');
    if (hours > 0) {
      return '$hours:$mm:$ss';
    }
    return '$mm:$ss';
  }

  int _remainingMinutes() {
    final expiresAt = item.expiresAt;
    if (expiresAt == null) return 60;
    final diff = expiresAt.difference(DateTime.now());
    if (diff.inSeconds <= 0) return 0;
    return diff.inMinutes.clamp(1, 60);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final tokens = AppTheme.tokensOf(context);
    final formattedDuration = _formatDuration(item.durationSeconds);
    final hasThumbnail =
        item.thumbnailUrl != null && item.thumbnailUrl!.trim().isNotEmpty;
    final isInProgress = item.status == DownloadStatus.downloading ||
        item.status == DownloadStatus.queued;
    final isTempValid = item.status == DownloadStatus.completed &&
        item.shareOnly &&
        !item.isExpired();
    final isTempExpired = item.status == DownloadStatus.completed &&
        item.shareOnly &&
        item.isExpired();

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _PlatformBadge(platform: item.platform),
                const SizedBox(width: 6),
                _MetaPill(
                  label: item.format == MediaFormat.mp4 ? 'MP4' : 'Áudio',
                ),
                if (item.qualityLabel != null &&
                    item.qualityLabel!.trim().isNotEmpty) ...[
                  const SizedBox(width: 6),
                  _MetaPill(
                    label: item.qualityLabel!.trim(),
                    tabular: true,
                  ),
                ],
                if (!hasThumbnail && formattedDuration != null) ...[
                  const SizedBox(width: 6),
                  _MetaPill(
                    label: formattedDuration,
                    tabular: true,
                  ),
                ],
                const Spacer(),
                _StatusBadge(status: item.status),
                IconButton(
                  tooltip: 'Remover do histórico',
                  visualDensity: VisualDensity.compact,
                  onPressed: onDelete,
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (hasThumbnail) ...[
                  _CardThumbnail(
                    thumbnailUrl: item.thumbnailUrl!,
                    duration: formattedDuration,
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title.isNotEmpty ? item.title : item.url,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (item.title.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          item.url,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (isTempValid) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: tokens.accentSecondary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppTheme.pillRadius),
                  border: Border.all(
                    color: tokens.accentSecondary.withValues(alpha: 0.45),
                    width: AppTheme.borderWidth,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.schedule_rounded,
                      size: 14,
                      color: tokens.accentSecondary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Temporário • expira em ${_remainingMinutes()} min',
                      style: AppTheme.tabular(
                        theme.textTheme.labelSmall?.copyWith(
                          color: tokens.accentSecondary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (isInProgress) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(AppTheme.pillRadius),
                child: LinearProgressIndicator(
                  minHeight: 6,
                  value: item.status == DownloadStatus.queued
                      ? null
                      : item.progress,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(
                    item.status == DownloadStatus.queued
                        ? 'Na fila...'
                        : '${(item.progress * 100).toStringAsFixed(0)}%',
                    style: AppTheme.tabular(
                      theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (onCancel != null)
                    OutlinedButton.icon(
                      key: Key('cancel_download_${item.id}'),
                      onPressed: onCancel,
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        foregroundColor: colorScheme.error,
                        side: BorderSide(
                          color: colorScheme.error.withValues(alpha: 0.45),
                          width: AppTheme.borderWidth,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                      ),
                      icon: const Icon(Icons.close_rounded, size: 16),
                      label: const Text('Cancelar'),
                    ),
                ],
              ),
            ],
            if (item.status == DownloadStatus.failed &&
                item.errorMessage != null) ...[
              const SizedBox(height: 8),
              _buildFailedSection(context, theme, colorScheme, tokens),
            ],
            if (isTempExpired) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.history_toggle_off_rounded,
                    size: 16,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Arquivo temporário expirado (1h).',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ] else if (item.status == DownloadStatus.completed &&
                item.filePath != null &&
                item.filePath!.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (item.shareOnly && onSaveToGallery != null)
                    OutlinedButton.icon(
                      onPressed: onSaveToGallery,
                      icon: const Icon(Icons.save_alt_rounded, size: 18),
                      label: const Text('Salvar na Galeria'),
                    )
                  else
                    OutlinedButton.icon(
                      onPressed: onOpen,
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: const Text('Abrir'),
                    ),
                  FilledButton.tonalIcon(
                    onPressed: onShare,
                    icon: const Icon(Icons.share_rounded, size: 18),
                    label: Text(
                      item.shareOnly ? 'Compartilhar' : 'Recompartilhar',
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFailedSection(
    BuildContext context,
    ThemeData theme,
    ColorScheme colorScheme,
    AppThemeTokens tokens,
  ) {
    final rawError = item.errorMessage!;
    final advice = DownloadErrorAdvisor.analyze(
      rawError,
      platform: item.platform,
      url: item.url,
    );

    if (advice == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            rawError,
            maxLines: 5,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.error,
            ),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Tentar novamente'),
              ),
            ),
          ],
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          key: Key('error_advice_${item.id}'),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: tokens.elevated,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: colorScheme.error.withValues(alpha: 0.28),
              width: AppTheme.borderWidth,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.tips_and_updates_rounded,
                    size: 16,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      advice.title,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colorScheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                advice.suggestion,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurface,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                rawError,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colorScheme.error.withValues(alpha: 0.9),
                ),
              ),
            ],
          ),
        ),
        if ((advice.suggestEngineUpdate && onUpdateEngine != null) ||
            onRetry != null) ...[
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: [
              if (advice.suggestEngineUpdate && onUpdateEngine != null)
                FilledButton.tonalIcon(
                  key: Key('update_engine_btn_${item.id}'),
                  onPressed: isUpdatingEngine ? null : onUpdateEngine,
                  icon: isUpdatingEngine
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.system_update_alt_rounded, size: 18),
                  label: Text(
                    isUpdatingEngine
                        ? 'Atualizando yt-dlp...'
                        : 'Atualizar yt-dlp',
                  ),
                ),
              if (onRetry != null)
                OutlinedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Tentar novamente'),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _CardThumbnail extends StatelessWidget {
  const _CardThumbnail({
    required this.thumbnailUrl,
    this.duration,
  });

  final String thumbnailUrl;
  final String? duration;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    return SizedBox(
      width: 78,
      height: 52,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Container(
              decoration: BoxDecoration(
                color: tokens.elevated,
                border: Border.all(
                  color: tokens.border,
                  width: AppTheme.borderWidth,
                ),
              ),
              child: Image.network(
                thumbnailUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Icon(
                  Icons.movie_rounded,
                  size: 20,
                  color: tokens.textSecondary,
                ),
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
                  borderRadius: BorderRadius.circular(6),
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

class _MetaPill extends StatelessWidget {
  const _MetaPill({
    required this.label,
    this.tabular = false,
  });

  final String label;
  final bool tabular;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final baseStyle = theme.textTheme.labelSmall?.copyWith(
      color: tokens.textSecondary,
      fontWeight: FontWeight.w600,
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: tokens.elevated,
        borderRadius: BorderRadius.circular(AppTheme.pillRadius),
        border: Border.all(
          color: tokens.border,
          width: AppTheme.borderWidth,
        ),
      ),
      child: Text(
        label,
        maxLines: 1,
        softWrap: false,
        style: tabular ? AppTheme.tabular(baseStyle) : baseStyle,
      ),
    );
  }
}

class _PlatformBadge extends StatelessWidget {
  const _PlatformBadge({required this.platform});

  final String platform;

  @override
  Widget build(BuildContext context) {
    final color = switch (platform) {
      'X/Twitter' => const Color(0xFF1DA1F2),
      'Instagram' => const Color(0xFFE1306C),
      'TikTok' => const Color(0xFF0D9488),
      'Reddit' => const Color(0xFFFF4500),
      'YouTube' => const Color(0xFFE53935),
      _ => Theme.of(context).colorScheme.primary,
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppTheme.pillRadius),
        border: Border.all(
          color: color.withValues(alpha: 0.42),
          width: AppTheme.borderWidth,
        ),
      ),
      child: Text(
        platform,
        maxLines: 1,
        softWrap: false,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final DownloadStatus status;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final tokens = AppTheme.tokensOf(context);
    final (label, color) = switch (status) {
      DownloadStatus.queued => ('Na fila', colorScheme.onSurfaceVariant),
      DownloadStatus.downloading => ('Baixando', colorScheme.primary),
      DownloadStatus.completed => ('Concluído', tokens.accentSecondary),
      DownloadStatus.failed => ('Falhou', colorScheme.error),
    };

    return Text(
      label,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
          ),
    );
  }
}
