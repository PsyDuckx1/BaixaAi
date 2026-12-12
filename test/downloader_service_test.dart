import 'package:baixa_ai/models/download_item.dart';
import 'package:baixa_ai/services/downloader_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const methodChannel = MethodChannel(DownloaderService.methodChannelName);

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(methodChannel, null);
  });

  test('envia startDownload, cancelDownload e updateYtdlp pelo MethodChannel',
      () async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(methodChannel, (call) async {
      calls.add(call);
      if (call.method == 'updateYtdlp') return 'DONE';
      return true;
    });

    final service = DownloaderService();

    await service.startDownload(
      id: 'dl-1',
      url: 'https://www.instagram.com/reel/abc/',
      format: MediaFormat.mp4,
      platform: 'Instagram',
    );
    await service.cancelDownload('dl-1');
    final updateResult = await service.updateYtdlp();

    expect(calls.length, 3);
    expect(calls[0].method, 'startDownload');
    expect(calls[0].arguments, {
      'id': 'dl-1',
      'url': 'https://www.instagram.com/reel/abc/',
      'format': 'mp4',
      'platform': 'Instagram',
      'shareOnly': false,
    });
    expect(calls[1].method, 'cancelDownload');
    expect(calls[1].arguments, {'id': 'dl-1'});
    expect(calls[2].method, 'updateYtdlp');
    expect(updateResult, 'DONE');
  });

  test('envia ensureYtdlpUpdated pelo MethodChannel', () async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(methodChannel, (call) async {
      calls.add(call);
      if (call.method == 'ensureYtdlpUpdated') return 'SKIPPED';
      return null;
    });

    final service = DownloaderService();
    final result = await service.ensureYtdlpUpdated();

    expect(calls.length, 1);
    expect(calls.first.method, 'ensureYtdlpUpdated');
    expect(result, 'SKIPPED');
  });

  test('envia métodos da bolinha flutuante pelo MethodChannel', () async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(methodChannel, (call) async {
      calls.add(call);
      if (call.method == 'hasOverlayPermission') return true;
      if (call.method == 'startFloatingBubble') return true;
      return true;
    });

    final service = DownloaderService();

    final hasPerm = await service.hasOverlayPermission();
    final started = await service.startFloatingBubble();
    await service.stopFloatingBubble();

    expect(hasPerm, isTrue);
    expect(started, isTrue);
    expect(calls.map((c) => c.method).toList(), [
      'hasOverlayPermission',
      'startFloatingBubble',
      'stopFloatingBubble',
    ]);
  });

  test('DownloadProgressEvent.fromMap converte progresso e campos', () {
    final event = DownloadProgressEvent.fromMap({
      'id': 'dl-2',
      'status': 'completed',
      'progress': 1.2,
      'etaSeconds': 0,
      'title': 'Video Teste',
      'filePath': '/storage/emulated/0/Download/BaixaAi/video.mp4',
    });

    expect(event.id, 'dl-2');
    expect(event.status, DownloadStatus.completed);
    expect(event.progress, 1.0);
    expect(event.etaSeconds, 0);
    expect(event.title, 'Video Teste');
    expect(
      event.filePath,
      '/storage/emulated/0/Download/BaixaAi/video.mp4',
    );
  });

  test('consulta e limpa cache temporário pelo MethodChannel', () async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(methodChannel, (call) async {
      calls.add(call);
      if (call.method == 'getTempCacheStats') {
        return {'fileCount': 3, 'totalBytes': 4096};
      }
      if (call.method == 'clearTempCache') {
        return 3;
      }
      return null;
    });

    final service = DownloaderService();
    final stats = await service.getTempCacheStats();
    final removed = await service.clearTempCache();

    expect(stats.fileCount, 3);
    expect(stats.totalBytes, 4096);
    expect(removed, 3);
    expect(calls.map((c) => c.method).toList(), [
      'getTempCacheStats',
      'clearTempCache',
    ]);
  });

  test('envia shareOnly, maxHeight, cleanup, promoteTempToGallery e shareTempFile',
      () async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(methodChannel, (call) async {
      calls.add(call);
      if (call.method == 'cleanupExpiredTempCache') return 2;
      if (call.method == 'promoteTempToGallery') {
        return {
          'id': 'dl-temp',
          'filePath': '/storage/emulated/0/Download/BaixaAi/video.mp4',
          'contentUri': 'content://media/external/downloads/123',
        };
      }
      if (call.method == 'shareTempFile') return true;
      return true;
    });

    final service = DownloaderService();
    await service.startDownload(
      id: 'dl-temp',
      url: 'https://www.tiktok.com/@u/video/1',
      format: MediaFormat.mp4,
      platform: 'TikTok',
      shareOnly: true,
      maxHeight: 720,
    );
    final cleaned = await service.cleanupExpiredTempCache();
    final shared = await service.shareTempFile(
      filePath: '/data/user/0/com.socialdownloader.app/cache/shared_temp/dl-temp/video.mp4',
      title: 'Video',
    );
    final promoted = await service.promoteTempToGallery('dl-temp');

    expect(calls[0].method, 'startDownload');
    expect(calls[0].arguments, {
      'id': 'dl-temp',
      'url': 'https://www.tiktok.com/@u/video/1',
      'format': 'mp4',
      'platform': 'TikTok',
      'shareOnly': true,
      'maxHeight': 720,
    });
    expect(cleaned, 2);
    expect(shared, isTrue);
    expect(promoted.id, 'dl-temp');
    expect(
      promoted.filePath,
      '/storage/emulated/0/Download/BaixaAi/video.mp4',
    );
    expect(promoted.contentUri, 'content://media/external/downloads/123');
  });

  test('DownloadProgressEvent.fromMap parseia shareOnly, expiresAt e contentUri',
      () {
    final event = DownloadProgressEvent.fromMap({
      'id': 'dl-temp-2',
      'status': 'completed',
      'progress': 1.0,
      'title': 'Clip',
      'filePath': '/cache/shared_temp/dl-temp-2/clip.mp4',
      'contentUri':
          'content://com.socialdownloader.app.fileprovider/shared_temp/dl-temp-2/clip.mp4',
      'shareOnly': true,
      'expiresAt': '2026-12-12T03:00:00.000Z',
    });

    expect(event.shareOnly, isTrue);
    expect(event.expiresAt, DateTime.utc(2026, 12, 12, 3, 0, 0));
    expect(
      event.contentUri,
      'content://com.socialdownloader.app.fileprovider/shared_temp/dl-temp-2/clip.mp4',
    );
  });

  test('fetchVideoInfo envia url pelo MethodChannel e ordena resoluções reais',
      () async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(methodChannel, (call) async {
      calls.add(call);
      if (call.method == 'fetchVideoInfo') {
        return {
          'title': 'Reel Vertical Teste',
          'thumbnailUrl': 'https://cdn.example.com/thumb.jpg',
          'durationSeconds': 95,
          'resolutions': [
            {'height': 360, 'estimatedBytes': 1572864},
            {'height': 576, 'estimatedBytes': 4404019},
            {'height': 480, 'estimatedBytes': 2936012},
          ],
        };
      }
      return null;
    });

    final service = DownloaderService();
    final preview =
        await service.fetchVideoInfo('https://www.instagram.com/reel/abc/');

    expect(calls.length, 1);
    expect(calls.first.method, 'fetchVideoInfo');
    expect(calls.first.arguments, {'url': 'https://www.instagram.com/reel/abc/'});
    expect(preview, isNotNull);
    expect(preview!.title, 'Reel Vertical Teste');
    expect(preview.thumbnailUrl, 'https://cdn.example.com/thumb.jpg');
    expect(preview.durationSeconds, 95);
    expect(preview.formattedDuration, '1:35');
    expect(preview.resolutions.map((r) => r.height).toList(), [576, 480, 360]);
    expect(preview.bestResolution?.label, '576p');
    expect(preview.bestResolution?.formattedSize, '4.2 MB');
  });
}
