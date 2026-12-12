import 'package:baixa_ai/main.dart';
import 'package:baixa_ai/models/app_settings.dart';
import 'package:baixa_ai/theme/app_theme.dart';
import 'package:baixa_ai/widgets/brand_logo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('BrandLogo usa cores oficiais no Modo Claro e no Midnight Purple', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(body: Center(child: BrandLogo(size: 64))),
      ),
    );

    final lightContainer = tester.widget<Container>(
      find.descendant(
        of: find.byType(BrandLogo),
        matching: find.byType(Container),
      ),
    );
    final lightDecoration = lightContainer.decoration! as BoxDecoration;
    expect(lightDecoration.color, const Color(0xFFEFEAFF));
    expect(AppThemeTokens.light.logoGradientStart, const Color(0xFF7C5CFF));
    expect(AppThemeTokens.light.logoGradientMid, const Color(0xFF5B3BE8));
    expect(AppThemeTokens.light.logoGradientEnd, const Color(0xFF0D9488));

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: const Scaffold(body: Center(child: BrandLogo(size: 64))),
      ),
    );
    await tester.pumpAndSettle();

    final darkContainer = tester.widget<Container>(
      find.descendant(
        of: find.byType(BrandLogo),
        matching: find.byType(Container),
      ),
    );
    final darkDecoration = darkContainer.decoration! as BoxDecoration;
    expect(darkDecoration.color, const Color(0xFF1A132B));
    expect(AppThemeTokens.dark.logoGradientStart, const Color(0xFF8A6EFF));
    expect(AppThemeTokens.dark.logoGradientMid, const Color(0xFF7C5CFF));
    expect(AppThemeTokens.dark.logoGradientEnd, const Color(0xFF2EE6D6));
  });

  testWidgets(
    'SplashScreen inicia no Modo Claro (#F6F6FA) sem flash e revela HomeScreen',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'baixa_ai_settings_v1': '{"themeMode":"light","hasSeenTutorial":true}',
      });

      await tester.pumpWidget(
        const BaixaAiApp(
          initialThemeMode: AppThemeMode.light,
          splashDuration: Duration(milliseconds: 700),
        ),
      );

      final splashRoot = tester.widget<ColoredBox>(
        find.byKey(const Key('splash_screen_root')),
      );
      expect(splashRoot.color, const Color(0xFFF6F6FA));
      expect(find.byKey(const Key('splash_brand_logo')), findsOneWidget);

      await tester.pumpAndSettle();

      expect(find.byKey(const Key('splash_screen_root')), findsNothing);
      expect(find.text('BaixaAi'), findsOneWidget);
      expect(find.text('Colar'), findsOneWidget);
    },
  );

  testWidgets(
    'SplashScreen inicia em Midnight Purple (#0D0A14) sem flash e revela HomeScreen',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'baixa_ai_settings_v1': '{"themeMode":"dark","hasSeenTutorial":true}',
      });

      await tester.pumpWidget(
        const BaixaAiApp(
          initialThemeMode: AppThemeMode.dark,
          splashDuration: Duration(milliseconds: 700),
        ),
      );

      final splashRoot = tester.widget<ColoredBox>(
        find.byKey(const Key('splash_screen_root')),
      );
      expect(splashRoot.color, const Color(0xFF0D0A14));
      expect(find.byKey(const Key('splash_brand_logo')), findsOneWidget);

      await tester.pumpAndSettle();

      expect(find.byKey(const Key('splash_screen_root')), findsNothing);
      expect(find.text('BaixaAi'), findsOneWidget);
    },
  );

  testWidgets(
    'SplashScreen respeita AppThemeMode.system conforme brilho da plataforma',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'baixa_ai_settings_v1': '{"themeMode":"system","hasSeenTutorial":true}',
      });
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(
        () => tester.platformDispatcher.clearPlatformBrightnessTestValue(),
      );

      await tester.pumpWidget(
        const BaixaAiApp(
          initialThemeMode: AppThemeMode.system,
          splashDuration: Duration(milliseconds: 650),
        ),
      );

      final splashRoot = tester.widget<ColoredBox>(
        find.byKey(const Key('splash_screen_root')),
      );
      expect(splashRoot.color, const Color(0xFF0D0A14));

      await tester.pumpAndSettle();
      expect(find.byKey(const Key('splash_screen_root')), findsNothing);
    },
  );
}
