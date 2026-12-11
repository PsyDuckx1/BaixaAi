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
    this.errorMessage,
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
  final String? errorMessage;

  factory DownloadProgressEvent.fromMap(Map<dynamic, dynamic> map) {
    final rawFormat = map['format'] as String?;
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
      errorMessage: map['errorMessage'] as String?,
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
  });

  Future<void> cancelDownload(String id);

  Future<String> updateYtdlp();

  Future<String> ensureYtdlpUpdated();

  Future<bool> hasOverlayPermission();

  Future<bool> startFloatingBubble();

  Future<void> stopFloatingBubble();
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
  }) async {
    await _methodChannel.invokeMethod<bool>('startDownload', {
      'id': id,
      'url': url,
      'format': format.name,
      'platform': platform,
    });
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
  Future<bool> startFloatingBubble() async {
    final result =
        await _methodChannel.invokeMethod<bool>('startFloatingBubble');
    return result ?? false;
  }

  @override
  Future<void> stopFloatingBubble() async {
    await _methodChannel.invokeMethod<bool>('stopFloatingBubble');
  }
}
