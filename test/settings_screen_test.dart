import 'dart:async';

import 'package:baixa_ai/main.dart';
import 'package:baixa_ai/models/app_settings.dart';
import 'package:baixa_ai/models/download_item.dart';
import 'package:baixa_ai/screens/settings_screen.dart';
import 'package:baixa_ai/services/downloader_service.dart';
import 'package:baixa_ai/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeDownloaderClient implements DownloaderClient {
  final _controller = StreamController<DownloadProgressEvent>.broadcast();

  bool overlayPermission = true;
  int startBubbleCalls = 0;
  int stopBubbleCalls = 0;
  int updateYtdlpCalls = 0;
  int clearCacheCalls = 0;
  TempCacheStats cacheStats = const TempCacheStats(
    fileCount: 2,
    totalBytes: 2048 * 1024,
  );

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
  Future<String> updateYtdlp() async {
    updateYtdlpCalls++;
    return 'DONE';
  }

  @override
  Future<String> ensureYtdlpUpdated() async => 'SKIPPED';

  @override
  Future<bool> hasOverlayPermission() async => overlayPermission;

  @override
  Future<bool> requestNotificationPermission() async => true;

  @override
  Future<bool> startFloatingBubble() async {
    startBubbleCalls++;
    return overlayPermission;
  }

  @override
  Future<void> stopFloatingBubble() async {
    stopBubbleCalls++;
  }

  @override
  Future<TempCacheStats> getTempCacheStats() async => cacheStats;

  @override
  Future<int> clearTempCache() async {
    clearCacheCalls++;
    final removed = cacheStats.fileCount;
    cacheStats = const TempCacheStats();
    return removed;
  }

  @override
  Future<int> cleanupExpiredTempCache() async => 0;

  @override
  Future<PromoteTempResult> promoteTempToGallery(String id) async {
    return PromoteTempResult(
      id: id,
      filePath: '/storage/emulated/0/Download/BaixaAi/$id.mp4',
    );
  }

  @override
  Future<bool> shareTempFile({
    required String filePath,
    String? title,
  }) async =>
      true;

  @override
  Future<VideoInfoPreview?> fetchVideoInfo(String url) async => null;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('SettingsScreen renderiza e persiste todas as opções do Pacote 1',
      (tester) async {
    final storage = StorageService();
    final fakeDownloader = _FakeDownloaderClient();
    AppSettings? latestSettings;

    await tester.pumpWidget(
      MaterialApp(
        home: SettingsScreen(
          initialSettings: const AppSettings(),
          storageService: storage,
          downloaderService: fakeDownloader,
          onSettingsChanged: (s) => latestSettings = s,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Configurações'), findsOneWidget);
    expect(find.text('Aparência'), findsOneWidget);
    expect(find.text('Claro (Padrão)'), findsOneWidget);
    expect(find.text('Escuro (Midnight Purple)'), findsOneWidget);
    expect(find.text('Sistema'), findsOneWidget);
    expect(find.text('Melhor'), findsOneWidget);
    expect(find.text('Até 1080p'), findsOneWidget);
    expect(find.text('Até 720p'), findsOneWidget);
    expect(find.text('Até 480p'), findsOneWidget);
    expect(find.text('Downloads/BaixaAi'), findsOneWidget);
    expect(find.text('Movies/BaixaAi'), findsOneWidget);

    await tester.tap(find.text('Escuro (Midnight Purple)'));
    await tester.pumpAndSettle();
    expect(latestSettings?.themeMode, AppThemeMode.dark);

    await tester.tap(find.text('Até 720p'));
    await tester.pumpAndSettle();
    expect(latestSettings?.defaultQuality, VideoQuality.p720);

    await tester.tap(find.text('Movies/BaixaAi'));
    await tester.pumpAndSettle();
    expect(latestSettings?.saveDirectoryMode, SaveDirectoryMode.movies);

    await tester.scrollUntilVisible(
      find.text('Acesso Rápido na tela'),
      200,
    );
    expect(find.text('Só para enviar (não salvar na galeria)'), findsOneWidget);
    expect(find.text('Acesso Rápido na tela'), findsOneWidget);
    expect(find.text('Download automático ao compartilhar'), findsOneWidget);
    expect(find.text('Detectar link copiado ao abrir o app'), findsOneWidget);

    await tester.tap(find.text('Só para enviar (não salvar na galeria)'));
    await tester.pumpAndSettle();
    expect(latestSettings?.defaultShareOnly, isTrue);

    await tester.tap(find.text('Acesso Rápido na tela'));
    await tester.pumpAndSettle();
    expect(fakeDownloader.startBubbleCalls, 1);
    expect(latestSettings?.floatingBubbleEnabled, isTrue);

    await tester.scrollUntilVisible(
      find.text('Limpar cache temporário agora'),
      200,
    );
    expect(find.text('Atualizar yt-dlp agora'), findsOneWidget);
    expect(find.textContaining('2.0 MB'), findsOneWidget);

    await tester.tap(find.text('Atualizar yt-dlp agora'));
    await tester.pumpAndSettle();
    expect(fakeDownloader.updateYtdlpCalls, 1);
    expect(await storage.loadLastYtdlpUpdate(), isNotNull);

    await tester.tap(find.text('Limpar cache temporário agora'));
    await tester.pumpAndSettle();
    expect(fakeDownloader.clearCacheCalls, 1);
    expect(find.textContaining('0 B'), findsOneWidget);

    final persisted = await storage.loadSettings(reload: true);
    expect(persisted.themeMode, AppThemeMode.dark);
    expect(persisted.defaultQuality, VideoQuality.p720);
    expect(persisted.saveDirectoryMode, SaveDirectoryMode.movies);
    expect(persisted.defaultShareOnly, isTrue);
    expect(persisted.floatingBubbleEnabled, isTrue);
  });

  testWidgets('HomeScreen abre SettingsScreen pelo ícone de ajustes',
      (tester) async {
    final storage = StorageService();
    await storage.saveSettings(const AppSettings(hasSeenTutorial: true));
    final fakeDownloader = _FakeDownloaderClient();
    await tester.pumpWidget(
      BaixaAiApp(
        storageService: storage,
        downloaderService: fakeDownloader,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Configurações'));
    await tester.pumpAndSettle();

    expect(find.text('Configurações'), findsOneWidget);
    expect(find.text('Aparência'), findsOneWidget);
  });
}
