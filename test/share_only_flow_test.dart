import 'dart:async';

import 'package:baixa_ai/models/app_settings.dart';
import 'package:baixa_ai/models/download_item.dart';
import 'package:baixa_ai/screens/home_screen.dart';
import 'package:baixa_ai/services/downloader_service.dart';
import 'package:baixa_ai/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ShareOnlyFakeDownloader implements DownloaderClient {
  final controller = StreamController<DownloadProgressEvent>.broadcast();

  final List<String> sharedPaths = [];
  final List<String?> sharedTitles = [];
  final List<String> promotedIds = [];
  int cleanupCalls = 0;

  @override
  Stream<DownloadProgressEvent> get progressStream => controller.stream;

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
  Future<int> cleanupExpiredTempCache() async {
    cleanupCalls++;
    return 0;
  }

  @override
  Future<PromoteTempResult> promoteTempToGallery(String id) async {
    promotedIds.add(id);
    return PromoteTempResult(
      id: id,
      filePath: '/storage/emulated/0/Download/BaixaAi/$id.mp4',
    );
  }

  @override
  Future<bool> shareTempFile({
    required String filePath,
    String? title,
  }) async {
    sharedPaths.add(filePath);
    sharedTitles.add(title);
    return true;
  }

  @override
  Future<VideoInfoPreview?> fetchVideoInfo(String url) async => null;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
      'HomeScreen abre Share Sheet automaticamente ao concluir shareOnly e permite salvar na galeria',
      (tester) async {
    final storage = StorageService();
    await storage.saveSettings(
      const AppSettings(defaultShareOnly: true, hasSeenTutorial: true),
    );
    final downloader = _ShareOnlyFakeDownloader();
    addTearDown(downloader.controller.close);

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          storageService: storage,
          downloaderService: downloader,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(downloader.cleanupCalls, 1);

    final expiresAt = DateTime.now().add(const Duration(hours: 1));
    downloader.controller.add(
      DownloadProgressEvent(
        id: 'temp-1',
        url: 'https://www.instagram.com/reel/temp1/',
        platform: 'Instagram',
        format: MediaFormat.mp4,
        status: DownloadStatus.completed,
        progress: 1.0,
        title: 'Reel Temporário',
        filePath: '/cache/shared_temp/temp-1/reel.mp4',
        shareOnly: true,
        expiresAt: expiresAt,
      ),
    );
    await tester.pumpAndSettle();

    expect(downloader.sharedPaths, ['/cache/shared_temp/temp-1/reel.mp4']);
    expect(downloader.sharedTitles, [null]);
    await tester.ensureVisible(find.text('Salvar na Galeria'));
    await tester.pumpAndSettle();
    expect(find.text('Salvar na Galeria'), findsOneWidget);

    await tester.tap(find.text('Salvar na Galeria'));
    await tester.pumpAndSettle();

    expect(downloader.promotedIds, ['temp-1']);
    expect(find.text('Salvar na Galeria'), findsNothing);
    expect(find.text('Abrir'), findsOneWidget);

    final persisted = await storage.loadDownloads();
    expect(persisted.length, 1);
    expect(persisted.first.shareOnly, isFalse);
    expect(persisted.first.expiresAt, isNull);
    expect(
      persisted.first.filePath,
      '/storage/emulated/0/Download/BaixaAi/temp-1.mp4',
    );
  });

  testWidgets('DownloadItemCard indica expiração para arquivo shareOnly vencido',
      (tester) async {
    final storage = StorageService();
    await storage.saveSettings(const AppSettings(hasSeenTutorial: true));
    await storage.saveDownloads([
      DownloadItem(
        id: 'expired-1',
        url: 'https://www.tiktok.com/@u/video/9',
        title: 'Vídeo Expirado',
        platform: 'TikTok',
        format: MediaFormat.mp4,
        status: DownloadStatus.completed,
        progress: 1.0,
        filePath: null,
        createdAt: DateTime.now().subtract(const Duration(hours: 2)),
        shareOnly: true,
        expiresAt: DateTime.now().subtract(const Duration(hours: 1)),
      ),
    ]);
    final downloader = _ShareOnlyFakeDownloader();
    addTearDown(downloader.controller.close);

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          storageService: storage,
          downloaderService: downloader,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Arquivo temporário expirado (1h).'), findsOneWidget);
    expect(find.text('Salvar na Galeria'), findsNothing);
  });
}
