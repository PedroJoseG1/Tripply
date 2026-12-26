import 'package:flutter/services.dart';

/// Saves an exported Wrapped video into the device gallery.
abstract interface class VideoGalleryService {
  Future<bool> saveVideoToGallery(
    String videoPath, {
    required String displayName,
  });
}

class MethodChannelVideoGalleryService implements VideoGalleryService {
  const MethodChannelVideoGalleryService({
    MethodChannel channel = const MethodChannel('tripply/video_gallery'),
  }) : _channel = channel;

  final MethodChannel _channel;

  @override
  Future<bool> saveVideoToGallery(
    String videoPath, {
    required String displayName,
  }) async {
    try {
      final saved = await _channel.invokeMethod<bool>('saveToGallery', {
        'path': videoPath,
        'displayName': displayName,
      });
      return saved == true;
    } catch (_) {
      return false;
    }
  }
}

String wrappedGalleryFileName({
  required int year,
  required DateTime timestamp,
}) {
  String two(int value) => value.toString().padLeft(2, '0');
  final date = '${timestamp.year}${two(timestamp.month)}${two(timestamp.day)}';
  final time =
      '${two(timestamp.hour)}${two(timestamp.minute)}${two(timestamp.second)}';
  return 'Tripply_Wrapped_${year}_${date}_$time.mp4';
}
