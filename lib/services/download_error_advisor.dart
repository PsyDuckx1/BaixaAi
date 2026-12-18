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
          '3. Posts de contas privadas não podem ser baixados sem login.',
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
      title: 'Conteúdo indisponível ou privado',
      suggestion:
          'Este vídeo pode ter sido apagado ou pertencer a uma conta privada.',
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

  /// Retorna um [DownloadErrorAdvice] quando a mensagem corresponde a um erro
  /// conhecido, ou `null` quando não há orientação específica aplicável.
  static DownloadErrorAdvice? analyze(
    String? errorMessage, {
    String? platform,
  }) {
    final normalized = errorMessage?.trim().toLowerCase() ?? '';
    if (normalized.isEmpty) return null;

    for (final rule in _rules) {
      final matched = rule.patterns.any(normalized.contains);
      if (!matched) continue;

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
