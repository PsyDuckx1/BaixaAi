import 'dart:async';

import 'package:flutter/services.dart';

import '../models/download_item.dart';

class DownloadProgressEvent {
  const DownloadProgressEvent({
    required this.id,
    required this.status,
    required this.progress,
    this.etaSeconds = 0,
    this.url,
    this.platform,
    this.format,
    this.title,
    this.filePath,
    this.contentUri,
    this.errorMessage,
    this.shareOnly,
    this.expiresAt,
  });

  final String id;
  final DownloadStatus status;
  final double progress;
  final int etaSeconds;
  final String? url;
  final String? platform;
  final MediaFormat? format;
  final String? title;
  final String? filePath;
  final String? contentUri;
  final String? errorMessage;
  final bool? shareOnly;
  final DateTime? expiresAt;

  factory DownloadProgressEvent.fromMap(Map<dynamic, dynamic> map) {
    final rawFormat = map['format'] as String?;
    final rawExpiresAt = map['expiresAt'] as String?;
    return DownloadProgressEvent(
      id: map['id'] as String? ?? '',
      status: DownloadStatus.fromString(map['status'] as String?),
      progress: ((map['progress'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
      etaSeconds: (map['etaSeconds'] as num?)?.toInt() ?? 0,
      url: map['url'] as String?,
      platform: map['platform'] as String?,
      format: rawFormat != null ? MediaFormat.fromString(rawFormat) : null,
      title: map['title'] as String?,
      filePath: map['filePath'] as String?,
      contentUri: map['contentUri'] as String?,
      errorMessage: map['errorMessage'] as String?,
      shareOnly: map['shareOnly'] as bool?,
      expiresAt: rawExpiresAt != null ? DateTime.tryParse(rawExpiresAt) : null,
    );
  }
}

class PromoteTempResult {
  const PromoteTempResult({
    required this.id,
    required this.filePath,
    this.contentUri,
  });

  final String id;
  final String filePath;
  final String? contentUri;

  factory PromoteTempResult.fromMap(Map<dynamic, dynamic>? map) {
    return PromoteTempResult(
      id: map?['id'] as String? ?? '',
      filePath: map?['filePath'] as String? ?? '',
      contentUri: map?['contentUri'] as String?,
    );
  }
}

class TempCacheStats {
  const TempCacheStats({
    this.fileCount = 0,
    this.totalBytes = 0,
  });

  final int fileCount;
  final int totalBytes;

  factory TempCacheStats.fromMap(Map<dynamic, dynamic>? map) {
    if (map == null) return const TempCacheStats();
    return TempCacheStats(
      fileCount: (map['fileCount'] as num?)?.toInt() ?? 0,
      totalBytes: (map['totalBytes'] as num?)?.toInt() ?? 0,
    );
  }
}

class VideoResolutionOption {
  const VideoResolutionOption({
    required this.height,
    this.estimatedBytes,
  });

  final int height;
  final int? estimatedBytes;

  String get label => '${height}p';

  String? get formattedSize {
    final bytes = estimatedBytes;
    if (bytes == null || bytes <= 0) return null;
    const kb = 1024.0;
    const mb = kb * 1024.0;
    const gb = mb * 1024.0;
    if (bytes >= gb) {
      return '${(bytes / gb).toStringAsFixed(1)} GB';
    }
    if (bytes >= mb) {
      return '${(bytes / mb).toStringAsFixed(1)} MB';
    }
    return '${(bytes / kb).round()} KB';
  }

  factory VideoResolutionOption.fromMap(Map<dynamic, dynamic> map) {
    final rawBytes = (map['estimatedBytes'] as num?)?.toInt();
    return VideoResolutionOption(
      height: (map['height'] as num?)?.toInt() ?? 0,
      estimatedBytes: rawBytes != null && rawBytes > 0 ? rawBytes : null,
    );
  }
}

class VideoInfoPreview {
  const VideoInfoPreview({
    required this.title,
    this.thumbnailUrl,
    this.durationSeconds = 0,
    this.resolutions = const <VideoResolutionOption>[],
  });

  final String title;
  final String? thumbnailUrl;
  final int durationSeconds;
  final List<VideoResolutionOption> resolutions;

  VideoResolutionOption? get bestResolution =>
      resolutions.isEmpty ? null : resolutions.first;

  String? get formattedDuration {
    if (durationSeconds <= 0) return null;
    final hours = durationSeconds ~/ 3600;
    final minutes = (durationSeconds % 3600) ~/ 60;
    final seconds = durationSeconds % 60;
    final mm = minutes.toString().padLeft(hours > 0 ? 2 : 1, '0');
    final ss = seconds.toString().padLeft(2, '0');
    if (hours > 0) {
      return '$hours:$mm:$ss';
    }
    return '$mm:$ss';
  }

  factory VideoInfoPreview.fromMap(Map<dynamic, dynamic>? map) {
    if (map == null) {
      return const VideoInfoPreview(title: '');
    }
    final rawResolutions = map['resolutions'];
    final parsedResolutions = <VideoResolutionOption>[];
    if (rawResolutions is List) {
      for (final item in rawResolutions) {
        if (item is Map) {
          final option = VideoResolutionOption.fromMap(item);
          if (option.height > 0) {
            parsedResolutions.add(option);
          }
        }
      }
      parsedResolutions.sort((a, b) => b.height.compareTo(a.height));
    }

    return VideoInfoPreview(
      title: (map['title'] as String? ?? '').trim(),
      thumbnailUrl: (map['thumbnailUrl'] as String?)?.trim(),
      durationSeconds: (map['durationSeconds'] as num?)?.toInt() ?? 0,
      resolutions: parsedResolutions,
    );
  }
}

abstract class DownloaderClient {
  Stream<DownloadProgressEvent> get progressStream;

  Future<void> startDownload({
    required String id,
    required String url,
    required MediaFormat format,
    required String platform,
    bool shareOnly = false,
    int? maxHeight,
  });

  Future<void> cancelDownload(String id);

  Future<String> updateYtdlp();

  Future<String> ensureYtdlpUpdated();

  Future<bool> hasOverlayPermission();

  Future<bool> requestNotificationPermission();

  Future<bool> startFloatingBubble();

  Future<void> stopFloatingBubble();

  Future<TempCacheStats> getTempCacheStats();

  Future<int> clearTempCache();

  Future<int> cleanupExpiredTempCache();

  Future<PromoteTempResult> promoteTempToGallery(String id);

  Future<bool> shareTempFile({
    required String filePath,
    String? title,
  });

  Future<VideoInfoPreview?> fetchVideoInfo(String url);
}

class DownloaderService implements DownloaderClient {
  DownloaderService({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
  })  : _methodChannel = methodChannel ?? const MethodChannel(methodChannelName),
        _eventChannel = eventChannel ?? const EventChannel(eventChannelName);

  static const String methodChannelName = 'com.socialdownloader/ytdlp';
  static const String eventChannelName = 'com.socialdownloader/ytdlp_progress';

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;
  Stream<DownloadProgressEvent>? _cachedStream;

  @override
  Stream<DownloadProgressEvent> get progressStream {
    _cachedStream ??= _eventChannel
        .receiveBroadcastStream()
        .where((event) => event is Map)
        .map((event) => DownloadProgressEvent.fromMap(event as Map))
        .handleError(
          (_) {},
          test: (error) => error is MissingPluginException,
        );
    return _cachedStream!;
  }

  @override
  Future<void> startDownload({
    required String id,
    required String url,
    required MediaFormat format,
    required String platform,
    bool shareOnly = false,
    int? maxHeight,
  }) async {
    final args = <String, dynamic>{
      'id': id,
      'url': url,
      'format': format.name,
      'platform': platform,
      'shareOnly': shareOnly,
    };
    if (maxHeight != null) {
      args['maxHeight'] = maxHeight;
    }
    await _methodChannel.invokeMethod<bool>('startDownload', args);
  }

  @override
  Future<void> cancelDownload(String id) async {
    await _methodChannel.invokeMethod<bool>('cancelDownload', {'id': id});
  }

  @override
  Future<String> updateYtdlp() async {
    final result = await _methodChannel.invokeMethod<String>('updateYtdlp');
    return result ?? 'UNKNOWN';
  }

  @override
  Future<String> ensureYtdlpUpdated() async {
    final result =
        await _methodChannel.invokeMethod<String>('ensureYtdlpUpdated');
    return result ?? 'SKIPPED';
  }

  @override
  Future<bool> hasOverlayPermission() async {
    final result =
        await _methodChannel.invokeMethod<bool>('hasOverlayPermission');
    return result ?? false;
  }

  @override
  Future<bool> requestNotificationPermission() async {
    final result = await _methodChannel
        .invokeMethod<bool>('requestNotificationPermission');
    return result ?? false;
  }

  @override
  Future<bool> startFloatingBubble() async {
    final result =
        await _methodChannel.invokeMethod<bool>('startFloatingBubble');
    return result ?? false;
  }

  @override
  Future<void> stopFloatingBubble() async {
    await _methodChannel.invokeMethod<bool>('stopFloatingBubble');
  }

  @override
  Future<TempCacheStats> getTempCacheStats() async {
    final result = await _methodChannel
        .invokeMethod<Map<dynamic, dynamic>>('getTempCacheStats');
    return TempCacheStats.fromMap(result);
  }

  @override
  Future<int> clearTempCache() async {
    final result = await _methodChannel.invokeMethod<int>('clearTempCache');
    return result ?? 0;
  }

  @override
  Future<int> cleanupExpiredTempCache() async {
    final result =
        await _methodChannel.invokeMethod<int>('cleanupExpiredTempCache');
    return result ?? 0;
  }

  @override
  Future<PromoteTempResult> promoteTempToGallery(String id) async {
    final result = await _methodChannel.invokeMethod<Map<dynamic, dynamic>>(
      'promoteTempToGallery',
      {'id': id},
    );
    return PromoteTempResult.fromMap(result);
  }

  @override
  Future<bool> shareTempFile({
    required String filePath,
    String? title,
  }) async {
    final result = await _methodChannel.invokeMethod<bool>('shareTempFile', {
      'filePath': filePath,
    });
    return result ?? false;
  }

  @override
  Future<VideoInfoPreview?> fetchVideoInfo(String url) async {
    final result = await _methodChannel.invokeMethod<Map<dynamic, dynamic>>(
      'fetchVideoInfo',
      {'url': url},
    );
    if (result == null) return null;
    return VideoInfoPreview.fromMap(result);
  }
}
