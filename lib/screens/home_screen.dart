import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';

import '../models/app_settings.dart';
import '../models/download_item.dart';
import '../services/downloader_service.dart';
import '../services/storage_service.dart';
import '../services/url_sanitizer.dart';
import '../widgets/download_item_card.dart';
import '../widgets/format_selector.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.storageService,
    this.downloaderService,
  });

  final StorageService? storageService;
  final DownloaderClient? downloaderService;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  late final StorageService _storage;
  late final DownloaderClient _downloader;
  final TextEditingController _urlController = TextEditingController();
  StreamSubscription<DownloadProgressEvent>? _progressSub;

  AppSettings _settings = const AppSettings();
  MediaFormat _selectedFormat = MediaFormat.mp4;
  List<DownloadItem> _downloads = [];
  SanitizedUrlResult? _detectedUrl;
  bool _isLoading = true;
  bool _pendingBubbleEnable = false;
  bool _isUpdatingEngine = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _storage = widget.storageService ?? StorageService();
    _downloader = widget.downloaderService ?? DownloaderService();
    _urlController.addListener(_onUrlChanged);
    _progressSub = _downloader.progressStream.listen(_onDownloadProgress);
    _loadInitialData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _progressSub?.cancel();
    _urlController.removeListener(_onUrlChanged);
    _urlController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshDownloads();
      if (_pendingBubbleEnable) {
        _pendingBubbleEnable = false;
        _completePendingBubbleEnable();
      }
    }
  }

  Future<void> _refreshDownloads() async {
    final downloads = await _storage.loadDownloads(reload: true);
    if (!mounted) return;
    setState(() {
      _downloads = downloads;
    });
  }

  Future<void> _loadInitialData() async {
    final settings = await _storage.loadSettings();
    final downloads = await _storage.loadDownloads();
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _selectedFormat = settings.defaultFormat;
      _downloads = downloads;
      _isLoading = false;
    });
    unawaited(_silentlyEnsureYtdlpUpdated());
  }

  Future<void> _silentlyEnsureYtdlpUpdated() async {
    try {
      await _downloader.ensureYtdlpUpdated();
    } on MissingPluginException {
      // Ignora em ambientes sem canal nativo (ex.: testes de widget).
    } catch (_) {
      // Falha silenciosa em background se estiver offline.
    }
  }

  Future<void> _manualUpdateYtdlp() async {
    if (_isUpdatingEngine) return;
    setState(() {
      _isUpdatingEngine = true;
    });
    try {
      final status = await _downloader.updateYtdlp();
      if (!mounted) return;
      final message = switch (status) {
        'DONE' => 'Motor yt-dlp atualizado com sucesso!',
        'ALREADY_UP_TO_DATE' => 'Motor yt-dlp já está na versão mais recente.',
        _ => 'Status da atualização do motor: $status',
      };
      _showMessage(message);
    } on MissingPluginException {
      // Ignora em ambientes sem canal nativo.
    } on PlatformException catch (e) {
      _showMessage(e.message ?? 'Erro ao atualizar o motor yt-dlp.');
    } catch (e) {
      _showMessage('Erro ao atualizar o motor yt-dlp: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isUpdatingEngine = false;
        });
      }
    }
  }

  void _onUrlChanged() {
    final parsed = UrlSanitizer.parse(_urlController.text);
    if (parsed?.url != _detectedUrl?.url ||
        parsed?.platform != _detectedUrl?.platform) {
      setState(() {
        _detectedUrl = parsed;
      });
    }
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) {
      _showMessage('Área de transferência vazia.');
      return;
    }

    final parsed = UrlSanitizer.parse(text);
    _urlController.text = parsed?.url ?? text;
    _urlController.selection = TextSelection.fromPosition(
      TextPosition(offset: _urlController.text.length),
    );
  }

  Future<void> _startDownload() async {
    final parsed = UrlSanitizer.parse(_urlController.text);
    if (parsed == null) {
      _showMessage('Cole um link válido antes de baixar.');
      return;
    }

    final item = DownloadItem(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      url: parsed.url,
      title: '${parsed.platform} • ${parsed.url}',
      platform: parsed.platform,
      format: _selectedFormat,
      status: DownloadStatus.queued,
      progress: 0.0,
      createdAt: DateTime.now(),
    );

    _urlController.clear();
    await _enqueueAndStartDownload(item, feedbackLabel: parsed.platform);
  }

  Future<void> _retryDownload(DownloadItem item) async {
    final parsed = UrlSanitizer.parse(item.url);
    final cleanUrl = parsed?.url ?? item.url;
    final platform = parsed?.platform ?? item.platform;
    final retried = item.copyWith(
      url: cleanUrl,
      platform: platform,
      status: DownloadStatus.queued,
      progress: 0.0,
      clearErrorMessage: true,
    );
    await _enqueueAndStartDownload(retried, feedbackLabel: platform);
  }

  Future<void> _enqueueAndStartDownload(
    DownloadItem item, {
    required String feedbackLabel,
  }) async {
    final updated = await _storage.upsertDownload(item);
    if (!mounted) return;

    setState(() {
      _downloads = updated;
    });

    try {
      await _downloader.startDownload(
        id: item.id,
        url: item.url,
        format: item.format,
        platform: item.platform,
      );
      if (mounted) {
        _showMessage('Download iniciado ($feedbackLabel).');
      }
    } catch (e) {
      final failed = item.copyWith(
        status: DownloadStatus.failed,
        errorMessage: 'Não foi possível iniciar o motor nativo.',
      );
      final afterFail = await _storage.upsertDownload(failed);
      if (!mounted) return;
      setState(() {
        _downloads = afterFail;
      });
      _showMessage('Erro ao iniciar download: $e');
    }
  }

  Future<void> _onDownloadProgress(DownloadProgressEvent event) async {
    final index = _downloads.indexWhere((d) => d.id == event.id);
    if (index == -1) {
      if (event.url != null && event.url!.isNotEmpty) {
        final platform = event.platform ?? 'Mídia';
        final created = DownloadItem(
          id: event.id,
          url: event.url!,
          title: (event.title != null && event.title!.isNotEmpty)
              ? event.title!
              : '$platform • ${event.url!}',
          platform: platform,
          format: event.format ?? MediaFormat.mp4,
          status: event.status,
          progress: event.progress,
          filePath: event.filePath,
          createdAt: DateTime.now(),
          errorMessage: event.status == DownloadStatus.failed
              ? event.errorMessage
              : null,
        );
        if (!mounted) return;
        setState(() {
          _downloads = [created, ..._downloads];
        });
        if (event.status == DownloadStatus.completed ||
            event.status == DownloadStatus.failed) {
          await _storage.upsertDownload(created);
        }
      } else {
        await _refreshDownloads();
      }
      return;
    }

    final current = _downloads[index];
    final next = current.copyWith(
      status: event.status,
      progress: event.progress,
      title: (event.title != null && event.title!.isNotEmpty)
          ? event.title
          : current.title,
      filePath: event.filePath ?? current.filePath,
      errorMessage: event.errorMessage,
      clearErrorMessage: event.status != DownloadStatus.failed,
    );

    if (!mounted) return;
    setState(() {
      final copy = List<DownloadItem>.from(_downloads);
      copy[index] = next;
      _downloads = copy;
    });

    if (event.status == DownloadStatus.completed ||
        event.status == DownloadStatus.failed) {
      await _storage.upsertDownload(next);
    }
  }

  Future<void> _toggleFloatingBubble(bool enabled) async {
    try {
      if (enabled) {
        final hasPermission = await _downloader.hasOverlayPermission();
        if (!hasPermission) {
          _pendingBubbleEnable = true;
          await _downloader.startFloatingBubble();
          if (mounted) {
            _showMessage(
              'Conceda a permissão "Sobrepor a outros apps" para ativar a bolinha.',
            );
          }
          return;
        }
        final started = await _downloader.startFloatingBubble();
        if (!started) return;
      } else {
        _pendingBubbleEnable = false;
        await _downloader.stopFloatingBubble();
      }
    } on MissingPluginException {
      // Ignora em ambientes sem canal nativo (ex.: testes de widget).
    } on PlatformException catch (e) {
      if (mounted) {
        _showMessage(e.message ?? 'Erro ao atualizar bolinha flutuante.');
      }
      return;
    }

    final next = _settings.copyWith(floatingBubbleEnabled: enabled);
    await _storage.saveSettings(next);
    if (!mounted) return;
    setState(() {
      _settings = next;
    });
  }

  Future<void> _completePendingBubbleEnable() async {
    try {
      final hasPermission = await _downloader.hasOverlayPermission();
      if (!hasPermission) {
        if (mounted) {
          _showMessage('Permissão de sobreposição não concedida.');
        }
        return;
      }
      final started = await _downloader.startFloatingBubble();
      if (!started) return;

      final next = _settings.copyWith(floatingBubbleEnabled: true);
      await _storage.saveSettings(next);
      if (!mounted) return;
      setState(() {
        _settings = next;
      });
      _showMessage('Bolinha flutuante ativada.');
    } on MissingPluginException {
      // Ignora em ambientes sem canal nativo.
    } on PlatformException catch (e) {
      if (mounted) {
        _showMessage(e.message ?? 'Erro ao ativar bolinha flutuante.');
      }
    }
  }

  Future<void> _updateFormat(MediaFormat format) async {
    final next = _settings.copyWith(defaultFormat: format);
    await _storage.saveSettings(next);
    if (!mounted) return;
    setState(() {
      _selectedFormat = format;
      _settings = next;
    });
  }

  Future<void> _openFile(DownloadItem item) async {
    final path = item.filePath;
    if (path == null || path.isEmpty) return;
    final result = await OpenFilex.open(path);
    if (result.type != ResultType.done && mounted) {
      _showMessage('Não foi possível abrir o arquivo: ${result.message}');
    }
  }

  Future<void> _shareFile(DownloadItem item) async {
    final path = item.filePath;
    if (path == null || path.isEmpty) return;
    await SharePlus.instance.share(
      ShareParams(files: [XFile(path)], text: item.title),
    );
  }

  Future<void> _deleteDownload(String id) async {
    final updated = await _storage.deleteDownload(id);
    if (!mounted) return;
    setState(() {
      _downloads = updated;
    });
  }

  Future<void> _clearHistory() async {
    await _storage.clearDownloads();
    if (!mounted) return;
    setState(() {
      _downloads = [];
    });
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.download_for_offline_rounded),
            SizedBox(width: 10),
            Text(
              'BaixaAi',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        actions: [
          if (_isUpdatingEngine)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            IconButton(
              tooltip: 'Atualizar motor yt-dlp',
              onPressed: _manualUpdateYtdlp,
              icon: const Icon(Icons.system_update_alt_rounded),
            ),
          if (_downloads.isNotEmpty)
            IconButton(
              tooltip: 'Limpar histórico',
              onPressed: _clearHistory,
              icon: const Icon(Icons.delete_sweep_rounded),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: _urlController,
                          keyboardType: TextInputType.url,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _startDownload(),
                          decoration: InputDecoration(
                            labelText: 'Link do vídeo ou áudio',
                            hintText: 'Cole a URL (X, Instagram, TikTok, YT...)',
                            prefixIcon: const Icon(Icons.link_rounded),
                            suffixIcon: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_urlController.text.isNotEmpty)
                                  IconButton(
                                    tooltip: 'Limpar',
                                    onPressed: _urlController.clear,
                                    icon: const Icon(Icons.clear_rounded),
                                  ),
                                TextButton.icon(
                                  onPressed: _pasteFromClipboard,
                                  icon: const Icon(
                                    Icons.content_paste_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Colar'),
                                ),
                              ],
                            ),
                            border: const OutlineInputBorder(),
                          ),
                        ),
                        if (_detectedUrl != null) ...[
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Icon(
                                Icons.verified_rounded,
                                size: 16,
                                color: colorScheme.primary,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  '${_detectedUrl!.platform} • ${_detectedUrl!.url}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colorScheme.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 14),
                        FormatSelector(
                          selected: _selectedFormat,
                          onChanged: _updateFormat,
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: _startDownload,
                          icon: const Icon(Icons.download_rounded),
                          label: const Text('Baixar'),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: SwitchListTile(
                    secondary: const Icon(Icons.bubble_chart_rounded),
                    title: const Text('Bolinha flutuante sempre ativa'),
                    subtitle: const Text(
                      'Atalho flutuante opcional sobre outros apps',
                    ),
                    value: _settings.floatingBubbleEnabled,
                    onChanged: _toggleFloatingBubble,
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Downloads recentes',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                if (_downloads.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 32,
                        horizontal: 16,
                      ),
                      child: Column(
                        children: [
                          Icon(
                            Icons.inbox_rounded,
                            size: 40,
                            color: colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Nenhum download ainda',
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Cole um link acima ou compartilhe direto de outra rede social.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ..._downloads.map(
                    (item) => DownloadItemCard(
                      item: item,
                      onOpen: () => _openFile(item),
                      onShare: () => _shareFile(item),
                      onDelete: () => _deleteDownload(item.id),
                      onRetry: () => _retryDownload(item),
                    ),
                  ),
              ],
            ),
    );
  }
}
