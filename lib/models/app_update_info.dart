class InstalledAppVersion {
  const InstalledAppVersion({
    required this.versionName,
    required this.versionCode,
  });

  final String versionName;
  final int versionCode;

  factory InstalledAppVersion.fromMap(Map<Object?, Object?> map) {
    final rawName = map['versionName'];
    final rawCode = map['versionCode'];
    final versionName = rawName is String && rawName.trim().isNotEmpty
        ? rawName.trim()
        : '0.0.0';
    final versionCode = rawCode is num
        ? rawCode.toInt()
        : int.tryParse('$rawCode') ?? 0;
    return InstalledAppVersion(
      versionName: versionName,
      versionCode: versionCode,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is InstalledAppVersion &&
        other.versionName == versionName &&
        other.versionCode == versionCode;
  }

  @override
  int get hashCode => Object.hash(versionName, versionCode);

  @override
  String toString() =>
      'InstalledAppVersion(versionName: $versionName, versionCode: $versionCode)';
}

class AppUpdateInfo {
  const AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.tagName,
    required this.downloadUrl,
    required this.apkSizeBytes,
    required this.releaseNotes,
    required this.publishedAt,
    required this.hasUpdate,
  });

  final String currentVersion;
  final String latestVersion;
  final String tagName;
  final String downloadUrl;
  final int? apkSizeBytes;
  final String releaseNotes;
  final DateTime? publishedAt;
  final bool hasUpdate;
}

enum UpdateDownloadStatus {
  idle,
  downloading,
  completed,
  failed,
  cancelled,
}

class UpdateDownloadProgress {
  const UpdateDownloadProgress({
    required this.status,
    required this.progress,
    required this.downloadedBytes,
    required this.totalBytes,
    this.filePath,
    this.error,
  });

  final UpdateDownloadStatus status;
  final double progress;
  final int downloadedBytes;
  final int totalBytes;
  final String? filePath;
  final String? error;

  factory UpdateDownloadProgress.fromMap(Map<Object?, Object?> map) {
    final statusName = (map['status'] as String? ?? 'idle').toLowerCase();
    final status = switch (statusName) {
      'downloading' => UpdateDownloadStatus.downloading,
      'completed' => UpdateDownloadStatus.completed,
      'failed' => UpdateDownloadStatus.failed,
      'cancelled' => UpdateDownloadStatus.cancelled,
      _ => UpdateDownloadStatus.idle,
    };

    final rawProgress = map['progress'];
    final progress = rawProgress is num ? rawProgress.toDouble() : 0.0;

    final rawDownloaded = map['downloadedBytes'];
    final downloadedBytes = rawDownloaded is num ? rawDownloaded.toInt() : 0;

    final rawTotal = map['totalBytes'];
    final totalBytes = rawTotal is num ? rawTotal.toInt() : -1;

    final rawFilePath = map['filePath'];
    final filePath =
        rawFilePath is String && rawFilePath.isNotEmpty ? rawFilePath : null;

    final rawError = map['error'];
    final error = rawError is String && rawError.isNotEmpty ? rawError : null;

    return UpdateDownloadProgress(
      status: status,
      progress: progress,
      downloadedBytes: downloadedBytes,
      totalBytes: totalBytes,
      filePath: filePath,
      error: error,
    );
  }
}

/// Normaliza uma string SemVer removendo espaços, prefixo `v`/`V` e
/// sufixos `+build` / `-prerelease`.
String normalizeSemver(String raw) {
  var value = raw.trim();
  if (value.startsWith('v') || value.startsWith('V')) {
    value = value.substring(1).trim();
  }
  final plusIndex = value.indexOf('+');
  if (plusIndex >= 0) {
    value = value.substring(0, plusIndex);
  }
  final dashIndex = value.indexOf('-');
  if (dashIndex >= 0) {
    value = value.substring(0, dashIndex);
  }
  return value.trim();
}

/// Compara duas versões SemVer (`a` e `b`) numericamente por `major`, `minor`, `patch`.
/// Retorna negativo se `a < b`, `0` se `a == b`, positivo se `a > b`.
int compareSemver(String a, String b) {
  final partsA = _parseSemverParts(a);
  final partsB = _parseSemverParts(b);
  final length = partsA.length > partsB.length ? partsA.length : partsB.length;
  final compareCount = length < 3 ? 3 : length;

  for (var i = 0; i < compareCount; i++) {
    final segA = i < partsA.length ? partsA[i] : 0;
    final segB = i < partsB.length ? partsB[i] : 0;
    if (segA != segB) {
      return segA.compareTo(segB);
    }
  }
  return 0;
}

List<int> _parseSemverParts(String version) {
  final normalized = normalizeSemver(version);
  if (normalized.isEmpty) {
    return const [0, 0, 0];
  }
  return normalized
      .split('.')
      .map((segment) => int.tryParse(segment.trim()) ?? 0)
      .toList(growable: false);
}
