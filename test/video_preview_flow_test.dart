import 'dart:async';

import 'package:baixa_ai/models/app_settings.dart';
import 'package:baixa_ai/models/download_item.dart';
import 'package:baixa_ai/screens/home_screen.dart';
import 'package:baixa_ai/services/downloader_service.dart';
import 'package:baixa_ai/services/storage_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _PreviewFakeDownloader implements DownloaderClient {
  final StreamController<DownloadProgressEvent> controller =
      StreamController<DownloadProgressEvent>.broadcast();

  Completer<VideoInfoPreview?>? pendingInfoCompleter;
  VideoInfoPreview? nextPreview;
  final List<String> fetchedUrls = <String>[];
  final List<Map<String, dynamic>> startedDownloads = <Map<String, dynamic>>[];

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
  }) async {
    startedDownloads.add({
      'id': id,
      'url': url,
      'format': format,
      'platform': platform,
      'shareOnly': shareOnly,
      'maxHeight': maxHeight,
    });
  }

  @override
  Future<void> cancelDownload(String id) async {}

  @override
  Future<String> updateYtdlp() async => 'ALREADY_UP_TO_DATE';

  @override
  Future<String> ensureYtdlpUpdated() async => 'SKIPPED';

  @override
  Future<bool> hasOverlayPermission() async => false;

  @override
  Future<bool> requestNotificationPermission() async => true;

  @override
  Future<bool> startFloatingBubble() async => false;

  @override
  Future<void> stopFloatingBubble() async {}

  @override
  Future<TempCacheStats> getTempCacheStats() async => const TempCacheStats();

  @override
  Future<int> clearTempCache() async => 0;

  @override
  Future<int> cleanupExpiredTempCache() async => 0;

  @override
  Future<PromoteTempResult> promoteTempToGallery(String id) async {
    return PromoteTempResult(id: id, filePath: '/tmp/$id.mp4');
  }

  @override
  Future<bool> shareTempFile({
    required String filePath,
    String? title,
  }) async =>
      true;

  @override
  Future<VideoInfoPreview?> fetchVideoInfo(String url) {
    fetchedUrls.add(url);
    final completer = pendingInfoCompleter;
    if (completer != null) {
      return completer.future;
    }
    return Future<VideoInfoPreview?>.value(nextPreview);
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
      'HomeScreen permite baixar imediatamente em Melhor sem esperar fetchVideoInfo',
      (tester) async {
    final storage = StorageService();
    await storage.saveSettings(const AppSettings(hasSeenTutorial: true));
    final downloader = _PreviewFakeDownloader()
      ..pendingInfoCompleter = Completer<VideoInfoPreview?>();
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

    await tester.enterText(
      find.byType(TextField),
      'https://www.tiktok.com/@user/video/12345?is_from_webapp=1',
    );
    await tester.pump(const Duration(milliseconds: 350));

    expect(downloader.fetchedUrls, ['https://www.tiktok.com/@user/video/12345']);
    expect(find.text('Buscando prévia e resoluções...'), findsOneWidget);

    await tester.tap(find.text('Baixar'));
    await tester.pump(const Duration(milliseconds: 100));

    expect(downloader.startedDownloads.length, 1);
    expect(downloader.startedDownloads.first['maxHeight'], isNull);
    expect(
      downloader.startedDownloads.first['url'],
      'https://www.tiktok.com/@user/video/12345',
    );
  });

  testWidgets(
      'HomeScreen exibe mini-card de preview e lista apenas resoluções reais na pílula',
      (tester) async {
    final storage = StorageService();
    await storage.saveSettings(const AppSettings(hasSeenTutorial: true));
    final downloader = _PreviewFakeDownloader()
      ..nextPreview = const VideoInfoPreview(
        title: 'Clipe Vertical 576p',
        durationSeconds: 42,
        resolutions: [
          VideoResolutionOption(height: 576, estimatedBytes: 4404019),
          VideoResolutionOption(height: 480, estimatedBytes: 2936012),
          VideoResolutionOption(height: 360, estimatedBytes: 1572864),
        ],
      );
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

    await tester.enterText(
      find.byType(TextField),
      'https://www.instagram.com/reel/xyz999/?igsh=abc',
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('video_preview_card')), findsOneWidget);
    expect(find.text('Clipe Vertical 576p'), findsOneWidget);
    expect(find.text('0:42'), findsOneWidget);
    expect(find.text('Melhor (576p)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('quality_pill_selector')));
    await tester.pumpAndSettle();

    expect(find.text('Melhor (576p) • 4.2 MB'), findsOneWidget);
    expect(find.text('480p • 2.8 MB'), findsOneWidget);
    expect(find.text('360p • 1.5 MB'), findsOneWidget);
    expect(find.textContaining('1080p'), findsNothing);
    expect(find.textContaining('720p'), findsNothing);

    await tester.tap(find.text('480p • 2.8 MB'));
    await tester.pumpAndSettle();

    expect(find.text('480p'), findsOneWidget);

    await tester.tap(find.text('Baixar'));
    await tester.pump(const Duration(milliseconds: 100));

    expect(downloader.startedDownloads.length, 1);
    expect(downloader.startedDownloads.first['maxHeight'], 480);
  });
}
