import 'media_format.dart';

export 'media_format.dart';

enum DownloadStatus {
  queued,
  downloading,
  completed,
  failed;

  static DownloadStatus fromString(String? value) {
    return DownloadStatus.values.firstWhere(
      (e) => e.name == value,
      orElse: () => DownloadStatus.queued,
    );
  }
}

class DownloadItem {
  const DownloadItem({
    required this.id,
    required this.url,
    required this.title,
    required this.platform,
    required this.format,
    required this.status,
    required this.progress,
    required this.createdAt,
    this.filePath,
    this.errorMessage,
    this.shareOnly = false,
    this.expiresAt,
    this.qualityLabel,
    this.thumbnailUrl,
    this.durationSeconds,
  });

  final String id;
  final String url;
  final String title;
  final String platform;
  final MediaFormat format;
  final DownloadStatus status;
  final double progress;
  final String? filePath;
  final DateTime createdAt;
  final String? errorMessage;
  final bool shareOnly;
  final DateTime? expiresAt;
  final String? qualityLabel;
  final String? thumbnailUrl;
  final int? durationSeconds;

  bool isExpired([DateTime? now]) {
    if (!shareOnly || expiresAt == null) return false;
    return !(now ?? DateTime.now()).isBefore(expiresAt!);
  }

  DownloadItem copyWith({
    String? id,
    String? url,
    String? title,
    String? platform,
    MediaFormat? format,
    DownloadStatus? status,
    double? progress,
    String? filePath,
    bool clearFilePath = false,
    DateTime? createdAt,
    String? errorMessage,
    bool clearErrorMessage = false,
    bool? shareOnly,
    DateTime? expiresAt,
    bool clearExpiresAt = false,
    String? qualityLabel,
    bool clearQualityLabel = false,
    String? thumbnailUrl,
    bool clearThumbnailUrl = false,
    int? durationSeconds,
    bool clearDurationSeconds = false,
  }) {
    return DownloadItem(
      id: id ?? this.id,
      url: url ?? this.url,
      title: title ?? this.title,
      platform: platform ?? this.platform,
      format: format ?? this.format,
      status: status ?? this.status,
      progress: (progress ?? this.progress).clamp(0.0, 1.0),
      filePath: clearFilePath ? null : (filePath ?? this.filePath),
      createdAt: createdAt ?? this.createdAt,
      errorMessage:
          clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
      shareOnly: shareOnly ?? this.shareOnly,
      expiresAt: clearExpiresAt ? null : (expiresAt ?? this.expiresAt),
      qualityLabel:
          clearQualityLabel ? null : (qualityLabel ?? this.qualityLabel),
      thumbnailUrl:
          clearThumbnailUrl ? null : (thumbnailUrl ?? this.thumbnailUrl),
      durationSeconds: clearDurationSeconds
          ? null
          : (durationSeconds ?? this.durationSeconds),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'url': url,
      'title': title,
      'platform': platform,
      'format': format.name,
      'status': status.name,
      'progress': progress,
      'filePath': filePath,
      'createdAt': createdAt.toIso8601String(),
      'errorMessage': errorMessage,
      'shareOnly': shareOnly,
      'expiresAt': expiresAt?.toIso8601String(),
      'qualityLabel': qualityLabel,
      'thumbnailUrl': thumbnailUrl,
      'durationSeconds': durationSeconds,
    };
  }

  factory DownloadItem.fromJson(Map<String, dynamic> json) {
    final rawExpiresAt = json['expiresAt'] as String?;
    return DownloadItem(
      id: json['id'] as String? ?? '',
      url: json['url'] as String? ?? '',
      title: json['title'] as String? ?? '',
      platform: json['platform'] as String? ?? 'Outro',
      format: MediaFormat.fromString(json['format'] as String?),
      status: DownloadStatus.fromString(json['status'] as String?),
      progress: ((json['progress'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
      filePath: json['filePath'] as String?,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      errorMessage: json['errorMessage'] as String?,
      shareOnly: json['shareOnly'] as bool? ?? false,
      expiresAt: rawExpiresAt != null ? DateTime.tryParse(rawExpiresAt) : null,
      qualityLabel: json['qualityLabel'] as String?,
      thumbnailUrl: json['thumbnailUrl'] as String?,
      durationSeconds: (json['durationSeconds'] as num?)?.toInt(),
    );
  }
}
