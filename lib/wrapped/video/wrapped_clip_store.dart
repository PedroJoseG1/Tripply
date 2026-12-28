import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../travel_wrapped.dart';
import 'wrapped_clip.dart';
import 'wrapped_files.dart';

class WrappedClipStore {
  const WrappedClipStore();

  static const _codec = StandardMessageCodec();
  static const _channel = MethodChannel('tripply/video_clip');

  Future<File> _file(String wrappedId, String tripId) async {
    final root = await getApplicationDocumentsDirectory();
    final folder = WrappedFiles(root, wrappedId).clips;
    final trip = Uri.encodeComponent(tripId);
    return File('${folder.path}/$trip.clip');
  }

  Future<Map<String, WrappedClip>> load(TravelWrapped wrapped) async {
    final clips = <String, WrappedClip>{};
    for (final trip in wrapped.trips) {
      try {
        final file = await _file(wrapped.id, trip.id);
        if (!await file.exists()) continue;
        final data = await file.readAsBytes();
        final decoded = _codec.decodeMessage(ByteData.sublistView(data));
        if (decoded is! List || decoded.length != 2) continue;
        final frames = (decoded[1] as List).cast<Uint8List>();
        if (frames.length < 2 || frames.length > WrappedClip.maxFrames) {
          continue;
        }
        clips[trip.id] = WrappedClip(
          revision: decoded[0] as int,
          frames: frames,
        );
      } catch (_) {
        // A missing or unreadable clip leaves this trip's photos available.
      }
    }
    return clips;
  }

  Future<WrappedClip> importVideo(
    String wrappedId,
    String tripId,
    String path,
  ) async {
    final frames = await _channel.invokeListMethod<Uint8List>('extract', {
      'path': path,
      'fps': WrappedClip.fps,
      'maxFrames': WrappedClip.maxFrames,
    });
    if (frames == null ||
        frames.length < 2 ||
        frames.length > WrappedClip.maxFrames) {
      throw const FormatException('Invalid clip');
    }
    final clip = WrappedClip(
      frames: frames,
      revision: DateTime.now().microsecondsSinceEpoch,
    );
    final file = await _file(wrappedId, tripId);
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.${clip.revision}.tmp');
    final data = _codec.encodeMessage([clip.revision, frames])!;
    try {
      await temporary.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        flush: true,
      );
      await temporary.rename(file.path);
    } finally {
      if (await temporary.exists()) await temporary.delete();
    }
    return clip;
  }

  Future<void> remove(String wrappedId, String tripId) async {
    final file = await _file(wrappedId, tripId);
    if (await file.exists()) await file.delete();
  }
}
