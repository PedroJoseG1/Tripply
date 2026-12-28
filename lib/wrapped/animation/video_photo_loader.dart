import 'dart:typed_data';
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
    return await decodeVideoImage(bytes);
  } catch (_) {
    return null;
  }
}

Future<ui.Image> decodeVideoImage(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}
