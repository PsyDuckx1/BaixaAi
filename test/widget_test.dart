import 'package:baixa_ai/main.dart';
import 'package:baixa_ai/widgets/brand_wordmark.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Renderiza tela principal do BaixaAi em Modo Claro padrão', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const BaixaAiApp());
    await tester.pumpAndSettle();

    // Na 1ª abertura, o tutorial spotlight aparece e pode ser pulado.
    expect(find.byKey(const Key('spotlight_tutorial_overlay')), findsOneWidget);
    await tester.tap(find.byKey(const Key('spotlight_skip_button')));
    await tester.pumpAndSettle();

    expect(find.byType(BrandWordmark), findsOneWidget);
    expect(find.bySemanticsLabel('BaixaAi'), findsOneWidget);
    expect(find.text('Colar'), findsOneWidget);
    expect(find.text('Vídeo'), findsOneWidget);
    expect(find.text('Áudio'), findsOneWidget);
    expect(find.text('Só para enviar (não salvar na galeria)'), findsOneWidget);
    expect(find.text('Baixar'), findsOneWidget);
    expect(find.text('Acesso Rápido'), findsOneWidget);
    expect(find.text('Nenhum download ainda'), findsOneWidget);
  });
}
