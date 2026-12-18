import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';

import '../models/app_settings.dart';
import '../models/app_update_info.dart';
import '../models/download_item.dart';
import '../services/app_update_service.dart';
import '../services/download_error_advisor.dart';
import '../services/downloader_service.dart';
import '../services/storage_service.dart';
import '../services/url_sanitizer.dart';
import '../theme/app_theme.dart';
import '../widgets/app_update_sheet.dart';
import '../widgets/brand_logo.dart';
import '../widgets/brand_wordmark.dart';
import '../widgets/download_item_card.dart';
import '../widgets/format_selector.dart';
import '../widgets/quick_access_permission_sheet.dart';
import '../widgets/spotlight_tutorial.dart';
import '../widgets/video_preview_card.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.storageService,
    this.downloaderService,
    this.updateService,
    this.onSettingsChanged,
  });

  final StorageService? storageService;
  final DownloaderClient? downloaderService;
  final AppUpdateService? updateService;
  final ValueChanged<AppSettings>? onSettingsChanged;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  late final StorageService _storage;
  late final DownloaderClient _downloader;
  late final AppUpdateService _updateService;
  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  StreamSubscription<DownloadProgressEvent>? _progressSub;

  final GlobalKey _shareOnlyKey = GlobalKey();
  final GlobalKey _quickAccessKey = GlobalKey();
  final GlobalKey _historyFiltersKey = GlobalKey();
  final GlobalKey _settingsButtonKey = GlobalKey();

  AppSettings _settings = const AppSettings();
  MediaFormat _selectedFormat = MediaFormat.mp4;
  int? _selectedMaxHeight;
  bool _shareOnly = false;
  List<DownloadItem> _downloads = [];
  SanitizedUrlResult? _detectedUrl;
  SanitizedUrlResult? _clipboardSuggestion;
  String? _dismissedClipboardUrl;
  VideoInfoPreview? _videoPreview;
  bool _isFetchingPreview = false;
  Timer? _previewDebounce;
  int _previewRequestToken = 0;
  bool _isLoading = true;
  bool _pendingBubbleEnable = false;
  bool _showTutorial = false;
  bool _notificationPermissionRequestedThisSession = false;
  bool _updateCheckRequestedThisSession = false;
  InstalledAppVersion? _installedVersion;
  bool _isCheckingAppUpdate = false;
  bool _isUpdatingEngine = false;
  String _searchQuery = '';
  String _selectedHistoryFilter = 'Todos';
  final Set<String> _autoSharedIds = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _storage = widget.storageService ?? StorageService();
    _downloader = widget.downloaderService ?? DownloaderService();
    _updateService =
        widget.updateService ?? AppUpdateService(storage: _storage);
    _urlController.addListener(_onUrlChanged);
    _progressSub = _downloader.progressStream.listen(_onDownloadProgress);
    _loadInitialData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _previewDebounce?.cancel();
    _progressSub?.cancel();
    _urlController.removeListener(_onUrlChanged);
    _urlController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_cleanupAndRefreshDownloads());
      if (!_showTutorial) {
        unawaited(_checkClipboardSuggestion());
      }
      if (_pendingBubbleEnable) {
        _pendingBubbleEnable = false;
        _completePendingBubbleEnable();
      } else {
        unawaited(_refreshSettingsFromDisk());
      }
    }
  }

  Future<void> _refreshSettingsFromDisk() async {
    final refreshed = await _storage.loadSettings(reload: true);
    if (!mounted) return;
    if (refreshed.floatingBubbleEnabled != _settings.floatingBubbleEnabled) {
      setState(() {
        _settings = refreshed;
      });
      widget.onSettingsChanged?.call(refreshed);
    }
  }

  Future<void> _cleanupAndRefreshDownloads() async {
    await _silentlyCleanupExpiredTempCache();
    await _refreshDownloads();
  }

  Future<int> _silentlyCleanupExpiredTempCache() async {
    try {
      return await _downloader.cleanupExpiredTempCache();
    } on MissingPluginException {
      // Ignora em ambientes sem canal nativo.
      return 0;
    } catch (_) {
      // Falha silenciosa.
      return 0;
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
    final shouldShowTutorial = !settings.hasSeenTutorial;
    setState(() {
      _settings = settings;
      _selectedFormat = settings.defaultFormat;
      _selectedMaxHeight = settings.defaultQuality.maxHeight;
      _shareOnly = settings.defaultShareOnly;
      _downloads = downloads;
      _isLoading = false;
      _showTutorial = shouldShowTutorial;
    });
    unawaited(_loadInstalledVersion());
    unawaited(_silentlyCleanupAndRefreshOnStart());
    unawaited(_silentlyEnsureYtdlpUpdated());
    if (!shouldShowTutorial) {
      unawaited(_requestNotificationPermissionIfNeeded());
      unawaited(_checkClipboardSuggestion());
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_showTutorial) {
          unawaited(_silentlyCheckForAppUpdate());
        }
      });
    }
  }

  Future<void> _silentlyCheckForAppUpdate() async {
    if (_updateCheckRequestedThisSession || _showTutorial) return;
    _updateCheckRequestedThisSession = true;
    try {
      final updateInfo = await _updateService.checkForUpdate(force: false);
      if (!mounted ||
          _showTutorial ||
          updateInfo == null ||
          !updateInfo.hasUpdate) {
        return;
      }
      await showAppUpdateSheet(
        context,
        updateInfo: updateInfo,
        updateService: _updateService,
        allowIgnore: true,
      );
    } catch (_) {
      // Falha silenciosa: nunca exibir erro de rede na abertura.
    }
  }

  Future<void> _loadInstalledVersion() async {
    try {
      final installedVersion = await _updateService.getInstalledVersion();
      if (!mounted) return;
      setState(() {
        _installedVersion = installedVersion;
      });
    } catch (_) {
      // Falha silenciosa: mantém fallback 'BaixaAi'.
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

  Future<void> _checkForAppUpdatesFromFooter() async {
    if (_isCheckingAppUpdate) return;
    setState(() => _isCheckingAppUpdate = true);
    try {
      final updateInfo = await _updateService.checkForUpdate(force: true);
      final installed = await _updateService.getInstalledVersion();
      if (!mounted) return;
      setState(() {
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
        final normalized = normalizeSemver(rawCurrent);
        final versionText = normalized.isEmpty ? rawCurrent.trim() : normalized;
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

  Future<void> _requestNotificationPermissionIfNeeded() async {
    if (_notificationPermissionRequestedThisSession || _showTutorial) return;
    _notificationPermissionRequestedThisSession = true;
    try {
      await _downloader.requestNotificationPermission();
    } on MissingPluginException {
      // Ignora em ambientes sem canal nativo.
    } catch (_) {
      // Falha silenciosa.
    }
  }

  Future<void> _checkClipboardSuggestion() async {
    if (_showTutorial) return;
    if (!_settings.clipboardAutoDetect) {
      if (mounted && _clipboardSuggestion != null) {
        setState(() => _clipboardSuggestion = null);
      }
      return;
    }

    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final raw = data?.text?.trim() ?? '';
      final parsed = UrlSanitizer.parse(raw);
      if (!mounted || _showTutorial) return;
      if (parsed == null ||
          parsed.url == _dismissedClipboardUrl ||
          parsed.url == _detectedUrl?.url ||
          parsed.url == _urlController.text.trim()) {
        if (_clipboardSuggestion != null) {
          setState(() => _clipboardSuggestion = null);
        }
        return;
      }
      setState(() {
        _clipboardSuggestion = parsed;
      });
    } catch (_) {
      // Ignora em ambientes sem acesso ao clipboard.
    }
  }

  void _applyClipboardSuggestion() {
    final suggestion = _clipboardSuggestion;
    if (suggestion == null) return;
    _urlController.text = suggestion.url;
    _urlController.selection = TextSelection.fromPosition(
      TextPosition(offset: _urlController.text.length),
    );
    setState(() {
      _clipboardSuggestion = null;
    });
  }

  void _dismissClipboardSuggestion() {
    final suggestion = _clipboardSuggestion;
    if (suggestion == null) return;
    setState(() {
      _dismissedClipboardUrl = suggestion.url;
      _clipboardSuggestion = null;
    });
  }

  Future<void> _completeTutorial() async {
    if (!mounted) return;
    setState(() {
      _showTutorial = false;
    });
    if (!_settings.hasSeenTutorial) {
      final next = _settings.copyWith(hasSeenTutorial: true);
      await _storage.saveSettings(next);
      if (!mounted) return;
      setState(() {
        _settings = next;
      });
      widget.onSettingsChanged?.call(next);
    }
    unawaited(_requestNotificationPermissionIfNeeded());
    unawaited(_checkClipboardSuggestion());
  }

  void _openTutorial() {
    setState(() {
      _showTutorial = true;
    });
  }

  Future<void> _silentlyCleanupAndRefreshOnStart() async {
    final removed = await _silentlyCleanupExpiredTempCache();
    if (removed > 0) {
      await _refreshDownloads();
    }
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

  String? _resolveQualityLabel(int? maxHeight) {
    if (_selectedFormat != MediaFormat.mp4) return null;
    if (maxHeight == null) {
      final best = _videoPreview?.bestResolution;
      return best != null ? 'Melhor (${best.label})' : 'Melhor';
    }
    return '${maxHeight}p';
  }

  void _onUrlChanged() {
    final parsed = UrlSanitizer.parse(_urlController.text);
    final urlChanged = parsed?.url != _detectedUrl?.url ||
        parsed?.platform != _detectedUrl?.platform;
    if (!urlChanged) return;

    _previewDebounce?.cancel();
    final token = ++_previewRequestToken;

    setState(() {
      _detectedUrl = parsed;
      _videoPreview = null;
      _isFetchingPreview = false;
      _selectedMaxHeight = _settings.defaultQuality.maxHeight;
    });

    if (parsed == null) return;

    _previewDebounce = Timer(const Duration(milliseconds: 300), () {
      unawaited(_fetchVideoPreview(parsed.url, token));
    });
  }

  Future<void> _fetchVideoPreview(String url, int token) async {
    if (!mounted || token != _previewRequestToken) return;
    setState(() {
      _isFetchingPreview = true;
    });

    try {
      final preview = await _downloader.fetchVideoInfo(url);
      if (!mounted || token != _previewRequestToken) return;
      setState(() {
        _videoPreview = preview;
        _isFetchingPreview = false;
        _reconcileSelectedQualityWithPreview(preview);
      });
    } on MissingPluginException {
      if (!mounted || token != _previewRequestToken) return;
      setState(() {
        _isFetchingPreview = false;
      });
    } catch (_) {
      if (!mounted || token != _previewRequestToken) return;
      setState(() {
        _isFetchingPreview = false;
      });
    }
  }

  void _reconcileSelectedQualityWithPreview(VideoInfoPreview? preview) {
    final resolutions = preview?.resolutions ?? const <VideoResolutionOption>[];
    if (resolutions.isEmpty) return;

    final current = _selectedMaxHeight;
    if (current == null) return;

    final bestHeight = resolutions.first.height;
    if (current >= bestHeight) {
      _selectedMaxHeight = null;
      return;
    }

    final exactMatch = resolutions.any((r) => r.height == current);
    if (!exactMatch) {
      final lower = resolutions.where((r) => r.height <= current);
      _selectedMaxHeight = lower.isNotEmpty ? lower.first.height : null;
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

    final previewTitle = _videoPreview?.title.trim();
    final itemTitle = (previewTitle != null && previewTitle.isNotEmpty)
        ? previewTitle
        : '${parsed.platform} • ${parsed.url}';
    final effectiveMaxHeight =
        _selectedFormat == MediaFormat.mp4 ? _selectedMaxHeight : null;

    final item = DownloadItem(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      url: parsed.url,
      title: itemTitle,
      platform: parsed.platform,
      format: _selectedFormat,
      status: DownloadStatus.queued,
      progress: 0.0,
      createdAt: DateTime.now(),
      shareOnly: _shareOnly,
      qualityLabel: _resolveQualityLabel(effectiveMaxHeight),
      thumbnailUrl: _videoPreview?.thumbnailUrl,
      durationSeconds: (_videoPreview?.durationSeconds ?? 0) > 0
          ? _videoPreview!.durationSeconds
          : null,
    );

    _urlController.clear();
    await _enqueueAndStartDownload(
      item,
      feedbackLabel: parsed.platform,
      maxHeight: effectiveMaxHeight,
    );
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
    await _enqueueAndStartDownload(
      retried,
      feedbackLabel: platform,
      maxHeight: item.format == MediaFormat.mp4
          ? _settings.defaultQuality.maxHeight
          : null,
    );
  }

  Future<void> _enqueueAndStartDownload(
    DownloadItem item, {
    required String feedbackLabel,
    int? maxHeight,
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
        shareOnly: item.shareOnly,
        maxHeight: maxHeight,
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
          shareOnly: event.shareOnly ?? false,
          expiresAt: event.expiresAt,
        );
        if (!mounted) return;
        setState(() {
          _downloads = [created, ..._downloads];
        });
        if (event.status == DownloadStatus.completed ||
            event.status == DownloadStatus.failed) {
          await _storage.upsertDownload(created);
          _maybeAutoShareCompletedTempItem(created);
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
      shareOnly: event.shareOnly ?? current.shareOnly,
      expiresAt: event.expiresAt ?? current.expiresAt,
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
      _maybeAutoShareCompletedTempItem(next);
    }
  }

  void _maybeAutoShareCompletedTempItem(DownloadItem item) {
    if (item.status != DownloadStatus.completed || !item.shareOnly) return;
    if (item.filePath == null || item.filePath!.isEmpty || item.isExpired()) {
      return;
    }
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    final isForeground =
        lifecycle == null || lifecycle == AppLifecycleState.resumed;
    if (!isForeground) return;
    if (_autoSharedIds.add(item.id)) {
      unawaited(_shareFile(item));
    }
  }

  Future<void> _toggleFloatingBubble(bool enabled) async {
    try {
      if (enabled) {
        final hasPermission = await _downloader.hasOverlayPermission();
        if (!hasPermission) {
          if (!mounted) return;
          final approved = await showQuickAccessPermissionSheet(context);
          if (!approved || !mounted) return;
          _pendingBubbleEnable = true;
          await _downloader.startFloatingBubble();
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
    widget.onSettingsChanged?.call(next);
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(
          initialSettings: _settings,
          storageService: _storage,
          downloaderService: _downloader,
          updateService: _updateService,
          onSettingsChanged: (updated) {
            if (mounted) {
              setState(() {
                _settings = updated;
                _selectedFormat = updated.defaultFormat;
                _shareOnly = updated.defaultShareOnly;
                if (_videoPreview == null) {
                  _selectedMaxHeight = updated.defaultQuality.maxHeight;
                }
              });
            }
            widget.onSettingsChanged?.call(updated);
          },
        ),
      ),
    );
    final refreshed = await _storage.loadSettings();
    if (!mounted) return;
    setState(() {
      _settings = refreshed;
    });
    widget.onSettingsChanged?.call(refreshed);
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
      widget.onSettingsChanged?.call(next);
      _showMessage('Acesso Rápido ativado.');
    } on MissingPluginException {
      // Ignora em ambientes sem canal nativo.
    } on PlatformException catch (e) {
      if (mounted) {
        _showMessage(e.message ?? 'Erro ao ativar Acesso Rápido.');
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
    if (item.isExpired()) {
      _showMessage('Este arquivo temporário expirou.');
      return;
    }
    final path = item.filePath;
    if (path == null || path.isEmpty) return;
    if (item.shareOnly) {
      try {
        final opened = await _downloader.shareTempFile(
          filePath: path,
        );
        if (opened) return;
      } on MissingPluginException {
        // Fallback para SharePlus em ambientes sem canal nativo.
      } catch (_) {
        // Fallback para SharePlus.
      }
    }
    await SharePlus.instance.share(
      ShareParams(files: [XFile(path)]),
    );
  }

  Future<void> _promoteTempToGallery(DownloadItem item) async {
    if (item.isExpired()) {
      _showMessage('Este arquivo temporário já expirou.');
      return;
    }
    try {
      final promoted = await _downloader.promoteTempToGallery(item.id);
      final updatedItem = item.copyWith(
        shareOnly: false,
        clearExpiresAt: true,
        filePath: promoted.filePath.isNotEmpty
            ? promoted.filePath
            : item.filePath,
      );
      final updated = await _storage.upsertDownload(updatedItem);
      if (!mounted) return;
      setState(() {
        _downloads = updated;
      });
      _showMessage('Salvo na galeria!');
    } catch (e) {
      _showMessage('Não foi possível salvar na galeria: $e');
    }
  }

  Future<void> _cancelDownload(DownloadItem item) async {
    try {
      await _downloader.cancelDownload(item.id);
    } on MissingPluginException {
      // Ignora em ambientes sem canal nativo.
    } catch (_) {
      // Continua atualizando estado local.
    }
    final cancelled = item.copyWith(
      status: DownloadStatus.failed,
      errorMessage: 'Download cancelado.',
    );
    final updated = await _storage.upsertDownload(cancelled);
    if (!mounted) return;
    setState(() {
      _downloads = updated;
    });
    _showMessage('Download cancelado.');
  }

  Future<void> _deleteDownload(String id) async {
    final updated = await _storage.deleteDownload(id);
    if (!mounted) return;
    setState(() {
      _downloads = updated;
    });
  }

  Future<void> _updateYtdlpFromCard() async {
    if (_isUpdatingEngine) return;
    setState(() => _isUpdatingEngine = true);
    try {
      final result = await _downloader.updateYtdlp();
      await _storage.saveLastYtdlpUpdate(DateTime.now());
      if (!mounted) return;
      if (result == 'DONE') {
        _showMessage(
          'Motor yt-dlp atualizado! Agora toque em "Tentar novamente".',
        );
      } else if (result == 'ALREADY_UP_TO_DATE') {
        _showMessage(
          'O motor yt-dlp já está atualizado. Alterne entre Wi-Fi e 4G/5G (ou Modo Avião por 5s) e tente novamente.',
        );
      } else {
        _showMessage('Status do motor yt-dlp: $result');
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

  List<String> get _availableHistoryFilters {
    const defaults = <String>[
      'Todos',
      'Só enviar',
      'Instagram',
      'TikTok',
      'X',
      'YouTube',
    ];
    final filters = <String>[...defaults];
    for (final item in _downloads) {
      final normalized = item.platform == 'X/Twitter' ? 'X' : item.platform;
      if (normalized.isNotEmpty && !filters.contains(normalized)) {
        filters.add(normalized);
      }
    }
    return filters;
  }

  List<DownloadItem> get _filteredDownloads {
    final query = _searchQuery.trim().toLowerCase();
    return _downloads.where((item) {
      if (_selectedHistoryFilter == 'Só enviar') {
        if (!item.shareOnly) return false;
      } else if (_selectedHistoryFilter != 'Todos') {
        final itemPlatform =
            item.platform == 'X/Twitter' ? 'X' : item.platform;
        if (itemPlatform != _selectedHistoryFilter) return false;
      }

      if (query.isNotEmpty) {
        final inTitle = item.title.toLowerCase().contains(query);
        final inUrl = item.url.toLowerCase().contains(query);
        final inPlatform = item.platform.toLowerCase().contains(query);
        if (!inTitle && !inUrl && !inPlatform) return false;
      }
      return true;
    }).toList();
  }

  List<SpotlightStep> get _spotlightSteps => <SpotlightStep>[
        SpotlightStep(
          targetKey: _shareOnlyKey,
          title: 'Só para enviar',
          description:
              'Baixe em cache temporário de 1 hora para compartilhar direto sem encher a galeria.',
          icon: Icons.share_rounded,
          borderRadius: 999,
        ),
        SpotlightStep(
          targetKey: _quickAccessKey,
          title: 'Acesso Rápido',
          description:
              'Ative o atalho flutuante opcional para baixar vídeos de qualquer app sem sair da tela.',
          icon: Icons.bolt_rounded,
          borderRadius: 16,
        ),
        SpotlightStep(
          targetKey: _historyFiltersKey,
          title: 'Todos & Temporários',
          description:
              'Filtre seus downloads entre todos os itens, arquivos temporários ou por rede social.',
          icon: Icons.filter_list_rounded,
          borderRadius: 999,
        ),
        SpotlightStep(
          targetKey: _settingsButtonKey,
          title: 'Configurações & Temas',
          description:
              'Alterne entre Modo Claro e Midnight Purple, ajuste a qualidade padrão e gerencie o cache.',
          icon: Icons.tune_rounded,
          borderRadius: 999,
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final tokens = AppTheme.tokensOf(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final filteredDownloads = _filteredDownloads;
    final historyFilters = _availableHistoryFilters;

    return Stack(
      children: [
        Scaffold(
          appBar: AppBar(
            title: const Row(
              children: [
                BrandLogo(size: 30),
                SizedBox(width: 10),
                BrandWordmark(height: 22),
              ],
            ),
            actions: [
              IconButton(
                key: const Key('tutorial_button'),
                tooltip: 'Tutorial',
                onPressed: _openTutorial,
                icon: const Icon(Icons.help_outline_rounded),
              ),
              IconButton(
                key: _settingsButtonKey,
                tooltip: 'Configurações',
                onPressed: _openSettings,
                icon: const Icon(Icons.settings_rounded),
              ),
            ],
          ),
          body: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  physics: _showTutorial
                      ? const NeverScrollableScrollPhysics()
                      : null,
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + bottomInset),
                  children: [
                    if (_clipboardSuggestion != null && !_showTutorial) ...[
                      Container(
                        key: const Key('clipboard_banner'),
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.elevated,
                          borderRadius:
                              BorderRadius.circular(AppTheme.cardRadius),
                          border: Border.all(
                            color: tokens.accent.withValues(alpha: 0.4),
                            width: AppTheme.borderWidth,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.content_paste_go_rounded,
                              size: 18,
                              color: tokens.accent,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Link do ${_clipboardSuggestion!.platform} detectado — Colar?',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: tokens.textPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            FilledButton.tonal(
                              key: const Key('clipboard_banner_paste'),
                              onPressed: _applyClipboardSuggestion,
                              style: FilledButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                              ),
                              child: const Text('Colar'),
                            ),
                            IconButton(
                              tooltip: 'Dispensar',
                              visualDensity: VisualDensity.compact,
                              onPressed: _dismissClipboardSuggestion,
                              icon: Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: tokens.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextField(
                              key: const Key('url_input_field'),
                              controller: _urlController,
                              keyboardType: TextInputType.url,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => _startDownload(),
                              decoration: InputDecoration(
                                labelText: 'Link do vídeo ou áudio',
                                hintText:
                                    'Cole a URL (X, Instagram, TikTok, YT...)',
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
                                      style:
                                          theme.textTheme.bodySmall?.copyWith(
                                        color: colorScheme.primary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (DownloadErrorAdvisor.isInstagramStoryUrl(
                                _detectedUrl!.url,
                              )) ...[
                                const SizedBox(height: 8),
                                Container(
                                  key: const Key('instagram_story_notice'),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: tokens.elevated,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: colorScheme.secondary
                                          .withValues(alpha: 0.35),
                                      width: AppTheme.borderWidth,
                                    ),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                        Icons.info_outline_rounded,
                                        size: 16,
                                        color: colorScheme.secondary,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'Stories e conteúdos de páginas privadas ou restritas não podem ser baixados sem login por limitação do próprio Instagram.',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                            color: tokens.textSecondary,
                                            height: 1.3,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              if (_videoPreview != null) ...[
                                const SizedBox(height: 10),
                                VideoPreviewCard(
                                  preview: _videoPreview!,
                                  platform: _detectedUrl!.platform,
                                ),
                              ] else if (_isFetchingPreview) ...[
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: colorScheme.primary,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Buscando prévia e resoluções...',
                                      style:
                                          theme.textTheme.bodySmall?.copyWith(
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                            const SizedBox(height: 14),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  FormatSelector(
                                    selected: _selectedFormat,
                                    onChanged: _updateFormat,
                                  ),
                                  if (_selectedFormat == MediaFormat.mp4) ...[
                                    const SizedBox(width: 8),
                                    QualityPillSelector(
                                      selectedMaxHeight: _selectedMaxHeight,
                                      preview: _videoPreview,
                                      isLoadingPreview: _isFetchingPreview,
                                      onChanged: (value) {
                                        setState(() {
                                          _selectedMaxHeight = value;
                                        });
                                      },
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Material(
                                key: _shareOnlyKey,
                                color: _shareOnly
                                    ? tokens.accentSecondary
                                        .withValues(alpha: 0.14)
                                    : tokens.card,
                                shape: StadiumBorder(
                                  side: BorderSide(
                                    color: _shareOnly
                                        ? tokens.accentSecondary
                                        : tokens.border,
                                    width: AppTheme.borderWidth,
                                  ),
                                ),
                                child: InkWell(
                                  key: const Key('share_only_pill'),
                                  customBorder: const StadiumBorder(),
                                  onTap: () {
                                    setState(() {
                                      _shareOnly = !_shareOnly;
                                    });
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 9,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.share_rounded,
                                          size: 16,
                                          color: _shareOnly
                                              ? tokens.accentSecondary
                                              : tokens.textSecondary,
                                        ),
                                        const SizedBox(width: 8),
                                        Flexible(
                                          child: Text(
                                            'Só para enviar (não salvar na galeria)',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.labelMedium
                                                ?.copyWith(
                                              color: _shareOnly
                                                  ? tokens.accentSecondary
                                                  : tokens.textPrimary,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            FilledButton.icon(
                              onPressed: _startDownload,
                              icon: const Icon(Icons.download_rounded),
                              label: const Text('Baixar'),
                              style: FilledButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Card(
                      key: _quickAccessKey,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.bolt_rounded,
                              size: 20,
                              color: _settings.floatingBubbleEnabled
                                  ? tokens.accent
                                  : tokens.textSecondary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Acesso Rápido',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Switch(
                              key: const Key('quick_access_switch'),
                              value: _settings.floatingBubbleEnabled,
                              onChanged: _toggleFloatingBubble,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Downloads recentes',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (_downloads.isNotEmpty)
                          TextButton.icon(
                            onPressed: _clearHistory,
                            icon: const Icon(
                              Icons.delete_sweep_rounded,
                              size: 18,
                            ),
                            label: const Text('Limpar'),
                          ),
                      ],
                    ),
                    if (_downloads.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      TextField(
                        key: const Key('history_search_field'),
                        controller: _searchController,
                        onChanged: (value) {
                          setState(() {
                            _searchQuery = value;
                          });
                        },
                        decoration: InputDecoration(
                          hintText: 'Buscar no histórico...',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  tooltip: 'Limpar busca',
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() {
                                      _searchQuery = '';
                                    });
                                  },
                                  icon: const Icon(Icons.clear_rounded),
                                )
                              : null,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      key: _historyFiltersKey,
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (var i = 0; i < historyFilters.length; i++) ...[
                            if (i > 0) const SizedBox(width: 8),
                            ChoiceChip(
                              label: Text(historyFilters[i]),
                              selected:
                                  _selectedHistoryFilter == historyFilters[i],
                              onSelected: (_) {
                                setState(() {
                                  _selectedHistoryFilter = historyFilters[i];
                                });
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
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
                    else if (filteredDownloads.isEmpty)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 28,
                            horizontal: 16,
                          ),
                          child: Column(
                            children: [
                              Icon(
                                Icons.filter_alt_off_rounded,
                                size: 34,
                                color: colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Nenhum item encontrado para esse filtro.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      ...filteredDownloads.map(
                        (item) => DownloadItemCard(
                          item: item,
                          onOpen: () => _openFile(item),
                          onShare: () => _shareFile(item),
                          onDelete: () => _deleteDownload(item.id),
                          onRetry: () => _retryDownload(item),
                          onCancel: (item.status == DownloadStatus.queued ||
                                  item.status == DownloadStatus.downloading)
                              ? () => _cancelDownload(item)
                              : null,
                          onSaveToGallery: item.shareOnly && !item.isExpired()
                              ? () => _promoteTempToGallery(item)
                              : null,
                          onUpdateEngine: _updateYtdlpFromCard,
                          isUpdatingEngine: _isUpdatingEngine,
                        ),
                      ),
                    const SizedBox(height: 24),
                    Center(
                      child: InkWell(
                        key: const Key('home_version_footer'),
                        borderRadius: BorderRadius.circular(12),
                        onTap: _isCheckingAppUpdate
                            ? null
                            : _checkForAppUpdatesFromFooter,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_isCheckingAppUpdate) ...[
                                SizedBox(
                                  width: 12,
                                  height: 12,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 1.8,
                                    color: tokens.textSecondary,
                                  ),
                                ),
                                const SizedBox(width: 8),
                              ],
                              Text(
                                _isCheckingAppUpdate
                                    ? 'Verificando atualizações...'
                                    : _formatInstalledVersionLabel(),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: tokens.textSecondary,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
        ),
        if (_showTutorial && !_isLoading)
          SpotlightTutorialOverlay(
            steps: _spotlightSteps,
            onFinish: _completeTutorial,
            onSkip: _completeTutorial,
          ),
      ],
    );
  }
}
