import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/app_settings.dart';
import '../models/app_update_info.dart';
import '../services/app_update_service.dart';
import '../services/downloader_service.dart';
import '../services/storage_service.dart';
import '../widgets/app_update_sheet.dart';
import '../widgets/quick_access_permission_sheet.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.initialSettings,
    required this.storageService,
    required this.downloaderService,
    this.updateService,
    this.onSettingsChanged,
  });

  final AppSettings initialSettings;
  final StorageService storageService;
  final DownloaderClient downloaderService;
  final AppUpdateService? updateService;
  final ValueChanged<AppSettings>? onSettingsChanged;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with WidgetsBindingObserver {
  late final AppUpdateService _updateService;
  late AppSettings _settings;
  DateTime? _lastYtdlpUpdate;
  DateTime? _lastAppUpdateCheck;
  InstalledAppVersion? _installedVersion;
  TempCacheStats _cacheStats = const TempCacheStats();
  bool _isUpdatingEngine = false;
  bool _isClearingCache = false;
  bool _isCheckingAppUpdate = false;
  bool _pendingQuickAccessEnable = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _updateService =
        widget.updateService ?? AppUpdateService(storage: widget.storageService);
    _settings = widget.initialSettings;
    unawaited(_loadMaintenanceInfo());
    unawaited(_loadAppUpdateInfo());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_pendingQuickAccessEnable) {
        _pendingQuickAccessEnable = false;
        _completePendingQuickAccessEnable();
      } else {
        unawaited(_refreshSettingsFromDisk());
      }
    }
  }

  Future<void> _refreshSettingsFromDisk() async {
    final refreshed = await widget.storageService.loadSettings(reload: true);
    if (!mounted) return;
    if (refreshed.floatingBubbleEnabled != _settings.floatingBubbleEnabled) {
      setState(() {
        _settings = refreshed;
      });
      widget.onSettingsChanged?.call(refreshed);
    }
  }

  Future<void> _loadMaintenanceInfo() async {
    final lastUpdate = await widget.storageService.loadLastYtdlpUpdate();
    TempCacheStats stats = const TempCacheStats();
    try {
      stats = await widget.downloaderService.getTempCacheStats();
    } on MissingPluginException {
      // Ignora em ambientes sem canal nativo.
    } catch (_) {
      // Fallback para estatísticas zeradas.
    }

    if (!mounted) return;
    setState(() {
      _lastYtdlpUpdate = lastUpdate;
      _cacheStats = stats;
    });
  }

  Future<void> _loadAppUpdateInfo() async {
    final lastAppCheck = await _updateService.getLastUpdateCheckAt();
    final installedVersion = await _updateService.getInstalledVersion();
    if (!mounted) return;
    setState(() {
      _lastAppUpdateCheck = lastAppCheck;
      _installedVersion = installedVersion;
    });
  }

  Future<void> _saveSettings(AppSettings next) async {
    await widget.storageService.saveSettings(next);
    if (!mounted) return;
    setState(() {
      _settings = next;
    });
    widget.onSettingsChanged?.call(next);
  }

  Future<void> _toggleQuickAccess(bool enabled) async {
    try {
      if (enabled) {
        final hasPermission =
            await widget.downloaderService.hasOverlayPermission();
        if (!hasPermission) {
          if (!mounted) return;
          final approved = await showQuickAccessPermissionSheet(context);
          if (!approved || !mounted) return;
          _pendingQuickAccessEnable = true;
          await widget.downloaderService.startFloatingBubble();
          return;
        }
        final started = await widget.downloaderService.startFloatingBubble();
        if (!started) return;
      } else {
        _pendingQuickAccessEnable = false;
        await widget.downloaderService.stopFloatingBubble();
      }
    } on MissingPluginException {
      // Ignora em ambientes sem canal nativo (ex.: testes de widget).
    } on PlatformException catch (e) {
      if (mounted) {
        _showMessage(e.message ?? 'Erro ao atualizar o Acesso Rápido.');
      }
      return;
    }

    await _saveSettings(_settings.copyWith(floatingBubbleEnabled: enabled));
  }

  Future<void> _completePendingQuickAccessEnable() async {
    try {
      final hasPermission =
          await widget.downloaderService.hasOverlayPermission();
      if (!hasPermission) {
        if (mounted) {
          _showMessage('Permissão de sobreposição não concedida.');
        }
        return;
      }
      final started = await widget.downloaderService.startFloatingBubble();
      if (!started) return;

      await _saveSettings(_settings.copyWith(floatingBubbleEnabled: true));
      _showMessage('Acesso Rápido ativado.');
    } on MissingPluginException {
      // Ignora em ambientes sem canal nativo.
    } on PlatformException catch (e) {
      if (mounted) {
        _showMessage(e.message ?? 'Erro ao ativar o Acesso Rápido.');
      }
    }
  }

  Future<void> _updateYtdlpNow() async {
    if (_isUpdatingEngine) return;
    setState(() => _isUpdatingEngine = true);
    try {
      final result = await widget.downloaderService.updateYtdlp();
      final now = DateTime.now();
      await widget.storageService.saveLastYtdlpUpdate(now);
      if (!mounted) return;
      setState(() {
        _lastYtdlpUpdate = now;
      });
      if (result == 'DONE') {
        _showMessage('Motor yt-dlp atualizado com sucesso.');
      } else if (result == 'ALREADY_UP_TO_DATE') {
        _showMessage('O motor yt-dlp já está na versão mais recente.');
      } else {
        _showMessage('Status da atualização: $result');
      }
    } on MissingPluginException {
      _showMessage('Disponível apenas no dispositivo Android.');
    } on PlatformException catch (e) {
      _showMessage(e.message ?? 'Não foi possível atualizar o yt-dlp.');
    } finally {
      if (mounted) {
        setState(() => _isUpdatingEngine = false);
      }
    }
  }

  Future<void> _clearTempCacheNow() async {
    if (_isClearingCache) return;
    setState(() => _isClearingCache = true);
    try {
      final removed = await widget.downloaderService.clearTempCache();
      TempCacheStats stats = const TempCacheStats();
      try {
        stats = await widget.downloaderService.getTempCacheStats();
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _cacheStats = stats;
      });
      if (removed > 0) {
        final label = removed == 1 ? '1 arquivo temporário removido.' : '$removed arquivos temporários removidos.';
        _showMessage(label);
      } else {
        _showMessage('Cache temporário já está limpo.');
      }
    } on MissingPluginException {
      _showMessage('Cache temporário limpo.');
    } on PlatformException catch (e) {
      _showMessage(e.message ?? 'Erro ao limpar cache temporário.');
    } finally {
      if (mounted) {
        setState(() => _isClearingCache = false);
      }
    }
  }

  Future<void> _checkForAppUpdatesNow() async {
    if (_isCheckingAppUpdate) return;
    setState(() => _isCheckingAppUpdate = true);
    try {
      final updateInfo = await _updateService.checkForUpdate(force: true);
      final lastCheck = await _updateService.getLastUpdateCheckAt();
      final installed = await _updateService.getInstalledVersion();
      if (!mounted) return;
      setState(() {
        _lastAppUpdateCheck = lastCheck;
        _installedVersion = installed;
        _isCheckingAppUpdate = false;
      });

      if (updateInfo != null && updateInfo.hasUpdate) {
        await showAppUpdateSheet(
          context,
          updateInfo: updateInfo,
          updateService: _updateService,
          allowIgnore: false,
        );
      } else {
        final rawCurrent = updateInfo?.currentVersion ?? installed.versionName;
        final currentVersion = normalizeSemver(rawCurrent);
        final versionText =
            currentVersion.isEmpty ? rawCurrent.trim() : currentVersion;
        final isFallback =
            versionText.isEmpty ||
            (versionText == '0.0.0' && installed.versionCode <= 0);
        _showMessage(
          isFallback
              ? 'Você já está na versão mais recente.'
              : 'Você já está na versão mais recente (v$versionText).',
        );
      }
    } catch (_) {
      _showMessage(
        'Não foi possível verificar atualizações agora. Verifique sua conexão.',
      );
    } finally {
      if (mounted && _isCheckingAppUpdate) {
        setState(() => _isCheckingAppUpdate = false);
      }
    }
  }

  String _formatInstalledVersionLabel() {
    final version = _installedVersion;
    if (version == null) return 'BaixaAi';
    final raw = version.versionName.trim();
    if (raw.isEmpty) return 'BaixaAi';
    final normalized = normalizeSemver(raw);
    final display = normalized.isEmpty ? raw : normalized;
    if (display == '0.0.0' && version.versionCode <= 0) {
      return 'BaixaAi';
    }
    return 'BaixaAi v$display';
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String _formatDateTime(DateTime? dt) {
    if (dt == null) return 'Ainda não verificado';
    final local = dt.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final year = local.year.toString();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$day/$month/$year às $hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Configurações',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 28 + bottomInset),
        children: [
          _SectionTitle(
            icon: Icons.palette_rounded,
            title: 'Aparência',
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<AppThemeMode>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment<AppThemeMode>(
                        value: AppThemeMode.light,
                        label: Text(
                          'Claro (Padrão)',
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                      ButtonSegment<AppThemeMode>(
                        value: AppThemeMode.dark,
                        label: Text(
                          'Escuro (Midnight Purple)',
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                      ButtonSegment<AppThemeMode>(
                        value: AppThemeMode.system,
                        label: Text(
                          'Sistema',
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                    selected: {_settings.themeMode},
                    onSelectionChanged: (selection) {
                      if (selection.isEmpty) return;
                      unawaited(
                        _saveSettings(
                          _settings.copyWith(themeMode: selection.first),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Sincronizado automaticamente com os overlays nativos do Android.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          _SectionTitle(
            icon: Icons.tune_rounded,
            title: 'Downloads & Qualidade',
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Qualidade padrão de vídeo',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: VideoQuality.values.map((quality) {
                      final selected = _settings.defaultQuality == quality;
                      return ChoiceChip(
                        label: Text(quality.label),
                        selected: selected,
                        onSelected: (isSelected) {
                          if (!isSelected) return;
                          unawaited(
                            _saveSettings(
                              _settings.copyWith(defaultQuality: quality),
                            ),
                          );
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  const Divider(height: 1),
                  const SizedBox(height: 14),
                  Text(
                    'Pasta de destino',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<SaveDirectoryMode>(
                      showSelectedIcon: false,
                      segments: SaveDirectoryMode.values
                          .map(
                            (mode) => ButtonSegment<SaveDirectoryMode>(
                              value: mode,
                              label: Text(
                                mode.label,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      selected: {_settings.saveDirectoryMode},
                      onSelectionChanged: (selection) {
                        if (selection.isEmpty) return;
                        unawaited(
                          _saveSettings(
                            _settings.copyWith(
                              saveDirectoryMode: selection.first,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.send_rounded),
                  title: const Text(
                    'Só para enviar (não salvar na galeria)',
                  ),
                  subtitle: const Text(
                    'Usar modo temporário por padrão para compartilhar sem ocupar a galeria',
                  ),
                  value: _settings.defaultShareOnly,
                  onChanged: (value) {
                    unawaited(
                      _saveSettings(
                        _settings.copyWith(defaultShareOnly: value),
                      ),
                    );
                  },
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                SwitchListTile(
                  secondary: const Icon(Icons.bolt_rounded),
                  title: const Text('Acesso Rápido na tela'),
                  subtitle: const Text(
                    'Atalho flutuante opcional sobre outros apps para baixar sem sair da rede social',
                  ),
                  value: _settings.floatingBubbleEnabled,
                  onChanged: _toggleQuickAccess,
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                SwitchListTile(
                  secondary: const Icon(Icons.share_rounded),
                  title: const Text('Download automático ao compartilhar'),
                  subtitle: const Text(
                    'Inicia o download imediatamente ao compartilhar um link para o BaixaAi',
                  ),
                  value: _settings.autoDownloadOnShare,
                  onChanged: (value) {
                    unawaited(
                      _saveSettings(
                        _settings.copyWith(autoDownloadOnShare: value),
                      ),
                    );
                  },
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                SwitchListTile(
                  secondary: const Icon(Icons.content_paste_go_rounded),
                  title: const Text('Detectar link copiado ao abrir o app'),
                  subtitle: const Text(
                    'Oferece colar automaticamente links compatíveis da área de transferência',
                  ),
                  value: _settings.clipboardAutoDetect,
                  onChanged: (value) {
                    unawaited(
                      _saveSettings(
                        _settings.copyWith(clipboardAutoDetect: value),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _SectionTitle(
            icon: Icons.build_circle_rounded,
            title: 'Motor yt-dlp & Cache',
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.system_update_alt_rounded,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Motor yt-dlp local',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Última atualização: ${_formatDateTime(_lastYtdlpUpdate)}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FilledButton.tonalIcon(
                    onPressed: _isUpdatingEngine ? null : _updateYtdlpNow,
                    icon: _isUpdatingEngine
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded),
                    label: Text(
                      _isUpdatingEngine
                          ? 'Atualizando yt-dlp...'
                          : 'Atualizar yt-dlp agora',
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Divider(height: 1),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Icon(
                        Icons.cleaning_services_rounded,
                        color: colorScheme.secondary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Cache temporário ("Só para enviar")',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Espaço ocupado: ${_formatBytes(_cacheStats.totalBytes)} (${_cacheStats.fileCount} ${_cacheStats.fileCount == 1 ? 'arquivo' : 'arquivos'})',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _isClearingCache ? null : _clearTempCacheNow,
                    icon: _isClearingCache
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.delete_outline_rounded),
                    label: Text(
                      _isClearingCache
                          ? 'Limpando cache...'
                          : 'Limpar cache temporário agora',
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          _SectionTitle(
            icon: Icons.system_update_rounded,
            title: 'Atualizações do App',
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.verified_outlined,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _formatInstalledVersionLabel(),
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Última verificação: ${_formatDateTime(_lastAppUpdateCheck)}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FilledButton.tonalIcon(
                    onPressed:
                        _isCheckingAppUpdate ? null : _checkForAppUpdatesNow,
                    icon: _isCheckingAppUpdate
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.system_update_alt_rounded),
                    label: Text(
                      _isCheckingAppUpdate
                          ? 'Verificando atualizações...'
                          : 'Verificar atualizações',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({
    required this.icon,
    required this.title,
  });

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 18, color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.primary,
          ),
        ),
      ],
    );
  }
}
