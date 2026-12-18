import 'dart:async';

import 'package:baixa_ai/models/app_settings.dart';
import 'package:baixa_ai/models/download_item.dart';
import 'package:baixa_ai/screens/home_screen.dart';
import 'package:baixa_ai/screens/settings_screen.dart';
import 'package:baixa_ai/services/downloader_service.dart';
import 'package:baixa_ai/services/storage_service.dart';
import 'package:baixa_ai/theme/app_theme.dart';
import 'package:baixa_ai/widgets/quick_access_permission_sheet.dart';
import 'package:baixa_ai/widgets/spotlight_tutorial.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubDownloaderClient implements DownloaderClient {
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

  Future<void> dispose() => _controller.close();
}

void main() {
  const navBarPadding = EdgeInsets.only(top: 24, bottom: 48);

  testWidgets('HomeScreen soma padding.bottom ao ListView', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    await storage.saveSettings(const AppSettings(hasSeenTutorial: true));
    final downloader = _StubDownloaderClient();
    addTearDown(downloader.dispose);

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(390, 844),
          padding: navBarPadding,
        ),
        child: MaterialApp(
          theme: AppTheme.light(),
          home: HomeScreen(
            downloaderService: downloader,
            storageService: storage,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final listView = tester.widget<ListView>(find.byType(ListView));
    expect(listView.padding, const EdgeInsets.fromLTRB(16, 8, 16, 24 + 48));

    final footerFinder = find.byKey(const Key('home_version_footer'));
    await tester.scrollUntilVisible(
      footerFinder,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(footerFinder, findsOneWidget);
  });

  testWidgets('SettingsScreen soma padding.bottom ao ListView', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final downloader = _StubDownloaderClient();
    addTearDown(downloader.dispose);

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(390, 844),
          padding: navBarPadding,
        ),
        child: MaterialApp(
          theme: AppTheme.light(),
          home: SettingsScreen(
            initialSettings: const AppSettings(),
            downloaderService: downloader,
            storageService: StorageService(),
            onSettingsChanged: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final listView = tester.widget<ListView>(find.byType(ListView));
    expect(listView.padding, const EdgeInsets.fromLTRB(16, 8, 16, 28 + 48));
  });

  testWidgets(
      'QuickAccessPermissionSheet mantém botões acima da barra de navegação',
      (tester) async {
    const screenSize = Size(390, 844);
    tester.view.physicalSize = screenSize;
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 48);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.view.resetPadding();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => showQuickAccessPermissionSheet(context),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();

    final allowButtonRect = tester.getRect(find.text('Permitir'));
    expect(allowButtonRect.bottom, lessThanOrEqualTo(screenSize.height - 48));
  });

  testWidgets(
      'SpotlightTutorialOverlay respeita padding.top e padding.bottom sem sobrepor nav bar',
      (tester) async {
    const screenSize = Size(360, 640);
    final targetKey = GlobalKey();

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: screenSize,
          padding: EdgeInsets.only(top: 32, bottom: 48),
        ),
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Stack(
            children: [
              Scaffold(
                body: Align(
                  alignment: Alignment.center,
                  child: SizedBox(
                    key: targetKey,
                    width: 120,
                    height: 44,
                  ),
                ),
              ),
              SpotlightTutorialOverlay(
                steps: [
                  SpotlightStep(
                    targetKey: targetKey,
                    title: 'Passo de teste',
                    description:
                        'Descrição longa para validar que o card explicativo nunca invade a barra de navegação inferior nem a status bar.',
                    icon: Icons.bolt_rounded,
                  ),
                ],
                onFinish: () {},
                onSkip: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final cardRect =
        tester.getRect(find.byKey(const Key('spotlight_tooltip_card')));
    expect(cardRect.top, greaterThanOrEqualTo(32 + 16));
    expect(cardRect.bottom, lessThanOrEqualTo(screenSize.height - 48 - 16));
  });
}
