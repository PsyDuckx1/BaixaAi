import 'package:baixa_ai/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Renderiza tela principal do BaixaAi em Material 3 Dark', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const BaixaAiApp());
    await tester.pumpAndSettle();

    expect(find.text('BaixaAi'), findsOneWidget);
    expect(find.text('Colar'), findsOneWidget);
    expect(find.text('Vídeo MP4'), findsOneWidget);
    expect(find.text('Só Áudio'), findsOneWidget);
    expect(find.text('Baixar'), findsOneWidget);
    expect(find.text('Bolinha flutuante sempre ativa'), findsOneWidget);
    expect(find.text('Nenhum download ainda'), findsOneWidget);
  });
}
