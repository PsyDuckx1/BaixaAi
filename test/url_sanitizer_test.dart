import 'package:baixa_ai/services/url_sanitizer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('UrlSanitizer', () {
    test('limpa parâmetros de rastreio do X/Twitter e identifica plataforma', () {
      const raw = 'https://x.com/user/status/1234567890?s=20&t=abcdef12345';
      final result = UrlSanitizer.parse(raw);

      expect(result, isNotNull);
      expect(result!.platform, 'X/Twitter');
      expect(result.url, 'https://x.com/user/status/1234567890');
    });

    test('reconhece twitter.com e fxtwitter.com como X/Twitter', () {
      final twitter = UrlSanitizer.parse(
        'https://twitter.com/nasa/status/999?ref_src=twsrc%5Etfw&s=19',
      );
      final fx = UrlSanitizer.parse('https://fxtwitter.com/nasa/status/999');

      expect(twitter?.platform, 'X/Twitter');
      expect(twitter?.url, 'https://twitter.com/nasa/status/999');
      expect(fx?.platform, 'X/Twitter');
    });

    test('limpa igsh, hvrq e utm_* do Instagram', () {
      const raw =
          'https://www.instagram.com/reel/C8abc123/?igsh=MzRlODBiNWFlZA==&hvrq=MXhxbR1NG5kc3prbg%3D%3D&utm_source=ig_web_copy_link';
      final result = UrlSanitizer.parse(raw);

      expect(result, isNotNull);
      expect(result!.platform, 'Instagram');
      expect(result.url, 'https://www.instagram.com/reel/C8abc123/');
    });

    test('limpa parâmetros de rastreio do TikTok (incluindo vm.tiktok.com)', () {
      const raw =
          'https://www.tiktok.com/@creator/video/7123456789?is_from_webapp=1&sender_device=pc&_r=1';
      final result = UrlSanitizer.parse(raw);

      expect(result, isNotNull);
      expect(result!.platform, 'TikTok');
      expect(result.url, 'https://www.tiktok.com/@creator/video/7123456789');

      final shortResult = UrlSanitizer.parse('https://vm.tiktok.com/ZMj12345/');
      expect(shortResult?.platform, 'TikTok');
      expect(shortResult?.url, 'https://vm.tiktok.com/ZMj12345/');
    });

    test('limpa parâmetros extras do TikTok e extrai link sem https em texto misto', () {
      const withParams =
          'https://www.tiktok.com/@creator/video/7123456789?tt_from=copy&u_code=abc&share_item_id=7123456789&checksum=xyz&sec_uid=123';
      final parsedParams = UrlSanitizer.parse(withParams);
      expect(parsedParams?.platform, 'TikTok');
      expect(
        parsedParams?.url,
        'https://www.tiktok.com/@creator/video/7123456789',
      );

      const bareMixed = 'Olha esse vídeo no TikTok! vm.tiktok.com/ZMj99999/';
      final parsedBare = UrlSanitizer.parse(bareMixed);
      expect(parsedBare?.platform, 'TikTok');
      expect(parsedBare?.url, 'https://vm.tiktok.com/ZMj99999/');
    });

    test('preserva v= no YouTube e remove si= e utm_*', () {
      const raw =
          'https://www.youtube.com/watch?v=dQw4w9WgXcQ&si=abcXYZ123&utm_source=share&feature=shared';
      final result = UrlSanitizer.parse(raw);

      expect(result, isNotNull);
      expect(result!.platform, 'YouTube');
      expect(result.url, 'https://www.youtube.com/watch?v=dQw4w9WgXcQ');
    });

    test('limpa si= de youtu.be mantendo caminho do vídeo', () {
      const raw = 'https://youtu.be/dQw4w9WgXcQ?si=track123';
      final result = UrlSanitizer.parse(raw);

      expect(result, isNotNull);
      expect(result!.platform, 'YouTube');
      expect(result.url, 'https://youtu.be/dQw4w9WgXcQ');
    });

    test('identifica Reddit e remove parâmetros de rastreio', () {
      const raw =
          'https://www.reddit.com/r/flutterdev/comments/abc123/post_title/?utm_source=share&utm_medium=web3x&rdid=999';
      final result = UrlSanitizer.parse(raw);

      expect(result, isNotNull);
      expect(result!.platform, 'Reddit');
      expect(
        result.url,
        'https://www.reddit.com/r/flutterdev/comments/abc123/post_title/',
      );
    });

    test('extrai URL válida de texto misto (ex.: tweet + link + pontuação)', () {
      const raw =
          'Olha esse vídeo incrível que acabei de ver! (https://x.com/dev/status/42?s=20&t=xyz). Vale muito a pena!';
      final result = UrlSanitizer.parse(raw);

      expect(result, isNotNull);
      expect(result!.platform, 'X/Twitter');
      expect(result.url, 'https://x.com/dev/status/42');
    });

    test('retorna Outro para domínios desconhecidos e null para texto sem URL', () {
      final other = UrlSanitizer.parse('https://vimeo.com/123456?utm_campaign=1');
      expect(other?.platform, 'Outro');
      expect(other?.url, 'https://vimeo.com/123456');

      expect(UrlSanitizer.parse('apenas um texto sem link'), isNull);
      expect(UrlSanitizer.parse('   '), isNull);
    });
  });
}
