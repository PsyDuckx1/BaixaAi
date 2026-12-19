/// Categorias conhecidas de falhas retornadas pelo motor de download.
enum DownloadErrorCategory {
  rateLimitOrAuth,
  network,
  unavailableOrPrivate,
  unsupportedOrExtractor,
}

/// Diagnóstico amigável e sugestão de correção para um erro de download.
class DownloadErrorAdvice {
  const DownloadErrorAdvice({
    required this.category,
    required this.title,
    required this.suggestion,
    this.suggestEngineUpdate = false,
  });

  final DownloadErrorCategory category;
  final String title;
  final String suggestion;
  final bool suggestEngineUpdate;
}

class _ErrorRule {
  const _ErrorRule({
    required this.category,
    required this.patterns,
    required this.title,
    required this.suggestion,
    this.suggestEngineUpdate = false,
  });

  final DownloadErrorCategory category;
  final List<String> patterns;
  final String title;
  final String suggestion;
  final bool suggestEngineUpdate;
}

/// Analisa mensagens de erro técnicas (como saídas do `yt-dlp`) e sugere
/// ações práticas de correção diretamente na interface.
abstract final class DownloadErrorAdvisor {
  static const List<_ErrorRule> _rules = [
    _ErrorRule(
      category: DownloadErrorCategory.rateLimitOrAuth,
      patterns: [
        'rate-limit',
        'rate limit',
        'login required',
        'cookies-from-browser',
        '--cookies',
        'requested content is not available',
        'too many requests',
        'http error 429',
        'sign in to confirm',
        'not a bot',
        'checkpoint_required',
        'challenge_required',
      ],
      title: 'Bloqueio temporário ou login exigido',
      suggestion:
          '1. Atualize o motor yt-dlp abaixo e tente novamente.\n'
          '2. Se continuar, alterne entre Wi-Fi e dados móveis (4G/5G) ou ligue/desligue o Modo Avião por 5s para renovar o IP.\n'
          '3. Stories e conteúdos de páginas privadas ou restritas não podem ser baixados sem login por limitação do próprio Instagram.',
      suggestEngineUpdate: true,
    ),
    _ErrorRule(
      category: DownloadErrorCategory.network,
      patterns: [
        'unable to resolve',
        'failed to resolve',
        'name or service not known',
        'no address associated',
        'temporary failure in name resolution',
        'network is unreachable',
        'timed out',
        'sockettimeout',
        'connection reset',
        'connection refused',
        'connection aborted',
      ],
      title: 'Falha de conexão com a internet',
      suggestion:
          'Verifique seu Wi-Fi ou dados móveis (4G/5G) e toque em "Tentar novamente".',
    ),
    _ErrorRule(
      category: DownloadErrorCategory.unavailableOrPrivate,
      patterns: [
        'video unavailable',
        'this video is unavailable',
        'private video',
        'this video is private',
        'account is private',
        'post has been removed',
        'has been deleted',
        'http error 404',
      ],
      title: 'Conteúdo indisponível, privado ou restrito',
      suggestion:
          'Este conteúdo pode ter sido apagado ou pertencer a uma página privada/restrita, que exige login por limitação da rede social.',
    ),
    _ErrorRule(
      category: DownloadErrorCategory.unsupportedOrExtractor,
      patterns: [
        'unsupported url',
        'unable to extract',
        'no video formats found',
        'no formats found',
      ],
      title: 'Link ou formato não reconhecido',
      suggestion:
          'Confira se o link está completo ou atualize o motor yt-dlp abaixo e tente novamente.',
      suggestEngineUpdate: true,
    ),
  ];

  /// Indica se a [url] aponta para um Story do Instagram (`/stories/`).
  static bool isInstagramStoryUrl(String? url) {
    final normalized = url?.trim().toLowerCase() ?? '';
    if (normalized.isEmpty) return false;
    final uri = Uri.tryParse(normalized);
    final host = uri?.host ?? '';
    final isInstagramHost = host == 'instagram.com' ||
        host.endsWith('.instagram.com') ||
        host == 'instagr.am' ||
        host.endsWith('.instagr.am');
    if (!isInstagramHost) return false;
    return uri!.path.contains('/stories/');
  }

  /// Indica se a [url] aponta para um carrossel de fotos do TikTok (`/photo/`).
  static bool isTikTokPhotoUrl(String? url) {
    final normalized = url?.trim().toLowerCase() ?? '';
    if (normalized.isEmpty) return false;
    final uri = Uri.tryParse(normalized);
    final host = uri?.host ?? '';
    final isTikTokHost = host == 'tiktok.com' || host.endsWith('.tiktok.com');
    if (!isTikTokHost) return false;
    return uri!.path.contains('/photo/');
  }

  /// Retorna um [DownloadErrorAdvice] quando a mensagem corresponde a um erro
  /// conhecido, ou `null` quando não há orientação específica aplicável.
  static DownloadErrorAdvice? analyze(
    String? errorMessage, {
    String? platform,
    String? url,
  }) {
    final normalized = errorMessage?.trim().toLowerCase() ?? '';
    if (normalized.isEmpty) return null;

    final isStoryUrl = isInstagramStoryUrl(url);
    final isTikTokPhoto = isTikTokPhotoUrl(url);

    for (final rule in _rules) {
      final matched = rule.patterns.any(normalized.contains);
      if (!matched) continue;

      if (isStoryUrl &&
          (rule.category == DownloadErrorCategory.rateLimitOrAuth ||
              rule.category == DownloadErrorCategory.unavailableOrPrivate)) {
        return const DownloadErrorAdvice(
          category: DownloadErrorCategory.rateLimitOrAuth,
          title: 'Stories do Instagram exigem login',
          suggestion:
              'Stories e conteúdos de páginas privadas ou restritas não podem ser baixados sem login por limitação do próprio Instagram.',
          suggestEngineUpdate: false,
        );
      }

      if (isTikTokPhoto &&
          rule.category == DownloadErrorCategory.unsupportedOrExtractor) {
        return const DownloadErrorAdvice(
          category: DownloadErrorCategory.unsupportedOrExtractor,
          title: 'Post em modo foto (carrossel) do TikTok',
          suggestion:
              'Este link é um carrossel de imagens do TikTok, e não um vídeo. Tente baixar no modo "Só Áudio" ou atualize o motor yt-dlp abaixo.',
          suggestEngineUpdate: true,
        );
      }

      final isInstagram = (platform?.toLowerCase() == 'instagram') ||
          normalized.contains('[instagram]');
      final title = (rule.category == DownloadErrorCategory.rateLimitOrAuth &&
              isInstagram)
          ? 'Instagram limitou o acesso temporariamente'
          : rule.title;

      return DownloadErrorAdvice(
        category: rule.category,
        title: title,
        suggestion: rule.suggestion,
        suggestEngineUpdate: rule.suggestEngineUpdate,
      );
    }

    return null;
  }
}
