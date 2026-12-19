import 'package:baixa_ai/models/download_item.dart';
import 'package:baixa_ai/services/download_error_advisor.dart';
import 'package:baixa_ai/theme/app_theme.dart';
import 'package:baixa_ai/widgets/download_item_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('DownloadErrorAdvisor', () {
    test('detecta erro de rate-limit/login do Instagram e sugere atualização', () {
      const error =
          '[Instagram] DhGWhGrogCQ: Requested content is not available, '
          'rate-limit reached or login required. Use --cookies-from-browser '
          'or --cookies for the authentication.';

      final advice = DownloadErrorAdvisor.analyze(
        error,
        platform: 'Instagram',
      );

      expect(advice, isNotNull);
      expect(advice!.category, DownloadErrorCategory.rateLimitOrAuth);
      expect(advice.title, 'Instagram limitou o acesso temporariamente');
      expect(advice.suggestEngineUpdate, isTrue);
      expect(advice.suggestion, contains('Wi-Fi'));
      expect(advice.suggestion, contains('Modo Avião'));
    });

    test('detecta erro de rede e não sugere atualização do motor', () {
      final advice = DownloadErrorAdvisor.analyze(
        'Unable to download webpage: <urlopen error [Errno 7] No address associated with hostname>',
        platform: 'YouTube',
      );

      expect(advice, isNotNull);
      expect(advice!.category, DownloadErrorCategory.network);
      expect(advice.suggestEngineUpdate, isFalse);
    });

    test('detecta conteúdo privado ou indisponível', () {
      final advice = DownloadErrorAdvisor.analyze(
        '[youtube] abc123: Private video. Sign in if you have been granted access',
        platform: 'YouTube',
      );

      expect(advice, isNotNull);
      expect(advice!.category, DownloadErrorCategory.unavailableOrPrivate);
      expect(advice.suggestEngineUpdate, isFalse);
    });

    test('detecta erro de extrator/URL não suportada e sugere atualização', () {
      final advice = DownloadErrorAdvisor.analyze(
        'ERROR: Unsupported URL: https://example.com/video',
        platform: 'Outro',
      );

      expect(advice, isNotNull);
      expect(advice!.category, DownloadErrorCategory.unsupportedOrExtractor);
      expect(advice.suggestEngineUpdate, isTrue);
    });

    test('identifica link de Story do Instagram e explica exigência de login', () {
      expect(
        DownloadErrorAdvisor.isInstagramStoryUrl(
          'https://www.instagram.com/stories/usuario/1234567890/',
        ),
        isTrue,
      );
      expect(
        DownloadErrorAdvisor.isInstagramStoryUrl(
          'https://www.instagram.com/reel/abc123/',
        ),
        isFalse,
      );

      final advice = DownloadErrorAdvisor.analyze(
        '[Instagram] 123: Requested content is not available, rate-limit reached or login required.',
        platform: 'Instagram',
        url: 'https://www.instagram.com/stories/usuario/1234567890/',
      );

      expect(advice, isNotNull);
      expect(advice!.title, 'Stories do Instagram exigem login');
      expect(advice.suggestEngineUpdate, isFalse);
      expect(advice.suggestion, contains('páginas privadas ou restritas'));
    });

    test('retorna null para erro genérico ou cancelamento', () {
      expect(DownloadErrorAdvisor.analyze('Download cancelado.'), isNull);
      expect(DownloadErrorAdvisor.analyze('   '), isNull);
      expect(DownloadErrorAdvisor.analyze(null), isNull);
    });
  });

  group('DownloadItemCard — sugestão inteligente de erro', () {
    testWidgets(
      'exibe diagnóstico e botão Atualizar yt-dlp para erro de rate-limit do Instagram',
      (tester) async {
        var updateTapped = 0;
        var retryTapped = 0;

        final item = DownloadItem(
          id: 'ig-1',
          url: 'https://www.instagram.com/share/GERyMf6M8',
          title: 'Instagram • https://www.instagram.com/share/GERyMf6M8',
          platform: 'Instagram',
          format: MediaFormat.mp4,
          status: DownloadStatus.failed,
          progress: 0.0,
          createdAt: DateTime(2026, 12, 18, 15, 11),
          errorMessage:
              '[Instagram] DhGWhGrogCQ: Requested content is not available, '
              'rate-limit reached or login required. Use --cookies-from-browser',
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: SingleChildScrollView(
                child: DownloadItemCard(
                  item: item,
                  onOpen: () {},
                  onShare: () {},
                  onDelete: () {},
                  onRetry: () => retryTapped++,
                  onUpdateEngine: () => updateTapped++,
                ),
              ),
            ),
          ),
        );

        expect(find.byKey(const Key('error_advice_ig-1')), findsOneWidget);
        expect(
          find.text('Instagram limitou o acesso temporariamente'),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('update_engine_btn_ig-1')),
          findsOneWidget,
        );
        expect(find.text('Atualizar yt-dlp'), findsOneWidget);
        expect(find.text('Tentar novamente'), findsOneWidget);

        await tester.tap(find.byKey(const Key('update_engine_btn_ig-1')));
        await tester.pump();
        expect(updateTapped, 1);

        await tester.tap(find.text('Tentar novamente'));
        await tester.pump();
        expect(retryTapped, 1);
      },
    );

    testWidgets(
      'mantém exibição simples sem caixa de sugestão quando erro é cancelamento',
      (tester) async {
        final item = DownloadItem(
          id: 'cancel-1',
          url: 'https://www.instagram.com/reel/abc',
          title: 'Instagram • https://www.instagram.com/reel/abc',
          platform: 'Instagram',
          format: MediaFormat.mp4,
          status: DownloadStatus.failed,
          progress: 0.0,
          createdAt: DateTime(2026, 12, 18, 15, 12),
          errorMessage: 'Download cancelado.',
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: DownloadItemCard(
                item: item,
                onOpen: () {},
                onShare: () {},
                onDelete: () {},
                onRetry: () {},
                onUpdateEngine: () {},
              ),
            ),
          ),
        );

        expect(find.byKey(const Key('error_advice_cancel-1')), findsNothing);
        expect(
          find.byKey(const Key('update_engine_btn_cancel-1')),
          findsNothing,
        );
        expect(find.text('Download cancelado.'), findsOneWidget);
        expect(find.text('Tentar novamente'), findsOneWidget);
      },
    );

    test('identifica carrossel /photo/ do TikTok quando yt-dlp retorna Unsupported URL', () {
      const photoUrl = 'https://www.tiktok.com/@creator/photo/7340262295148301600';
      expect(DownloadErrorAdvisor.isTikTokPhotoUrl(photoUrl), isTrue);
      expect(
        DownloadErrorAdvisor.isTikTokPhotoUrl(
          'https://www.tiktok.com/@creator/video/7340262295148301600',
        ),
        isFalse,
      );

      final advice = DownloadErrorAdvisor.analyze(
        'Unsupported URL: $photoUrl',
        platform: 'TikTok',
        url: photoUrl,
      );
      expect(advice, isNotNull);
      expect(advice!.category, DownloadErrorCategory.unsupportedOrExtractor);
      expect(advice.title, contains('foto'));
      expect(advice.suggestEngineUpdate, isTrue);
    });
  });
}
