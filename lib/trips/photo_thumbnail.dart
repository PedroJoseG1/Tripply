import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

const _maxCachedSmallThumbnails = 120;
final Map<String, Future<Uint8List?>> _smallThumbnailCache = {};

Future<Uint8List?> _loadPhotoThumbnail(String id, int size) async {
  try {
    final asset = await AssetEntity.fromId(id);
    return await asset?.thumbnailDataWithSize(ThumbnailSize.square(size));
  } catch (_) {
    // Photos may have been deleted, moved to the cloud or become inaccessible.
    return null;
  }
}

Future<Uint8List?> loadPhotoThumbnail(String id, int size) {
  // Small list thumbnails are reused across screens so reopening a list does
  // not hit the gallery again. Larger images keep the previous uncached path.
  if (size > 128) return _loadPhotoThumbnail(id, size);
  final key = '$id:$size';
  final cached = _smallThumbnailCache[key];
  if (cached != null) return cached;
  late final Future<Uint8List?> future;
  future = _loadPhotoThumbnail(id, size).then((bytes) {
    if (bytes == null && identical(_smallThumbnailCache[key], future)) {
      _smallThumbnailCache.remove(key);
    }
    return bytes;
  });
  _smallThumbnailCache[key] = future;
  if (_smallThumbnailCache.length > _maxCachedSmallThumbnails) {
    _smallThumbnailCache.remove(_smallThumbnailCache.keys.first);
  }
  return future;
}

class PhotoThumbnail extends StatefulWidget {
  const PhotoThumbnail({
    super.key,
    required this.id,
    this.size = 240,
    this.fit = BoxFit.cover,
    this.placeholderIcon = Icons.image_not_supported_outlined,
  });

  final String id;
  final int size;
  final BoxFit fit;
  final IconData placeholderIcon;

  @override
  State<PhotoThumbnail> createState() => _PhotoThumbnailState();
}

class _PhotoThumbnailState extends State<PhotoThumbnail> {
  late Future<Uint8List?> _image = _load();

  @override
  void didUpdateWidget(covariant PhotoThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id || oldWidget.size != widget.size) {
      _image = _load();
    }
  }

  Future<Uint8List?> _load() => loadPhotoThumbnail(widget.id, widget.size);

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
    future: _image,
    builder: (context, snapshot) {
      final bytes = snapshot.data;
      final colors = Theme.of(context).colorScheme;
      final placeholder = ColoredBox(
        color: colors.surfaceContainerHigh,
        child: Center(
          child: Icon(
            widget.placeholderIcon,
            color: colors.onSurfaceVariant,
          ),
        ),
      );
      if (snapshot.connectionState != ConnectionState.done) {
        return ColoredBox(
          color: colors.surfaceContainerHigh,
          child: Center(
            child: Icon(Icons.image_outlined, color: colors.onSurfaceVariant),
          ),
        );
      }
      if (bytes == null || bytes.isEmpty) return placeholder;
      return Image.memory(
        bytes,
        fit: widget.fit,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (context, error, stackTrace) => placeholder,
      );
    },
  );
}
