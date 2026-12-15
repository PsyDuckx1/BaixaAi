import 'dart:async';

import 'package:baixa_ai/models/app_settings.dart';
import 'package:baixa_ai/models/media_format.dart';
import 'package:baixa_ai/screens/home_screen.dart';
import 'package:baixa_ai/services/downloader_service.dart';
import 'package:baixa_ai/services/storage_service.dart';
import 'package:baixa_ai/theme/app_theme.dart';
import 'package:baixa_ai/widgets/spotlight_tutorial.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TrackingDownloaderClient implements DownloaderClient {
  final StreamController<DownloadProgressEvent> _controller =
      StreamController<DownloadProgressEvent>.broadcast();

  int notificationPermissionRequests = 0;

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
  Future<String> updateYtdlp() async => 'UP_TO_DATE';

  @override
  Future<String> ensureYtdlpUpdated() async => 'SKIPPED';

  @override
  Future<bool> hasOverlayPermission() async => false;

  @override
  Future<bool> requestNotificationPermission() async {
    notificationPermissionRequests++;
    return true;
  }

  @override
  Future<bool> startFloatingBubble() async => false;

  @override
  Future<void> stopFloatingBubble() async {}

  @override
  Future<TempCacheStats> getTempCacheStats() async =>
      const TempCacheStats(fileCount: 0, totalBytes: 0);

  @override
  Future<int> clearTempCache() async => 0;

  @override
  Future<int> cleanupExpiredTempCache() async => 0;

  @override
  Future<PromoteTempResult> promoteTempToGallery(String id) async =>
      PromoteTempResult(id: id, filePath: '');

  @override
  Future<bool> shareTempFile({
    required String filePath,
    String? title,
  }) async =>
      true;

  @override
  Future<VideoInfoPreview?> fetchVideoInfo(String url) async => null;

  void dispose() {
    _controller.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const methodChannel = MethodChannel(DownloaderService.methodChannelName);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(methodChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  test('DownloaderService.requestNotificationPermission chama canal nativo',
      () async {
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(methodChannel, (call) async {
      calls.add(call.method);
      if (call.method == 'requestNotificationPermission') return true;
      return null;
    });

    final service = DownloaderService();
    final granted = await service.requestNotificationPermission();

    expect(granted, isTrue);
    expect(calls, contains('requestNotificationPermission'));
  });

  testWidgets(
      'SpotlightTutorialOverlay re-mede destaque quando layout desloca ou app retoma foco',
      (tester) async {
    final targetKey = GlobalKey();
    double topOffset = 80;
    late StateSetter setHostState;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: StatefulBuilder(
          builder: (context, setState) {
            setHostState = setState;
            return Stack(
              children: [
                Scaffold(
                  body: Column(
                    children: [
                      SizedBox(height: topOffset),
                      Container(
                        key: targetKey,
                        width: 160,
                        height: 44,
                        color: Colors.purple,
                      ),
                    ],
                  ),
                ),
                SpotlightTutorialOverlay(
                  steps: [
                    SpotlightStep(
                      targetKey: targetKey,
                      title: 'Passo 1',
                      description: 'Teste de alinhamento',
                      icon: Icons.send_rounded,
                    ),
                  ],
                  onFinish: () {},
                  onSkip: () {},
                ),
              ],
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    final initialTarget = tester.getRect(find.byKey(targetKey));
    final initialCutout =
        tester.getRect(find.byKey(const Key('spotlight_cutout_border')));
    expect(initialCutout.center.dy, closeTo(initialTarget.center.dy, 1.0));

    // Simula deslocamento vertical (ex: fechamento de diálogo / mudança de insets).
    setHostState(() {
      topOffset = 180;
    });
    await tester.pumpAndSettle();

    final shiftedTarget = tester.getRect(find.byKey(targetKey));
    final shiftedCutout =
        tester.getRect(find.byKey(const Key('spotlight_cutout_border')));
    expect(shiftedTarget.top, greaterThan(initialTarget.top + 80));
    expect(shiftedCutout.center.dy, closeTo(shiftedTarget.center.dy, 1.0));

    // Simula retorno do ciclo de vida (resumed) após diálogo do sistema.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    final resumedCutout =
        tester.getRect(find.byKey(const Key('spotlight_cutout_border')));
    expect(resumedCutout.center.dy, closeTo(shiftedTarget.center.dy, 1.0));
  });

  testWidgets(
      'Primeiro acesso adia permissão de notificações e banner do clipboard até encerrar tutorial',
      (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') {
        return <String, dynamic>{
          'text': 'https://www.instagram.com/reel/ABC12345/?igsh=test',
        };
      }
      return null;
    });

    final storage = StorageService();
    final downloader = _TrackingDownloaderClient();
    addTearDown(downloader.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: HomeScreen(
          storageService: storage,
          downloaderService: downloader,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Durante o tutorial inicial: sem pedido de permissão e sem banner de clipboard.
    expect(find.byKey(const Key('spotlight_tutorial_overlay')), findsOneWidget);
    expect(downloader.notificationPermissionRequests, 0);
    expect(find.byKey(const Key('clipboard_banner')), findsNothing);

    // Passo 1 destaca precisamente o chip "Só para enviar".
    final chipRect = tester.getRect(
      find.text('Só para enviar (não salvar na galeria)'),
    );
    final cutoutRect =
        tester.getRect(find.byKey(const Key('spotlight_cutout_border')));
    expect(cutoutRect.top, lessThanOrEqualTo(chipRect.top));
    expect(cutoutRect.bottom, greaterThanOrEqualTo(chipRect.bottom));

    // Ao pular o tutorial, solicita permissão uma vez e libera o banner do clipboard.
    await tester.tap(find.byKey(const Key('spotlight_skip_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('spotlight_tutorial_overlay')), findsNothing);
    expect(downloader.notificationPermissionRequests, 1);
    expect(find.byKey(const Key('clipboard_banner')), findsOneWidget);

    // Reabrir e encerrar o tutorial na mesma sessão não repete o pedido de permissão.
    await tester.tap(find.byKey(const Key('tutorial_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('spotlight_skip_button')));
    await tester.pumpAndSettle();
    expect(downloader.notificationPermissionRequests, 1);
  });

  testWidgets(
      'Acesso subsequente com tutorial já visto solicita permissão ao carregar',
      (tester) async {
    final storage = StorageService();
    await storage.saveSettings(const AppSettings(hasSeenTutorial: true));
    final downloader = _TrackingDownloaderClient();
    addTearDown(downloader.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: HomeScreen(
          storageService: storage,
          downloaderService: downloader,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('spotlight_tutorial_overlay')), findsNothing);
    expect(downloader.notificationPermissionRequests, 1);
  });
}
