class SanitizedUrlResult {
  const SanitizedUrlResult({
    required this.url,
    required this.platform,
  });

  final String url;
  final String platform;
}

class UrlSanitizer {
  UrlSanitizer._();

  static final RegExp _urlRegex = RegExp(
    r'https?:\/\/[^\s<>"{}|\\^`\[\]]+',
    caseSensitive: false,
  );

  static final RegExp _bareSocialUrlRegex = RegExp(
    r'(?:^|[\s(])((?:[a-z0-9-]+\.)?(?:tiktok\.com|instagram\.com|instagr\.am|x\.com|twitter\.com|youtu\.be|youtube\.com|reddit\.com|redd\.it)\/[^\s<>"{}|\\^`\[\]]+)',
    caseSensitive: false,
  );

  static const Set<String> _trackingParams = {
    's',
    't',
    'igsh',
    'igshid',
    'fbclid',
    'si',
    'ref',
    'ref_src',
    'ref_url',
    'feature',
    'is_from_webapp',
    'sender_device',
    '_r',
    '_t',
    'share_id',
    'rdid',
    'share_url',
    'pp',
    'context',
    'gclid',
    'yclid',
    'mc_cid',
    'mc_eid',
    'mibextid',
    'hvrq',
    'ig_rid',
    'ig_mid',
    'tt_from',
    'u_code',
    'preview_pb',
    'sharer_language',
    'share_item_id',
    'share_app_id',
    'social_sharing',
    'checksum',
    'sec_uid',
    'sec_user_id',
    'user_id',
    'timestamp',
  };

  static const Set<String> _trailingPunctuation = {
    '.',
    ',',
    ';',
    ':',
    '!',
    '?',
    "'",
    '"',
    '>',
    ']',
    '}',
  };

  /// Extracts and sanitizes a URL from raw input (which may contain extra text).
  /// Returns `null` if no valid HTTP/HTTPS URL is found.
  static String? sanitize(String rawInput) {
    final extracted = extractUrl(rawInput);
    if (extracted == null) return null;

    final uri = Uri.tryParse(extracted);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return null;
    }

    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') {
      return null;
    }

    final filteredParams = <String, List<String>>{};
    uri.queryParametersAll.forEach((key, values) {
      final lowerKey = key.toLowerCase();
      if (_isTrackingParam(lowerKey)) {
        return;
      }
      filteredParams[key] = values;
    });

    final cleanUri = Uri(
      scheme: scheme,
      userInfo: uri.userInfo.isEmpty ? null : uri.userInfo,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: uri.path,
      queryParameters: filteredParams.isEmpty ? null : filteredParams,
    );

    return cleanUri.toString();
  }

  /// Extracts the first HTTP/HTTPS URL from [rawInput], trimming trailing prose punctuation.
  static String? extractUrl(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return null;

    final match = _urlRegex.firstMatch(trimmed);
    String? candidate = match?.group(0);

    if (candidate == null) {
      final bareMatch = _bareSocialUrlRegex.firstMatch(trimmed);
      final bareHostPath = bareMatch?.group(1);
      if (bareHostPath != null && bareHostPath.isNotEmpty) {
        candidate = 'https://$bareHostPath';
      }
    }

    if (candidate == null && !trimmed.contains(RegExp(r'\s')) && trimmed.contains('.')) {
      candidate = 'https://$trimmed';
    }

    if (candidate == null) return null;

    var value = candidate;
    while (value.isNotEmpty) {
      final last = value[value.length - 1];
      if (_trailingPunctuation.contains(last)) {
        value = value.substring(0, value.length - 1);
      } else if (last == ')' &&
          '('.allMatches(value).length < ')'.allMatches(value).length) {
        value = value.substring(0, value.length - 1);
      } else {
        break;
      }
    }

    return value.isEmpty ? null : value;
  }

  /// Identifies the social platform from a URL string.
  static String detectPlatform(String url) {
    final uri = Uri.tryParse(url);
    final host = uri?.host.toLowerCase() ?? '';
    if (host.isEmpty) return 'Outro';

    if (_matchesDomain(host, const [
      'x.com',
      'twitter.com',
      't.co',
      'fxtwitter.com',
      'vxtwitter.com',
      'fixupx.com',
    ])) {
      return 'X/Twitter';
    }

    if (_matchesDomain(host, const [
      'instagram.com',
      'instagr.am',
      'ddinstagram.com',
    ])) {
      return 'Instagram';
    }

    if (_matchesDomain(host, const ['tiktok.com'])) {
      return 'TikTok';
    }

    if (_matchesDomain(host, const [
      'reddit.com',
      'redd.it',
      'rxddit.com',
    ])) {
      return 'Reddit';
    }

    if (_matchesDomain(host, const [
      'youtube.com',
      'youtu.be',
    ])) {
      return 'YouTube';
    }

    return 'Outro';
  }

  /// Convenience helper that both sanitizes the URL and detects its platform.
  static SanitizedUrlResult? parse(String rawInput) {
    final cleanUrl = sanitize(rawInput);
    if (cleanUrl == null) return null;
    return SanitizedUrlResult(
      url: cleanUrl,
      platform: detectPlatform(cleanUrl),
    );
  }

  static bool _isTrackingParam(String lowerKey) {
    return lowerKey.startsWith('utm_') || _trackingParams.contains(lowerKey);
  }

  static bool _matchesDomain(String host, List<String> domains) {
    for (final domain in domains) {
      if (host == domain || host.endsWith('.$domain')) {
        return true;
      }
    }
    return false;
  }
}
