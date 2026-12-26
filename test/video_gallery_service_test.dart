import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/wrapped/animation/video_gallery_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('tripply/video_gallery');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('Save to gallery forwards path and display name', () async {
    MethodCall? received;
    messenger.setMockMethodCallHandler(channel, (call) async {
      received = call;
      return true;
    });
    const service = MethodChannelVideoGalleryService(channel: channel);
    final saved = await service.saveVideoToGallery(
      '/sandbox/wrappeds/abc.mp4',
      displayName: 'Tripply_Wrapped_2025.mp4',
    );
    expect(saved, isTrue);
    expect(received?.method, 'saveToGallery');
    final args = received?.arguments as Map<Object?, Object?>;
    expect(args['path'], '/sandbox/wrappeds/abc.mp4');
    expect(args['displayName'], 'Tripply_Wrapped_2025.mp4');
  });

  test('Save to gallery failures return false without throwing', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      return false;
    });
    const service = MethodChannelVideoGalleryService(channel: channel);
    expect(
      await service.saveVideoToGallery(
        '/sandbox/wrappeds/abc.mp4',
        displayName: 'abc.mp4',
      ),
      isFalse,
    );
    messenger.setMockMethodCallHandler(channel, null);
    expect(
      await service.saveVideoToGallery(
        '/sandbox/wrappeds/abc.mp4',
        displayName: 'abc.mp4',
      ),
      isFalse,
    );
  });

  test('Gallery file names are unique and end in mp4', () {
    final name = wrappedGalleryFileName(
      year: 2025,
      timestamp: DateTime(2025, 6, 12, 9, 5, 7),
    );
    expect(name, 'Tripply_Wrapped_2025_20250612_090507.mp4');
  });
}
