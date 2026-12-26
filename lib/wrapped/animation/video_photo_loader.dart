import 'dart:ui' as ui;

import 'package:photo_manager/photo_manager.dart';

typedef VideoPhotoLoader = Future<ui.Image?> Function(String photoId);

/// Loads a gallery photo sized for the 720×1280 Wrapped video.
Future<ui.Image?> loadVideoPhoto(String photoId) async {
  try {
    final asset = await AssetEntity.fromId(photoId);
    if (asset == null) return null;
    final bytes = await asset.thumbnailDataWithSize(
      const ThumbnailSize(720, 1280),
      quality: 85,
    );
    if (bytes == null || bytes.isEmpty) return null;
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      final frame = await codec.getNextFrame();
      return frame.image;
    } finally {
      codec.dispose();
    }
  } catch (_) {
    return null;
  }
}
