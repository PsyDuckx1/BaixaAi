import 'dart:async';

import 'package:baixa_ai/models/app_settings.dart';
import 'package:baixa_ai/models/app_update_info.dart';
import 'package:baixa_ai/models/download_item.dart';
import 'package:baixa_ai/screens/home_screen.dart';
import 'package:baixa_ai/screens/settings_screen.dart';
import 'package:baixa_ai/services/app_update_service.dart';
import 'package:baixa_ai/services/downloader_service.dart';
import 'package:baixa_ai/services/storage_service.dart';
import 'package:baixa_ai/theme/app_theme.dart';
import 'package:baixa_ai/widgets/app_update_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAppUpdateService extends AppUpdateService {
  _FakeAppUpdateService({
    this.installedVersion = const InstalledAppVersion(
      versionName: '1.3.0',
      versionCode: 4,
    ),
    this.checkResult,
    this.checkError,
    this.canInstall = true,
  });

  final StreamController<UpdateDownloadProgress> progressController =
      StreamController<UpdateDownloadProgress>.broadcast();

  InstalledAppVersion installedVersion;
  DateTime? lastCheckAt;
  AppUpdateInfo? checkResult;
  Object? checkError;
  bool canInstall;
  bool startDownloadResult = true;
  bool installApkResult = true;

  int checkForUpdateCalls = 0;
  bool? lastForceParam;
  int startDownloadCalls = 0;
  String? lastDownloadUrl;
  int cancelDownloadCalls = 0;
  int openPermissionSettingsCalls = 0;
  int installApkCalls = 0;
  String? lastInstalledFilePath;
  String? ignoredVersion;

  @override
  Future<InstalledAppVersion> getInstalledVersion() async => installedVersion;

  @override
  Future<DateTime?> getLastUpdateCheckAt() async => lastCheckAt;

  @override
  Future<AppUpdateInfo?> checkForUpdate({bool force = false}) async {
    checkForUpdateCalls++;
    lastForceParam = force;
    if (checkError != null) {
      throw checkError!;
    }
    lastCheckAt = DateTime(2026, 4, 20, 14, 30);
    return checkResult;
  }

  @override
  Future<void> ignoreVersion(String version) async {
    ignoredVersion = version;
  }

  @override
  Future<bool> canInstallPackages() async => canInstall;

  @override
  Future<bool> openInstallPermissionSettings() async {
    openPermissionSettingsCalls++;
    return true;
  }

  @override
  Future<bool> startDownload(String url) async {
    startDownloadCalls++;
    lastDownloadUrl = url;
    return startDownloadResult;
  }

  @override
  Future<bool> cancelDownload() async {
    cancelDownloadCalls++;
    return true;
  }

  @override
  Future<bool> installApk(String filePath) async {
    installApkCalls++;
    lastInstalledFilePath = filePath;
    return installApkResult;
  }

  @override
  Stream<UpdateDownloadProgress> get progressStream =>
      progressController.stream;

  Future<void> dispose() => progressController.close();
}

class _FakeDownloaderClient implements DownloaderClient {
  final _controller = StreamController<DownloadProgressEvent>.broadcast();

  @override
  Stream<DownloadProgressEvent> get progressStream => _controller.stream;

  @override
  Future<void> startDownload({
    required String id,
    required String url,
    required MediaFormat format,
    required String platform,
    bool shareOnly = false,
    int? maxHeight,
  }) async {}

  @override
  Future<void> cancelDownload(String id) async {}

  @override
  Future<String> updateYtdlp() async => 'DONE';

  @override
  Future<String> ensureYtdlpUpdated() async => 'SKIPPED';

  @override
  Future<bool> hasOverlayPermission() async => true;

  @override
  Future<bool> requestNotificationPermission() async => true;

  @override
  Future<bool> startFloatingBubble() async => true;

  @override
  Future<void> stopFloatingBubble() async {}

  @override
  Future<TempCacheStats> getTempCacheStats() async => const TempCacheStats();

  @override
  Future<int> clearTempCache() async => 0;

  @override
  Future<int> cleanupExpiredTempCache() async => 0;

  @override
  Future<PromoteTempResult> promoteTempToGallery(String id) async =>
      PromoteTempResult(id: id, filePath: '/tmp/$id.mp4');

  @override
  Future<bool> shareTempFile({
    required String filePath,
    String? title,
  }) async =>
      true;

  @override
  Future<VideoInfoPreview?> fetchVideoInfo(String url) async => null;
}

AppUpdateInfo _sampleUpdateInfo({
  String releaseNotes = '• Novo atualizador in-app\n• Melhorias de performance',
  int? apkSizeBytes = 64 * 1024 * 1024,
  bool hasUpdate = true,
}) {
  return AppUpdateInfo(
    currentVersion: '1.3.0',
    latestVersion: '1.4.0',
    tagName: 'v1.4.0',
    downloadUrl:
        'https://github.com/PsyDuckx1/BaixaAi/releases/latest/download/BaixaAi.apk',
    apkSizeBytes: apkSizeBytes,
    releaseNotes: releaseNotes,
    publishedAt: DateTime(2026, 4, 20),
    hasUpdate: hasUpdate,
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AppUpdateSheet', () {
    testWidgets(
      'renderiza estado inicial, fallback de notas e ação Ignorar esta versão',
      (tester) async {
        final service = _FakeAppUpdateService();
        addTearDown(service.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    onPressed: () {
                      showAppUpdateSheet(
                        context,
                        updateInfo: _sampleUpdateInfo(releaseNotes: '   '),
                        updateService: service,
                        allowIgnore: true,
                      );
                    },
                    child: const Text('Abrir'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Abrir'));
        await tester.pumpAndSettle();

        expect(find.text('Nova versão disponível'), findsOneWidget);
        expect(find.text('v1.3.0 → v1.4.0'), findsOneWidget);
        expect(find.text('~64 MB'), findsOneWidget);
        expect(
          find.text('Melhorias gerais e correções de estabilidade.'),
          findsOneWidget,
        );
        expect(find.text('Atualizar agora'), findsOneWidget);
        expect(find.text('Depois'), findsOneWidget);
        expect(find.text('Ignorar esta versão'), findsOneWidget);

        await tester.tap(find.text('Ignorar esta versão'));
        await tester.pumpAndSettle();

        expect(service.ignoredVersion, '1.4.0');
        expect(find.text('Nova versão disponível'), findsNothing);
      },
    );

    testWidgets(
      'exibe progresso de download (determinado/indeterminado) e permite cancelar',
      (tester) async {
        final service = _FakeAppUpdateService();
        addTearDown(service.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: AppUpdateSheet(
                updateInfo: _sampleUpdateInfo(),
                updateService: service,
                allowIgnore: false,
              ),
            ),
          ),
        );

        expect(find.text('Ignorar esta versão'), findsNothing);

        await tester.tap(find.text('Atualizar agora'));
        await tester.pump();

        expect(service.startDownloadCalls, 1);
        expect(find.byType(LinearProgressIndicator), findsOneWidget);
        expect(find.text('Cancelar'), findsOneWidget);

        service.progressController.add(
          const UpdateDownloadProgress(
            status: UpdateDownloadStatus.downloading,
            progress: 0.45,
            downloadedBytes: 28 * 1024 * 1024,
            totalBytes: 64 * 1024 * 1024,
          ),
        );
        await tester.pump();

        expect(find.text('45%'), findsOneWidget);
        expect(find.text('28.0 MB / 64.0 MB'), findsOneWidget);

        final indicator = tester.widget<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator),
        );
        expect(indicator.value, closeTo(0.45, 0.001));

        // Progresso indeterminado quando progress < 0
        service.progressController.add(
          const UpdateDownloadProgress(
            status: UpdateDownloadStatus.downloading,
            progress: -1,
            downloadedBytes: 5 * 1024 * 1024,
            totalBytes: -1,
          ),
        );
        await tester.pump();
        await tester.pump();

        final indeterminate = tester.widget<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator),
        );
        expect(indeterminate.value, isNull);
        expect(find.text('Baixando...'), findsOneWidget);

        await tester.tap(find.text('Cancelar'));
        await tester.pump();

        expect(service.cancelDownloadCalls, 1);
        expect(find.text('Atualizar agora'), findsOneWidget);
      },
    );

    testWidgets(
      'solicita permissão quando canInstallPackages é false e instala ao retornar para resumed',
      (tester) async {
        final service = _FakeAppUpdateService(canInstall: false);
        addTearDown(service.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: AppUpdateSheet(
                updateInfo: _sampleUpdateInfo(),
                updateService: service,
              ),
            ),
          ),
        );

        await tester.tap(find.text('Atualizar agora'));
        await tester.pump();

        service.progressController.add(
          const UpdateDownloadProgress(
            status: UpdateDownloadStatus.completed,
            progress: 1.0,
            downloadedBytes: 64 * 1024 * 1024,
            totalBytes: 64 * 1024 * 1024,
            filePath: '/cache/updates/BaixaAi-update.apk',
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text(
            'Permita que o BaixaAí instale atualizações nas configurações do Android.',
          ),
          findsOneWidget,
        );
        expect(find.text('Autorizar instalação'), findsOneWidget);
        expect(service.installApkCalls, 0);

        await tester.tap(find.text('Autorizar instalação'));
        await tester.pump();
        expect(service.openPermissionSettingsCalls, 1);

        // Usuário concedeu permissão e voltou ao app
        service.canInstall = true;
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pumpAndSettle();

        expect(service.installApkCalls, 1);
        expect(
          service.lastInstalledFilePath,
          '/cache/updates/BaixaAi-update.apk',
        );
        expect(find.text('Instalar agora'), findsOneWidget);
      },
    );

    testWidgets(
      'exibe estado de erro e permite tentar novamente',
      (tester) async {
        final service = _FakeAppUpdateService();
        addTearDown(service.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: AppUpdateSheet(
                updateInfo: _sampleUpdateInfo(),
                updateService: service,
              ),
            ),
          ),
        );

        await tester.tap(find.text('Atualizar agora'));
        await tester.pump();

        service.progressController.add(
          const UpdateDownloadProgress(
            status: UpdateDownloadStatus.failed,
            progress: 0.2,
            downloadedBytes: 1024,
            totalBytes: 4096,
            error: 'Conexão interrompida durante o download.',
          ),
        );
        await tester.pump();

        expect(
          find.text('Conexão interrompida durante o download.'),
          findsOneWidget,
        );
        expect(find.text('Tentar novamente'), findsOneWidget);

        await tester.tap(find.text('Tentar novamente'));
        await tester.pump();

        expect(service.startDownloadCalls, 2);
        expect(find.byType(LinearProgressIndicator), findsOneWidget);
      },
    );
  });

  group('SettingsScreen — Atualizações do App', () {
    testWidgets(
      'mostra SnackBar quando já está na versão mais recente',
      (tester) async {
        final storage = StorageService();
        final downloader = _FakeDownloaderClient();
        final updateService = _FakeAppUpdateService(
          installedVersion: const InstalledAppVersion(
            versionName: '1.4.0',
            versionCode: 5,
          ),
          checkResult: _sampleUpdateInfo(hasUpdate: false).copyWithVersions(
            currentVersion: '1.4.0',
            latestVersion: '1.4.0',
          ),
        );
        addTearDown(updateService.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: SettingsScreen(
              initialSettings: const AppSettings(),
              storageService: storage,
              downloaderService: downloader,
              updateService: updateService,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final buttonFinder = find.text('Verificar atualizações');
        await tester.scrollUntilVisible(
          buttonFinder,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(find.text('Atualizações do App'), findsOneWidget);
        expect(find.text('BaixaAi v1.4.0'), findsOneWidget);

        await tester.tap(buttonFinder);
        await tester.pumpAndSettle();

        expect(updateService.checkForUpdateCalls, 1);
        expect(updateService.lastForceParam, isTrue);
        expect(
          find.text('Você já está na versão mais recente (v1.4.0).'),
          findsOneWidget,
        );
        expect(find.text('Nova versão disponível'), findsNothing);
      },
    );

    testWidgets(
      'abre AppUpdateSheet sem botão Ignorar quando há atualização disponível',
      (tester) async {
        final storage = StorageService();
        final downloader = _FakeDownloaderClient();
        final updateService = _FakeAppUpdateService(
          checkResult: _sampleUpdateInfo(hasUpdate: true),
        );
        addTearDown(updateService.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark(),
            home: SettingsScreen(
              initialSettings: const AppSettings(),
              storageService: storage,
              downloaderService: downloader,
              updateService: updateService,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final buttonFinder = find.text('Verificar atualizações');
        await tester.scrollUntilVisible(
          buttonFinder,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        await tester.tap(buttonFinder);
        await tester.pumpAndSettle();

        expect(updateService.checkForUpdateCalls, 1);
        expect(updateService.lastForceParam, isTrue);
        expect(find.text('Nova versão disponível'), findsOneWidget);
        expect(find.text('v1.3.0 → v1.4.0'), findsOneWidget);
        expect(find.text('Ignorar esta versão'), findsNothing);
      },
    );

    testWidgets(
      'exibe SnackBar amigável quando falha a conexão ao verificar atualizações',
      (tester) async {
        final storage = StorageService();
        final downloader = _FakeDownloaderClient();
        final updateService = _FakeAppUpdateService(
          checkError: Exception('Sem internet'),
        );
        addTearDown(updateService.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: SettingsScreen(
              initialSettings: const AppSettings(),
              storageService: storage,
              downloaderService: downloader,
              updateService: updateService,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final buttonFinder = find.text('Verificar atualizações');
        await tester.scrollUntilVisible(
          buttonFinder,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        await tester.tap(buttonFinder);
        await tester.pumpAndSettle();

        expect(
          find.text(
            'Não foi possível verificar atualizações agora. Verifique sua conexão.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'oculta v0.0.0 quando versão instalada é fallback sem canal nativo',
      (tester) async {
        final storage = StorageService();
        final downloader = _FakeDownloaderClient();
        final updateService = _FakeAppUpdateService(
          installedVersion: const InstalledAppVersion(
            versionName: '0.0.0',
            versionCode: 0,
          ),
        );
        addTearDown(updateService.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: SettingsScreen(
              initialSettings: const AppSettings(),
              storageService: storage,
              downloaderService: downloader,
              updateService: updateService,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final buttonFinder = find.text('Verificar atualizações');
        await tester.scrollUntilVisible(
          buttonFinder,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(find.text('BaixaAi'), findsOneWidget);
        expect(find.textContaining('v0.0.0'), findsNothing);
      },
    );
  });

  group('HomeScreen — checagem silenciosa de atualização', () {
    testWidgets(
      'não verifica atualização enquanto SpotlightTutorial está aberto',
      (tester) async {
        final storage = StorageService();
        await storage.saveSettings(const AppSettings(hasSeenTutorial: false));
        final downloader = _FakeDownloaderClient();
        final updateService = _FakeAppUpdateService(
          checkResult: _sampleUpdateInfo(hasUpdate: true),
        );
        addTearDown(updateService.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: HomeScreen(
              storageService: storage,
              downloaderService: downloader,
              updateService: updateService,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(updateService.checkForUpdateCalls, 0);
        expect(find.text('Nova versão disponível'), findsNothing);
      },
    );

    testWidgets(
      'abre sheet com Ignorar esta versão após primeiro frame quando tutorial já foi visto',
      (tester) async {
        final storage = StorageService();
        await storage.saveSettings(const AppSettings(hasSeenTutorial: true));
        final downloader = _FakeDownloaderClient();
        final updateService = _FakeAppUpdateService(
          checkResult: _sampleUpdateInfo(hasUpdate: true),
        );
        addTearDown(updateService.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: HomeScreen(
              storageService: storage,
              downloaderService: downloader,
              updateService: updateService,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(updateService.checkForUpdateCalls, 1);
        expect(updateService.lastForceParam, isFalse);
        expect(find.text('Nova versão disponível'), findsOneWidget);
        expect(find.text('Ignorar esta versão'), findsOneWidget);
      },
    );
  });

  group('HomeScreen — rodapé de versão e checagem manual', () {
    testWidgets(
      'exibe versão instalada no rodapé e mostra SnackBar quando já está atualizado',
      (tester) async {
        final storage = StorageService();
        await storage.saveSettings(const AppSettings(hasSeenTutorial: true));
        final downloader = _FakeDownloaderClient();
        final updateService = _FakeAppUpdateService(
          installedVersion: const InstalledAppVersion(
            versionName: '1.4.1',
            versionCode: 6,
          ),
          checkResult: _sampleUpdateInfo(hasUpdate: false).copyWithVersions(
            currentVersion: '1.4.1',
            latestVersion: '1.4.1',
          ),
        );
        addTearDown(updateService.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: HomeScreen(
              storageService: storage,
              downloaderService: downloader,
              updateService: updateService,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final footerFinder = find.byKey(const Key('home_version_footer'));
        await tester.scrollUntilVisible(
          footerFinder,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(footerFinder, findsOneWidget);
        expect(find.text('BaixaAi v1.4.1'), findsOneWidget);

        final callsBeforeTap = updateService.checkForUpdateCalls;
        await tester.tap(footerFinder);
        await tester.pumpAndSettle();

        expect(updateService.checkForUpdateCalls, callsBeforeTap + 1);
        expect(updateService.lastForceParam, isTrue);
        expect(
          find.text('Você já está na versão mais recente (v1.4.1).'),
          findsOneWidget,
        );
        expect(find.text('Nova versão disponível'), findsNothing);
      },
    );

    testWidgets(
      'toque no rodapé abre AppUpdateSheet sem Ignorar quando há nova versão',
      (tester) async {
        final storage = StorageService();
        await storage.saveSettings(const AppSettings(hasSeenTutorial: true));
        final downloader = _FakeDownloaderClient();
        final updateService = _FakeAppUpdateService(
          installedVersion: const InstalledAppVersion(
            versionName: '1.3.0',
            versionCode: 4,
          ),
          checkResult: null,
        );
        addTearDown(updateService.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark(),
            home: HomeScreen(
              storageService: storage,
              downloaderService: downloader,
              updateService: updateService,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final footerFinder = find.byKey(const Key('home_version_footer'));
        await tester.scrollUntilVisible(
          footerFinder,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(find.text('BaixaAi v1.3.0'), findsOneWidget);

        updateService.checkResult = _sampleUpdateInfo(hasUpdate: true);
        await tester.tap(footerFinder);
        await tester.pumpAndSettle();

        expect(updateService.lastForceParam, isTrue);
        expect(find.text('Nova versão disponível'), findsOneWidget);
        expect(find.text('v1.3.0 → v1.4.0'), findsOneWidget);
        expect(find.text('Ignorar esta versão'), findsNothing);
      },
    );

    testWidgets(
      'toque no rodapé exibe SnackBar amigável em erro de rede e oculta fallback v0.0.0',
      (tester) async {
        final storage = StorageService();
        await storage.saveSettings(const AppSettings(hasSeenTutorial: true));
        final downloader = _FakeDownloaderClient();
        final updateService = _FakeAppUpdateService(
          installedVersion: const InstalledAppVersion(
            versionName: '0.0.0',
            versionCode: 0,
          ),
          checkError: Exception('Sem internet'),
        );
        addTearDown(updateService.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: HomeScreen(
              storageService: storage,
              downloaderService: downloader,
              updateService: updateService,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final footerFinder = find.byKey(const Key('home_version_footer'));
        await tester.scrollUntilVisible(
          footerFinder,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(find.text('BaixaAi'), findsOneWidget);
        expect(find.textContaining('v0.0.0'), findsNothing);

        await tester.tap(footerFinder);
        await tester.pumpAndSettle();

        expect(
          find.text(
            'Não foi possível verificar atualizações agora. Verifique sua conexão.',
          ),
          findsOneWidget,
        );
      },
    );
  });
}

extension on AppUpdateInfo {
  AppUpdateInfo copyWithVersions({
    required String currentVersion,
    required String latestVersion,
  }) {
    return AppUpdateInfo(
      currentVersion: currentVersion,
      latestVersion: latestVersion,
      tagName: 'v$latestVersion',
      downloadUrl: downloadUrl,
      apkSizeBytes: apkSizeBytes,
      releaseNotes: releaseNotes,
      publishedAt: publishedAt,
      hasUpdate: hasUpdate,
    );
  }
}
