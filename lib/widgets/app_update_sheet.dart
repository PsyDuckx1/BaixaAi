import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/app_update_info.dart';
import '../services/app_update_service.dart';
import '../theme/app_theme.dart';

/// Exibe o BottomSheet Material 3 para atualização do app.
Future<void> showAppUpdateSheet(
  BuildContext context, {
  required AppUpdateInfo updateInfo,
  required AppUpdateService updateService,
  bool allowIgnore = false,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => AppUpdateSheet(
      updateInfo: updateInfo,
      updateService: updateService,
      allowIgnore: allowIgnore,
    ),
  );
}

enum _AppUpdateSheetStage {
  initial,
  downloading,
  permissionRequired,
  readyToInstall,
  error,
}

class AppUpdateSheet extends StatefulWidget {
  const AppUpdateSheet({
    super.key,
    required this.updateInfo,
    required this.updateService,
    this.allowIgnore = false,
  });

  final AppUpdateInfo updateInfo;
  final AppUpdateService updateService;
  final bool allowIgnore;

  @override
  State<AppUpdateSheet> createState() => _AppUpdateSheetState();
}

class _AppUpdateSheetState extends State<AppUpdateSheet>
    with WidgetsBindingObserver {
  static const String _defaultReleaseNotes =
      'Melhorias gerais e correções de estabilidade.';

  _AppUpdateSheetStage _stage = _AppUpdateSheetStage.initial;
  StreamSubscription<UpdateDownloadProgress>? _progressSub;
  double _progress = 0.0;
  int _downloadedBytes = 0;
  int _totalBytes = -1;
  String? _downloadedFilePath;
  String? _errorMessage;
  bool _isCheckingPermissionOnResume = false;

  bool get _isDownloading => _stage == _AppUpdateSheetStage.downloading;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _totalBytes = widget.updateInfo.apkSizeBytes ?? -1;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _progressSub?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _stage == _AppUpdateSheetStage.permissionRequired &&
        !_isCheckingPermissionOnResume) {
      unawaited(_checkPermissionAndInstallAfterResume());
    }
  }

  Future<void> _checkPermissionAndInstallAfterResume() async {
    _isCheckingPermissionOnResume = true;
    try {
      final canInstall = await widget.updateService.canInstallPackages();
      if (!mounted || _stage != _AppUpdateSheetStage.permissionRequired) return;
      if (canInstall) {
        final filePath = _downloadedFilePath;
        if (filePath != null && filePath.isNotEmpty) {
          await _launchInstaller(filePath);
        }
      }
    } finally {
      _isCheckingPermissionOnResume = false;
    }
  }

  void _ensureProgressSubscription() {
    _progressSub ??= widget.updateService.progressStream.listen(
      _onDownloadProgress,
      onError: (_) {
        if (!mounted) return;
        setState(() {
          _stage = _AppUpdateSheetStage.error;
          _errorMessage = 'Erro ao acompanhar o download da atualização.';
        });
      },
    );
  }

  Future<void> _startDownload() async {
    _ensureProgressSubscription();
    setState(() {
      _stage = _AppUpdateSheetStage.downloading;
      _progress = 0.0;
      _downloadedBytes = 0;
      _totalBytes = widget.updateInfo.apkSizeBytes ?? -1;
      _errorMessage = null;
    });

    final started =
        await widget.updateService.startDownload(widget.updateInfo.downloadUrl);
    if (!mounted) return;
    if (!started && _stage == _AppUpdateSheetStage.downloading) {
      setState(() {
        _stage = _AppUpdateSheetStage.error;
        _errorMessage =
            'Não foi possível iniciar o download da atualização. Tente novamente.';
      });
    }
  }

  void _onDownloadProgress(UpdateDownloadProgress event) {
    if (!mounted) return;
    switch (event.status) {
      case UpdateDownloadStatus.downloading:
        setState(() {
          _stage = _AppUpdateSheetStage.downloading;
          _progress = event.progress;
          _downloadedBytes = event.downloadedBytes;
          _totalBytes = event.totalBytes > 0
              ? event.totalBytes
              : (widget.updateInfo.apkSizeBytes ?? -1);
          _errorMessage = null;
        });
      case UpdateDownloadStatus.completed:
        final filePath = event.filePath;
        if (filePath == null || filePath.isEmpty) {
          setState(() {
            _stage = _AppUpdateSheetStage.error;
            _errorMessage =
                'Arquivo da atualização não encontrado após o download.';
          });
          return;
        }
        _downloadedFilePath = filePath;
        unawaited(_proceedToInstall(filePath));
      case UpdateDownloadStatus.failed:
        setState(() {
          _stage = _AppUpdateSheetStage.error;
          _errorMessage = event.error ??
              'Não foi possível baixar a atualização. Verifique sua conexão e tente novamente.';
        });
      case UpdateDownloadStatus.cancelled:
        setState(() {
          _stage = _AppUpdateSheetStage.initial;
          _progress = 0.0;
          _downloadedBytes = 0;
        });
      case UpdateDownloadStatus.idle:
        break;
    }
  }

  Future<void> _proceedToInstall(String filePath) async {
    final canInstall = await widget.updateService.canInstallPackages();
    if (!mounted) return;
    if (!canInstall) {
      setState(() {
        _stage = _AppUpdateSheetStage.permissionRequired;
      });
      return;
    }
    await _launchInstaller(filePath);
  }

  Future<void> _launchInstaller(String filePath) async {
    setState(() {
      _stage = _AppUpdateSheetStage.readyToInstall;
      _errorMessage = null;
    });
    final launched = await widget.updateService.installApk(filePath);
    if (!mounted) return;
    if (!launched) {
      setState(() {
        _stage = _AppUpdateSheetStage.error;
        _errorMessage =
            'Não foi possível abrir o instalador do Android. Tente novamente.';
      });
    }
  }

  Future<void> _cancelDownload() async {
    await widget.updateService.cancelDownload();
    if (!mounted) return;
    setState(() {
      _stage = _AppUpdateSheetStage.initial;
      _progress = 0.0;
      _downloadedBytes = 0;
    });
  }

  Future<void> _ignoreVersion() async {
    await widget.updateService.ignoreVersion(widget.updateInfo.latestVersion);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  Future<void> _openInstallPermissionSettings() async {
    await widget.updateService.openInstallPermissionSettings();
  }

  Future<void> _installNow() async {
    final filePath = _downloadedFilePath;
    if (filePath == null || filePath.isEmpty) {
      await _startDownload();
      return;
    }
    await _proceedToInstall(filePath);
  }

  String _formatVersion(String raw) {
    final normalized = normalizeSemver(raw);
    return 'v${normalized.isEmpty ? raw.trim() : normalized}';
  }

  String _formatApproxApkSize(int bytes) {
    if (bytes < 1024 * 1024) {
      final kb = (bytes / 1024).round();
      return '~$kb KB';
    }
    final mb = bytes / (1024 * 1024);
    if (mb >= 10) {
      return '~${mb.round()} MB';
    }
    return '~${mb.toStringAsFixed(1)} MB';
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final textTheme = Theme.of(context).textTheme;
    final releaseNotes = widget.updateInfo.releaseNotes.trim().isNotEmpty
        ? widget.updateInfo.releaseNotes.trim()
        : _defaultReleaseNotes;
    final apkSizeBytes = widget.updateInfo.apkSizeBytes;

    return PopScope(
      canPop: !_isDownloading,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Container(
            decoration: BoxDecoration(
              color: tokens.card,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: tokens.border),
            ),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: tokens.border,
                      borderRadius: BorderRadius.circular(AppTheme.pillRadius),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: tokens.elevated,
                        shape: BoxShape.circle,
                        border: Border.all(color: tokens.border),
                      ),
                      child: Icon(
                        Icons.system_update_rounded,
                        color: tokens.accent,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Nova versão disponível',
                            style: textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: tokens.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: tokens.elevated,
                                  borderRadius: BorderRadius.circular(
                                    AppTheme.pillRadius,
                                  ),
                                  border: Border.all(color: tokens.border),
                                ),
                                child: Text(
                                  '${_formatVersion(widget.updateInfo.currentVersion)} → ${_formatVersion(widget.updateInfo.latestVersion)}',
                                  style: AppTheme.tabular(
                                    textTheme.labelMedium?.copyWith(
                                      color: tokens.accent,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                              if (apkSizeBytes != null && apkSizeBytes > 0)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: tokens.background,
                                    borderRadius: BorderRadius.circular(
                                      AppTheme.pillRadius,
                                    ),
                                    border: Border.all(color: tokens.border),
                                  ),
                                  child: Text(
                                    _formatApproxApkSize(apkSizeBytes),
                                    style: AppTheme.tabular(
                                      textTheme.labelMedium?.copyWith(
                                        color: tokens.textSecondary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  constraints: const BoxConstraints(maxHeight: 160),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: tokens.background,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: tokens.border),
                  ),
                  child: SingleChildScrollView(
                    child: Text(
                      releaseNotes,
                      style: textTheme.bodySmall?.copyWith(
                        color: tokens.textPrimary,
                        height: 1.45,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                _buildStageContent(context, tokens, textTheme),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStageContent(
    BuildContext context,
    AppThemeTokens tokens,
    TextTheme textTheme,
  ) {
    switch (_stage) {
      case _AppUpdateSheetStage.initial:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Depois'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: _startDownload,
                    child: const Text('Atualizar agora'),
                  ),
                ),
              ],
            ),
            if (widget.allowIgnore) ...[
              const SizedBox(height: 6),
              Center(
                child: TextButton(
                  onPressed: _ignoreVersion,
                  child: Text(
                    'Ignorar esta versão',
                    style: textTheme.labelMedium?.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ],
        );

      case _AppUpdateSheetStage.downloading:
        final isIndeterminate = _progress < 0;
        final clampedProgress =
            isIndeterminate ? null : _progress.clamp(0.0, 1.0);
        final percentLabel =
            isIndeterminate ? 'Baixando...' : '${(_progress.clamp(0.0, 1.0) * 100).round()}%';
        final bytesLabel = _totalBytes > 0
            ? '${_formatBytes(_downloadedBytes)} / ${_formatBytes(_totalBytes)}'
            : (_downloadedBytes > 0
                ? _formatBytes(_downloadedBytes)
                : 'Preparando download...');

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  percentLabel,
                  style: AppTheme.tabular(
                    textTheme.labelLarge?.copyWith(
                      color: tokens.accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  bytesLabel,
                  style: AppTheme.tabular(
                    textTheme.bodySmall?.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppTheme.pillRadius),
              child: LinearProgressIndicator(
                value: clampedProgress,
                minHeight: 8,
                backgroundColor: tokens.elevated,
                valueColor: AlwaysStoppedAnimation<Color>(tokens.accent),
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: _cancelDownload,
              child: const Text('Cancelar'),
            ),
          ],
        );

      case _AppUpdateSheetStage.permissionRequired:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: tokens.elevated,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: tokens.border),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.security_rounded,
                    size: 18,
                    color: tokens.accent,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Permita que o BaixaAí instale atualizações nas configurações do Android.',
                      style: textTheme.bodySmall?.copyWith(
                        color: tokens.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Depois'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: _openInstallPermissionSettings,
                    child: const Text('Autorizar instalação'),
                  ),
                ),
              ],
            ),
          ],
        );

      case _AppUpdateSheetStage.readyToInstall:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: tokens.elevated,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: tokens.border),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.check_circle_outline_rounded,
                    size: 18,
                    color: tokens.accentSecondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Atualização baixada e pronta para instalar.',
                      style: textTheme.bodySmall?.copyWith(
                        color: tokens.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Depois'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: _installNow,
                    child: const Text('Instalar agora'),
                  ),
                ),
              ],
            ),
          ],
        );

      case _AppUpdateSheetStage.error:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: tokens.danger.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: tokens.danger.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    size: 18,
                    color: tokens.danger,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _errorMessage ??
                          'Não foi possível concluir a atualização. Tente novamente.',
                      style: textTheme.bodySmall?.copyWith(
                        color: tokens.danger,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Depois'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: _startDownload,
                    child: const Text('Tentar novamente'),
                  ),
                ),
              ],
            ),
          ],
        );
    }
  }
}
