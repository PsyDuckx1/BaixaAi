import 'dart:async';

import 'package:baixa_ai/models/app_settings.dart';
import 'package:baixa_ai/models/download_item.dart';
import 'package:baixa_ai/screens/home_screen.dart';
import 'package:baixa_ai/services/downloader_service.dart';
import 'package:baixa_ai/services/storage_service.dart';
import 'package:baixa_ai/theme/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Pacote4FakeDownloader implements DownloaderClient {
  final controller = StreamController<DownloadProgressEvent>.broadcast();
  final List<String> cancelledIds = [];
  final List<Map<String, dynamic>> startedDownloads = [];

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
  Future<void> cancelDownload(String id) async {
    cancelledIds.add(id);
  }

  @override
  Future<String> updateYtdlp() async => 'ALREADY_UP_TO_DATE';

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
      PromoteTempResult(id: id, filePath: '/storage/$id.mp4');

  @override
  Future<bool> shareTempFile({required String filePath, String? title}) async =>
      true;

  @override
  Future<VideoInfoPreview?> fetchVideoInfo(String url) async => null;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('AppTheme define tokens corretos de Modo Claro e Midnight Purple', () {
    final light = AppTheme.light();
    final dark = AppTheme.dark();

    expect(light.scaffoldBackgroundColor, const Color(0xFFF6F6FA));
    expect(light.cardTheme.color, const Color(0xFFFFFFFF));
    expect(light.colorScheme.primary, const Color(0xFF7C5CFF));
    expect(light.colorScheme.secondary, const Color(0xFF0D9488));

    expect(dark.scaffoldBackgroundColor, const Color(0xFF0D0A14));
    expect(dark.cardTheme.color, const Color(0xFF161122));
    expect(dark.colorScheme.primary, const Color(0xFF8A6EFF));
    expect(dark.colorScheme.secondary, const Color(0xFF2EE6D6));
    expect(
      dark.extension<AppThemeTokens>()?.elevated,
      const Color(0xFF1F1830),
    );
    expect(
      dark.extension<AppThemeTokens>()?.border,
      const Color(0xFF32284A),
    );
  });

  testWidgets('Tutorial Spotlight percorre 4 passos, salva estado e reabre pelo ?',
      (tester) async {
    final storage = StorageService();
    final downloader = _Pacote4FakeDownloader();
    addTearDown(downloader.controller.close);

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

    expect(find.byKey(const Key('spotlight_tutorial_overlay')), findsOneWidget);
    expect(find.text('Só para enviar'), findsOneWidget);
    expect(find.text('1 de 4'), findsOneWidget);

    await tester.tap(find.byKey(const Key('spotlight_next_button')));
    await tester.pumpAndSettle();
    expect(find.text('Acesso Rápido'), findsWidgets);
    expect(find.text('2 de 4'), findsOneWidget);

    await tester.tap(find.byKey(const Key('spotlight_next_button')));
    await tester.pumpAndSettle();
    expect(find.text('Todos & Temporários'), findsOneWidget);
    expect(find.text('3 de 4'), findsOneWidget);

    await tester.tap(find.byKey(const Key('spotlight_next_button')));
    await tester.pumpAndSettle();
    expect(find.text('Configurações & Temas'), findsOneWidget);
    expect(find.text('4 de 4'), findsOneWidget);
    expect(find.text('Concluir'), findsOneWidget);

    await tester.tap(find.byKey(const Key('spotlight_next_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('spotlight_tutorial_overlay')), findsNothing);

    final saved = await storage.loadSettings();
    expect(saved.hasSeenTutorial, isTrue);

    // Reabrir pelo botão ?
    await tester.tap(find.byKey(const Key('tutorial_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('spotlight_tutorial_overlay')), findsOneWidget);
  });

  testWidgets('Controles ocultam qualidade no Áudio e chip Só para enviar funciona',
      (tester) async {
    final storage = StorageService();
    await storage.saveSettings(const AppSettings(hasSeenTutorial: true));
    final downloader = _Pacote4FakeDownloader();
    addTearDown(downloader.controller.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: HomeScreen(
          storageService: storage,
          downloaderService: downloader,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('quality_pill_selector')), findsOneWidget);

    // Alterna para Áudio -> pílula de qualidade some
    await tester.tap(find.text('Áudio'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quality_pill_selector')), findsNothing);

    // Volta para Vídeo -> pílula volta
    await tester.tap(find.text('Vídeo'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quality_pill_selector')), findsOneWidget);

    // Ativa chip Só para enviar
    await tester.tap(find.byKey(const Key('share_only_pill')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('url_input_field')),
      'https://www.instagram.com/reel/abc123/',
    );
    await tester.tap(find.text('Baixar'));
    await tester.pump(const Duration(milliseconds: 100));

    expect(downloader.startedDownloads.length, 1);
    expect(downloader.startedDownloads.first['shareOnly'], isTrue);
  });

  testWidgets('Busca, filtros, badge temporário e botão Cancelar no histórico',
      (tester) async {
    final storage = StorageService();
    await storage.saveSettings(const AppSettings(hasSeenTutorial: true));
    await storage.saveDownloads([
      DownloadItem(
        id: 'dl-active',
        url: 'https://www.instagram.com/reel/active1/',
        title: 'Reel em Andamento',
        platform: 'Instagram',
        format: MediaFormat.mp4,
        status: DownloadStatus.downloading,
        progress: 0.45,
        createdAt: DateTime.now(),
        qualityLabel: '720p',
        durationSeconds: 75,
      ),
      DownloadItem(
        id: 'dl-temp',
        url: 'https://www.tiktok.com/@u/video/2',
        title: 'Clipe Temporário',
        platform: 'TikTok',
        format: MediaFormat.mp4,
        status: DownloadStatus.completed,
        progress: 1.0,
        filePath: '/cache/shared_temp/dl-temp/v.mp4',
        createdAt: DateTime.now(),
        shareOnly: true,
        expiresAt: DateTime.now().add(const Duration(minutes: 42)),
        qualityLabel: 'Melhor',
      ),
    ]);
    final downloader = _Pacote4FakeDownloader();
    addTearDown(downloader.controller.close);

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

    final mainScrollable = find.byWidgetPredicate(
      (widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down,
    );

    await tester.scrollUntilVisible(
      find.text('720p'),
      200,
      scrollable: mainScrollable,
    );
    await tester.pumpAndSettle();
    expect(find.text('720p'), findsOneWidget);
    expect(find.text('1:15'), findsOneWidget);

    // Botão Cancelar chama cancelDownload(id)
    await tester.scrollUntilVisible(
      find.byKey(const Key('cancel_download_dl-active')),
      200,
      scrollable: mainScrollable,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cancel_download_dl-active')));
    await tester.pumpAndSettle();
    expect(downloader.cancelledIds, ['dl-active']);

    // Rola até o item temporário e verifica badge
    await tester.scrollUntilVisible(
      find.textContaining('Temporário • expira em'),
      200,
      scrollable: mainScrollable,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Temporário • expira em'), findsOneWidget);

    // Volta ao topo para testar filtros e busca
    await tester.scrollUntilVisible(
      find.widgetWithText(ChoiceChip, 'Só enviar'),
      -200,
      scrollable: mainScrollable,
    );
    await tester.pumpAndSettle();

    // Filtro "Só enviar" mostra apenas o item shareOnly
    await tester.tap(find.widgetWithText(ChoiceChip, 'Só enviar'));
    await tester.pumpAndSettle();
    expect(find.text('Clipe Temporário'), findsOneWidget);
    expect(find.text('Reel em Andamento'), findsNothing);

    // Volta para Todos e usa busca
    await tester.scrollUntilVisible(
      find.widgetWithText(ChoiceChip, 'Todos'),
      -200,
      scrollable: mainScrollable,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Todos'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('history_search_field')),
      -200,
      scrollable: mainScrollable,
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('history_search_field')),
      'Andamento',
    );
    await tester.pumpAndSettle();
    expect(find.text('Reel em Andamento'), findsOneWidget);
    expect(find.text('Clipe Temporário'), findsNothing);
  });

  testWidgets('Banner discreto de clipboard detecta link válido e cola ao tocar',
      (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') {
        return <String, dynamic>{
          'text': 'https://www.youtube.com/watch?v=dQw4w9WgXcQ&si=tracking',
        };
      }
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    final storage = StorageService();
    await storage.saveSettings(
      const AppSettings(hasSeenTutorial: true, clipboardAutoDetect: true),
    );
    final downloader = _Pacote4FakeDownloader();
    addTearDown(downloader.controller.close);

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

    expect(find.byKey(const Key('clipboard_banner')), findsOneWidget);
    expect(
      find.text('Link do YouTube detectado — Colar?'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('clipboard_banner_paste')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('clipboard_banner')), findsNothing);
    expect(
      find.text('https://www.youtube.com/watch?v=dQw4w9WgXcQ'),
      findsOneWidget,
    );
  });
}
