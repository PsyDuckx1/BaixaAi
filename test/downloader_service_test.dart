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
}
