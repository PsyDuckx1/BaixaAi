import 'package:baixa_ai/models/app_settings.dart';
import 'package:baixa_ai/screens/settings_screen.dart';
import 'package:baixa_ai/services/downloader_service.dart';
import 'package:baixa_ai/services/storage_service.dart';
import 'package:baixa_ai/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeOverlayDownloaderService extends DownloaderService {
  bool overlayPermission = false;
  int startCalls = 0;
  int stopCalls = 0;

  @override
  Future<bool> hasOverlayPermission() async => overlayPermission;

  @override
  Future<bool> startFloatingBubble() async {
    startCalls++;
    return overlayPermission;
  }

  @override
  Future<bool> stopFloatingBubble() async {
    stopCalls++;
    return true;
  }

  @override
  Future<TempCacheStats> getTempCacheStats() async => const TempCacheStats();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'Prompt amigável de Acesso Rápido respeita recusa (Agora não) sem insistir',
    (tester) async {
      final storage = StorageService();
      final downloader = _FakeOverlayDownloaderService()
        ..overlayPermission = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: SettingsScreen(
            initialSettings: const AppSettings(),
            storageService: storage,
            downloaderService: downloader,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final quickAccessTile = find.text('Acesso Rápido na tela');
      await tester.scrollUntilVisible(quickAccessTile, 300);
      await tester.ensureVisible(quickAccessTile);
      await tester.pumpAndSettle();
      await tester.tap(quickAccessTile);
      await tester.pumpAndSettle();

      expect(find.text('Ativar Acesso Rápido'), findsOneWidget);
      expect(
        find.text('Procure BaixaAi na lista e ative "Sobrepor a outros apps".'),
        findsOneWidget,
      );
      expect(find.text('Agora não'), findsOneWidget);
      expect(find.text('Permitir'), findsOneWidget);

      await tester.tap(find.text('Agora não'));
      await tester.pumpAndSettle();

      expect(downloader.startCalls, 0);
      final saved = await storage.loadSettings();
      expect(saved.floatingBubbleEnabled, isFalse);
    },
  );

  testWidgets(
    'Prompt amigável ativa Acesso Rápido automaticamente ao retornar com permissão',
    (tester) async {
      final storage = StorageService();
      final downloader = _FakeOverlayDownloaderService()
        ..overlayPermission = false;
      AppSettings? latestSettings;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: SettingsScreen(
            initialSettings: const AppSettings(),
            storageService: storage,
            downloaderService: downloader,
            onSettingsChanged: (s) => latestSettings = s,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final quickAccessTile = find.text('Acesso Rápido na tela');
      await tester.scrollUntilVisible(quickAccessTile, 300);
      await tester.ensureVisible(quickAccessTile);
      await tester.pumpAndSettle();
      await tester.tap(quickAccessTile);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Permitir'));
      await tester.pumpAndSettle();

      // Chamou startFloatingBubble uma vez para abrir as configurações do sistema
      expect(downloader.startCalls, 1);

      // Usuário concedeu permissão nas configurações e voltou para o app
      downloader.overlayPermission = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(downloader.startCalls, 2);
      expect(latestSettings?.floatingBubbleEnabled, isTrue);
      final saved = await storage.loadSettings();
      expect(saved.floatingBubbleEnabled, isTrue);
    },
  );
}
