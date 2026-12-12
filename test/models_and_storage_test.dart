import 'package:baixa_ai/models/app_settings.dart';
import 'package:baixa_ai/models/download_item.dart';
import 'package:baixa_ai/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('AppSettings', () {
    test('usa valores padrão da v1.2', () {
      const settings = AppSettings();

      expect(settings.floatingBubbleEnabled, isFalse);
      expect(settings.defaultFormat, MediaFormat.mp4);
      expect(settings.autoDownloadOnShare, isTrue);
      expect(settings.themeMode, AppThemeMode.light);
      expect(settings.hasSeenTutorial, isFalse);
      expect(settings.defaultQuality, VideoQuality.best);
      expect(settings.defaultShareOnly, isFalse);
      expect(settings.saveDirectoryMode, SaveDirectoryMode.downloads);
      expect(settings.clipboardAutoDetect, isTrue);
    });

    test('mantém retrocompatibilidade com JSON antigo da v1.0', () {
      final legacy = AppSettings.fromJson({
        'floatingBubbleEnabled': true,
        'defaultFormat': 'audio',
        'autoDownloadOnShare': false,
      });

      expect(legacy.floatingBubbleEnabled, isTrue);
      expect(legacy.defaultFormat, MediaFormat.audio);
      expect(legacy.autoDownloadOnShare, isFalse);
      expect(legacy.themeMode, AppThemeMode.light);
      expect(legacy.hasSeenTutorial, isFalse);
      expect(legacy.defaultQuality, VideoQuality.best);
      expect(legacy.defaultShareOnly, isFalse);
      expect(legacy.saveDirectoryMode, SaveDirectoryMode.downloads);
      expect(legacy.clipboardAutoDetect, isTrue);
    });

    test('serializa e desserializa todos os campos corretamente', () {
      const original = AppSettings(
        floatingBubbleEnabled: true,
        defaultFormat: MediaFormat.mp4,
        autoDownloadOnShare: false,
        themeMode: AppThemeMode.dark,
        hasSeenTutorial: true,
        defaultQuality: VideoQuality.p720,
        defaultShareOnly: true,
        saveDirectoryMode: SaveDirectoryMode.movies,
        clipboardAutoDetect: false,
      );

      final json = original.toJson();
      expect(json['themeMode'], 'dark');
      expect(json['defaultQuality'], '720');
      expect(json['saveDirectoryMode'], 'movies');

      final restored = AppSettings.fromJson(json);
      expect(restored.floatingBubbleEnabled, isTrue);
      expect(restored.defaultFormat, MediaFormat.mp4);
      expect(restored.autoDownloadOnShare, isFalse);
      expect(restored.themeMode, AppThemeMode.dark);
      expect(restored.hasSeenTutorial, isTrue);
      expect(restored.defaultQuality, VideoQuality.p720);
      expect(restored.defaultShareOnly, isTrue);
      expect(restored.saveDirectoryMode, SaveDirectoryMode.movies);
      expect(restored.clipboardAutoDetect, isFalse);
    });

    test('faz fallback seguro para valores de enum inválidos', () {
      final restored = AppSettings.fromJson({
        'themeMode': 'invalido',
        'defaultQuality': '9999',
        'saveDirectoryMode': 'dcim',
      });

      expect(restored.themeMode, AppThemeMode.light);
      expect(restored.defaultQuality, VideoQuality.best);
      expect(restored.saveDirectoryMode, SaveDirectoryMode.downloads);
    });
  });

  group('DownloadItem', () {
    test('mantém retrocompatibilidade com JSON antigo da v1.0', () {
      final item = DownloadItem.fromJson({
        'id': 'dl-legacy',
        'url': 'https://x.com/user/status/1',
        'title': 'Tweet antigo',
        'platform': 'X',
        'format': 'mp4',
        'status': 'completed',
        'progress': 1.0,
        'filePath': '/storage/Download/BaixaAi/tweet.mp4',
        'createdAt': '2026-01-01T12:00:00.000Z',
      });

      expect(item.id, 'dl-legacy');
      expect(item.shareOnly, isFalse);
      expect(item.expiresAt, isNull);
      expect(item.qualityLabel, isNull);
      expect(item.thumbnailUrl, isNull);
      expect(item.durationSeconds, isNull);
      expect(item.isExpired(), isFalse);
    });

    test('serializa e desserializa novos campos opcionais da v1.2', () {
      final createdAt = DateTime.utc(2026, 6, 1, 10, 0);
      final expiresAt = DateTime.utc(2026, 6, 1, 11, 0);
      final item = DownloadItem(
        id: 'dl-temp',
        url: 'https://www.instagram.com/reel/xyz/',
        title: 'Reel teste',
        platform: 'Instagram',
        format: MediaFormat.mp4,
        status: DownloadStatus.completed,
        progress: 1.0,
        createdAt: createdAt,
        filePath: 'content://com.socialdownloader.app.fileprovider/shared_temp/dl-temp/video.mp4',
        shareOnly: true,
        expiresAt: expiresAt,
        qualityLabel: '720p',
        thumbnailUrl: 'https://cdn.example.com/thumb.jpg',
        durationSeconds: 42,
      );

      final restored = DownloadItem.fromJson(item.toJson());
      expect(restored.shareOnly, isTrue);
      expect(restored.expiresAt, expiresAt);
      expect(restored.qualityLabel, '720p');
      expect(restored.thumbnailUrl, 'https://cdn.example.com/thumb.jpg');
      expect(restored.durationSeconds, 42);
      expect(restored.isExpired(DateTime.utc(2026, 6, 1, 10, 30)), isFalse);
      expect(restored.isExpired(DateTime.utc(2026, 6, 1, 11, 0)), isTrue);

      final promoted = restored.copyWith(
        shareOnly: false,
        clearExpiresAt: true,
        clearQualityLabel: true,
        clearThumbnailUrl: true,
        clearDurationSeconds: true,
      );
      expect(promoted.shareOnly, isFalse);
      expect(promoted.expiresAt, isNull);
      expect(promoted.qualityLabel, isNull);
      expect(promoted.thumbnailUrl, isNull);
      expect(promoted.durationSeconds, isNull);
    });
  });

  group('StorageService', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('persiste e recarrega AppSettings, DownloadItem e última atualização',
        () async {
      final storage = StorageService();
      const settings = AppSettings(
        floatingBubbleEnabled: true,
        themeMode: AppThemeMode.dark,
        hasSeenTutorial: true,
        defaultQuality: VideoQuality.p1080,
        defaultShareOnly: true,
        saveDirectoryMode: SaveDirectoryMode.movies,
        clipboardAutoDetect: false,
      );

      await storage.saveSettings(settings);
      final loadedSettings = await storage.loadSettings(reload: true);
      expect(loadedSettings.themeMode, AppThemeMode.dark);
      expect(loadedSettings.defaultQuality, VideoQuality.p1080);
      expect(loadedSettings.defaultShareOnly, isTrue);
      expect(loadedSettings.saveDirectoryMode, SaveDirectoryMode.movies);
      expect(loadedSettings.clipboardAutoDetect, isFalse);
      expect(loadedSettings.hasSeenTutorial, isTrue);

      final now = DateTime.utc(2026, 6, 1, 14, 30);
      await storage.saveLastYtdlpUpdate(now);
      final loadedUpdate = await storage.loadLastYtdlpUpdate(reload: true);
      expect(loadedUpdate, now);

      final item = DownloadItem(
        id: 'dl-1',
        url: 'https://youtu.be/abc123',
        title: 'Vídeo curto',
        platform: 'YouTube',
        format: MediaFormat.mp4,
        status: DownloadStatus.completed,
        progress: 1.0,
        createdAt: now,
        shareOnly: true,
        expiresAt: now.add(const Duration(hours: 1)),
        qualityLabel: 'Melhor',
        durationSeconds: 18,
      );
      await storage.upsertDownload(item);
      final items = await storage.loadDownloads(reload: true);
      expect(items, hasLength(1));
      expect(items.first.shareOnly, isTrue);
      expect(items.first.qualityLabel, 'Melhor');
      expect(items.first.durationSeconds, 18);
    });
  });
}
