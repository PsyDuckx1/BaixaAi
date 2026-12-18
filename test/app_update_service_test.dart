import 'dart:convert';

import 'package:baixa_ai/models/app_update_info.dart';
import 'package:baixa_ai/services/app_update_service.dart';
import 'package:baixa_ai/services/storage_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(AppUpdateService.methodChannelName);
  late List<MethodCall> recordedCalls;

  void setMockChannelHandler(
    Future<Object?>? Function(MethodCall call) handler,
  ) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      recordedCalls.add(call);
      return handler(call);
    });
  }

  setUp(() {
    recordedCalls = [];
    SharedPreferences.setMockInitialValues({});
    setMockChannelHandler((call) async {
      switch (call.method) {
        case 'getInstalledVersion':
          return {'versionName': '1.3.2', 'versionCode': 4};
        case 'canInstallPackages':
          return true;
        case 'openInstallPermissionSettings':
          return true;
        case 'downloadUpdateApk':
          return true;
        case 'cancelUpdateDownload':
          return true;
        case 'installApk':
          return true;
        default:
          return null;
      }
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  group('compareSemver', () {
    test('compares standard major, minor, and patch versions numerically', () {
      expect(compareSemver('1.4.0', '1.3.2'), greaterThan(0));
      expect(compareSemver('1.3.2', '1.4.0'), lessThan(0));
      expect(compareSemver('1.3.2', '1.3.2'), equals(0));
      expect(compareSemver('2.0.0', '1.99.99'), greaterThan(0));
    });

    test('handles multi-digit segments correctly', () {
      expect(compareSemver('1.10.0', '1.9.0'), greaterThan(0));
      expect(compareSemver('1.9.10', '1.9.2'), greaterThan(0));
    });

    test('normalizes v/V prefixes and +build/-prerelease suffixes', () {
      expect(compareSemver('v1.4.0', '1.3.2+4'), greaterThan(0));
      expect(compareSemver('V1.4.0+5', 'v1.4.0-beta.1'), equals(0));
      expect(compareSemver(' v1.3.2+4 ', '1.3.2'), equals(0));
      expect(compareSemver('1.4', '1.4.0'), equals(0));
    });
  });

  group('AppUpdateService.checkForUpdate - GitHub Releases parsing', () {
    test('parses release with BaixaAi.apk asset and detects available update',
        () async {
      final storage = StorageService();
      final fixedNow = DateTime.utc(2026, 12, 18, 12, 0);
      final service = AppUpdateService(
        storage: storage,
        now: () => fixedNow,
        httpGet: (uri) async {
          expect(uri.toString(), AppUpdateService.latestReleaseApiUrl);
          return jsonEncode({
            'tag_name': 'v1.4.0',
            'draft': false,
            'prerelease': false,
            'published_at': '2026-12-18T10:30:00Z',
            'body': '  Novidades:\r\n- Atualizador interno  \r\n',
            'assets': [
              {
                'name': 'checksums.txt',
                'browser_download_url': 'https://example.com/checksums.txt',
                'size': 256,
              },
              {
                'name': 'BaixaAi.apk',
                'browser_download_url':
                    'https://github.com/PsyDuckx1/BaixaAi/releases/download/v1.4.0/BaixaAi.apk',
                'size': 67108864,
              },
            ],
          });
        },
      );

      final info = await service.checkForUpdate();

      expect(info, isNotNull);
      expect(info!.currentVersion, '1.3.2');
      expect(info.latestVersion, '1.4.0');
      expect(info.tagName, 'v1.4.0');
      expect(
        info.downloadUrl,
        'https://github.com/PsyDuckx1/BaixaAi/releases/download/v1.4.0/BaixaAi.apk',
      );
      expect(info.apkSizeBytes, 67108864);
      expect(info.releaseNotes, 'Novidades:\n- Atualizador interno');
      expect(info.publishedAt, DateTime.utc(2026, 12, 18, 10, 30));
      expect(info.hasUpdate, isTrue);
      expect(await storage.loadLastUpdateCheckAt(), fixedNow);
    });

    test('uses fallback APK URL when no .apk asset is present', () async {
      final service = AppUpdateService(
        storage: StorageService(),
        httpGet: (_) async => jsonEncode({
          'tag_name': 'v1.4.0',
          'draft': false,
          'prerelease': false,
          'body': 'Melhorias gerais',
          'assets': [],
        }),
      );

      final info = await service.checkForUpdate(force: true);

      expect(info, isNotNull);
      expect(info!.downloadUrl, AppUpdateService.fallbackApkDownloadUrl);
      expect(info.apkSizeBytes, isNull);
      expect(info.hasUpdate, isTrue);
    });

    test('ignores draft and prerelease entries', () async {
      final draftService = AppUpdateService(
        storage: StorageService(),
        httpGet: (_) async => jsonEncode({
          'tag_name': 'v1.5.0',
          'draft': true,
          'prerelease': false,
          'assets': [],
        }),
      );
      expect(await draftService.checkForUpdate(force: true), isNull);

      final prereleaseService = AppUpdateService(
        storage: StorageService(),
        httpGet: (_) async => jsonEncode({
          'tag_name': 'v1.5.0-beta.1',
          'draft': false,
          'prerelease': true,
          'assets': [],
        }),
      );
      expect(await prereleaseService.checkForUpdate(force: true), isNull);
    });

    test('sets hasUpdate to false when installed version is up to date',
        () async {
      final service = AppUpdateService(
        storage: StorageService(),
        httpGet: (_) async => jsonEncode({
          'tag_name': 'v1.3.2',
          'draft': false,
          'prerelease': false,
          'assets': [],
        }),
      );

      final info = await service.checkForUpdate(force: true);

      expect(info, isNotNull);
      expect(info!.hasUpdate, isFalse);
      expect(info.currentVersion, '1.3.2');
      expect(info.latestVersion, '1.3.2');
    });
  });

  group('AppUpdateService throttle & ignored version', () {
    String releaseJson(String tag) => jsonEncode({
          'tag_name': tag,
          'draft': false,
          'prerelease': false,
          'body': 'Release $tag',
          'assets': [],
        });

    test('throttles non-forced checks within 6 hours and allows forced checks',
        () async {
      var httpCalls = 0;
      var currentTime = DateTime.utc(2026, 12, 18, 10, 0);
      final storage = StorageService();
      final service = AppUpdateService(
        storage: storage,
        now: () => currentTime,
        httpGet: (_) async {
          httpCalls++;
          return releaseJson('v1.4.0');
        },
      );

      // First check hits the API.
      final first = await service.checkForUpdate();
      expect(first, isNotNull);
      expect(httpCalls, 1);

      // Within 6h with force: false -> skipped without calling HTTP.
      currentTime = currentTime.add(const Duration(hours: 5, minutes: 59));
      final throttled = await service.checkForUpdate(force: false);
      expect(throttled, isNull);
      expect(httpCalls, 1);

      // Within 6h with force: true -> bypasses throttle.
      final forced = await service.checkForUpdate(force: true);
      expect(forced, isNotNull);
      expect(httpCalls, 2);

      // After 6h with force: false -> hits API again.
      currentTime = currentTime.add(const Duration(hours: 6));
      final afterWindow = await service.checkForUpdate(force: false);
      expect(afterWindow, isNotNull);
      expect(httpCalls, 3);
    });

    test('suppresses ignored version unless force is true', () async {
      final storage = StorageService();
      final service = AppUpdateService(
        storage: storage,
        httpGet: (_) async => releaseJson('v1.4.0'),
      );

      await service.ignoreVersion('v1.4.0');

      // Non-forced check returns null for ignored version.
      expect(await service.checkForUpdate(force: false), isNull);

      // Forced check ignores the ignoredVersion preference and returns info.
      final forced = await service.checkForUpdate(force: true);
      expect(forced, isNotNull);
      expect(forced!.latestVersion, '1.4.0');
      expect(forced.hasUpdate, isTrue);

      // Clearing ignored version restores non-forced notification (after window).
      await service.clearIgnoredVersion();
      expect(await storage.loadIgnoredUpdateVersion(), isNull);
    });
  });

  group('AppUpdateService MethodChannel calls', () {
    test('invokes getInstalledVersion, canInstallPackages, and installApk',
        () async {
      final service = AppUpdateService(storage: StorageService());

      final version = await service.getInstalledVersion();
      expect(
        version,
        const InstalledAppVersion(versionName: '1.3.2', versionCode: 4),
      );

      final canInstall = await service.canInstallPackages();
      expect(canInstall, isTrue);

      final openedSettings = await service.openInstallPermissionSettings();
      expect(openedSettings, isTrue);

      final started = await service.startDownload('https://example.com/app.apk');
      expect(started, isTrue);

      final cancelled = await service.cancelDownload();
      expect(cancelled, isTrue);

      final installed =
          await service.installApk('/cache/app_updates/BaixaAi-update.apk');
      expect(installed, isTrue);

      expect(
        recordedCalls.map((c) => c.method).toList(),
        [
          'getInstalledVersion',
          'canInstallPackages',
          'openInstallPermissionSettings',
          'downloadUpdateApk',
          'cancelUpdateDownload',
          'installApk',
        ],
      );
      expect(
        recordedCalls[3].arguments,
        {'url': 'https://example.com/app.apk'},
      );
      expect(
        recordedCalls[5].arguments,
        {'filePath': '/cache/app_updates/BaixaAi-update.apk'},
      );
    });

    test('returns safe fallbacks when MethodChannel is unavailable', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);

      final service = AppUpdateService(storage: StorageService());

      expect(
        await service.getInstalledVersion(),
        const InstalledAppVersion(versionName: '0.0.0', versionCode: 0),
      );
      expect(await service.canInstallPackages(), isFalse);
      expect(await service.installApk('/tmp/a.apk'), isFalse);
    });
  });
}
