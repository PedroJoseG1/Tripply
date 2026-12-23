import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

Future<Uint8List?> loadPhotoThumbnail(String id, int size) async {
  try {
    final asset = await AssetEntity.fromId(id);
    return await asset?.thumbnailDataWithSize(ThumbnailSize.square(size));
  } catch (_) {
    // Photos may have been deleted, moved to the cloud or become inaccessible.
    return null;
  }
}

class PhotoThumbnail extends StatefulWidget {
  const PhotoThumbnail({
    super.key,
    required this.id,
    this.size = 240,
    this.fit = BoxFit.cover,
  });

  final String id;
  final int size;
  final BoxFit fit;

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
            Icons.image_not_supported_outlined,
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
