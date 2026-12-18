import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../models/app_update_info.dart';
import 'storage_service.dart';

typedef UpdateHttpGet = Future<String> Function(Uri uri);

class AppUpdateService {
  AppUpdateService({
    StorageService? storage,
    UpdateHttpGet? httpGet,
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
    DateTime Function()? now,
    this.checkInterval = defaultCheckInterval,
  })  : _storage = storage ?? StorageService(),
        _httpGet = httpGet ?? _defaultHttpGet,
        _methodChannel = methodChannel ?? const MethodChannel(methodChannelName),
        _eventChannel = eventChannel ?? const EventChannel(eventChannelName),
        _now = now ?? DateTime.now;

  static const String methodChannelName = 'com.socialdownloader/updater';
  static const String eventChannelName = 'com.socialdownloader/updater_progress';
  static const String latestReleaseApiUrl =
      'https://api.github.com/repos/PsyDuckx1/BaixaAi/releases/latest';
  static const String fallbackApkDownloadUrl =
      'https://github.com/PsyDuckx1/BaixaAi/releases/latest/download/BaixaAi.apk';
  static const Duration defaultCheckInterval = Duration(hours: 6);
  static const Duration httpTimeout = Duration(seconds: 10);

  static const InstalledAppVersion _fallbackInstalledVersion =
      InstalledAppVersion(versionName: '0.0.0', versionCode: 0);

  final StorageService _storage;
  final UpdateHttpGet _httpGet;
  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;
  final DateTime Function() _now;
  final Duration checkInterval;

  Stream<UpdateDownloadProgress>? _progressStream;

  Future<InstalledAppVersion> getInstalledVersion() async {
    try {
      final result = await _methodChannel
          .invokeMapMethod<Object?, Object?>('getInstalledVersion');
      if (result == null) {
        return _fallbackInstalledVersion;
      }
      return InstalledAppVersion.fromMap(result);
    } on MissingPluginException {
      return _fallbackInstalledVersion;
    } on PlatformException {
      return _fallbackInstalledVersion;
    }
  }

  Future<DateTime?> getLastUpdateCheckAt() {
    return _storage.loadLastUpdateCheckAt();
  }

  Future<AppUpdateInfo?> checkForUpdate({bool force = false}) async {
    final now = _now();
    if (!force) {
      final lastCheck = await _storage.loadLastUpdateCheckAt();
      if (lastCheck != null && now.difference(lastCheck) < checkInterval) {
        return null;
      }
    }

    final body = await _httpGet(Uri.parse(latestReleaseApiUrl));
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      return null;
    }

    if (decoded['draft'] == true || decoded['prerelease'] == true) {
      return null;
    }

    final rawTagName = (decoded['tag_name'] as String?)?.trim() ?? '';
    if (rawTagName.isEmpty) {
      return null;
    }

    final latestVersion = normalizeSemver(rawTagName);
    if (latestVersion.isEmpty) {
      return null;
    }

    final releaseNotes = _cleanReleaseNotes(decoded['body'] as String?);
    final publishedAtRaw = decoded['published_at'] as String?;
    final publishedAt =
        publishedAtRaw != null ? DateTime.tryParse(publishedAtRaw) : null;

    final selectedAsset = _selectApkAsset(decoded['assets']);
    final downloadUrl = selectedAsset?.downloadUrl ?? fallbackApkDownloadUrl;
    final apkSizeBytes = selectedAsset?.sizeBytes;

    await _storage.saveLastUpdateCheckAt(now);

    final installed = await getInstalledVersion();
    final currentVersion = normalizeSemver(installed.versionName);
    final hasUpdate = compareSemver(latestVersion, currentVersion) > 0;

    if (!force && hasUpdate) {
      final ignored = await _storage.loadIgnoredUpdateVersion();
      if (ignored != null && normalizeSemver(ignored) == latestVersion) {
        return null;
      }
    }

    return AppUpdateInfo(
      currentVersion: currentVersion,
      latestVersion: latestVersion,
      tagName: rawTagName,
      downloadUrl: downloadUrl,
      apkSizeBytes: apkSizeBytes,
      releaseNotes: releaseNotes,
      publishedAt: publishedAt,
      hasUpdate: hasUpdate,
    );
  }

  Future<void> ignoreVersion(String version) {
    return _storage.saveIgnoredUpdateVersion(normalizeSemver(version));
  }

  Future<void> clearIgnoredVersion() {
    return _storage.saveIgnoredUpdateVersion(null);
  }

  Future<bool> canInstallPackages() async {
    try {
      final result =
          await _methodChannel.invokeMethod<bool>('canInstallPackages');
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> openInstallPermissionSettings() async {
    try {
      final result = await _methodChannel
          .invokeMethod<bool>('openInstallPermissionSettings');
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> startDownload(String url) async {
    try {
      final result = await _methodChannel.invokeMethod<bool>(
        'downloadUpdateApk',
        {'url': url},
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> cancelDownload() async {
    try {
      final result =
          await _methodChannel.invokeMethod<bool>('cancelUpdateDownload');
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> installApk(String filePath) async {
    try {
      final result = await _methodChannel.invokeMethod<bool>(
        'installApk',
        {'filePath': filePath},
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Stream<UpdateDownloadProgress> get progressStream {
    _progressStream ??= _eventChannel
        .receiveBroadcastStream()
        .where((event) => event is Map)
        .map(
          (event) => UpdateDownloadProgress.fromMap(
            event as Map<Object?, Object?>,
          ),
        );
    return _progressStream!;
  }

  static Future<String> _defaultHttpGet(Uri uri) async {
    final client = HttpClient()..connectionTimeout = httpTimeout;
    try {
      final request = await client.getUrl(uri).timeout(httpTimeout);
      request.headers
          .set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      request.headers.set(HttpHeaders.userAgentHeader, 'BaixaAi-App');
      final response = await request.close().timeout(httpTimeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException(
          'GitHub Releases API respondeu HTTP ${response.statusCode}',
          uri: uri,
        );
      }
      return await utf8.decoder.bind(response).join().timeout(httpTimeout);
    } finally {
      client.close(force: true);
    }
  }

  static String _cleanReleaseNotes(String? rawBody) {
    if (rawBody == null) {
      return '';
    }
    return rawBody.replaceAll('\r\n', '\n').trim();
  }

  static _SelectedApkAsset? _selectApkAsset(Object? rawAssets) {
    if (rawAssets is! List) {
      return null;
    }

    _SelectedApkAsset? fallbackApk;
    for (final entry in rawAssets) {
      if (entry is! Map) {
        continue;
      }
      final name = (entry['name'] as String?)?.trim() ?? '';
      final url = (entry['browser_download_url'] as String?)?.trim() ?? '';
      if (name.isEmpty || url.isEmpty) {
        continue;
      }
      final rawSize = entry['size'];
      final sizeBytes = rawSize is num ? rawSize.toInt() : null;

      if (name == 'BaixaAi.apk' || name.toLowerCase() == 'baixaai.apk') {
        return _SelectedApkAsset(downloadUrl: url, sizeBytes: sizeBytes);
      }
      if (fallbackApk == null && name.toLowerCase().endsWith('.apk')) {
        fallbackApk = _SelectedApkAsset(downloadUrl: url, sizeBytes: sizeBytes);
      }
    }
    return fallbackApk;
  }
}

class _SelectedApkAsset {
  const _SelectedApkAsset({
    required this.downloadUrl,
    required this.sizeBytes,
  });

  final String downloadUrl;
  final int? sizeBytes;
}
