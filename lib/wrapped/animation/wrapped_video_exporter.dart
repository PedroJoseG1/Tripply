import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_quick_video_encoder/flutter_quick_video_encoder.dart';
import 'package:path_provider/path_provider.dart';

import '../travel_wrapped.dart';
import 'journey_renderer.dart';
import 'journey_timeline.dart';

class VideoExportCancelled implements Exception {
  const VideoExportCancelled();
}

class WrappedVideoExporter {
  static const fps = 30;
  static bool _encoding = false;

  Future<File> outputFile(TravelWrapped wrapped) async {
    final directory = await getApplicationDocumentsDirectory();
    final id = wrapped.id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return File('${directory.path}/wrappeds/$id.mp4');
  }

  Future<File> export(
    JourneyRenderer renderer, {
    required void Function(double) onProgress,
    required bool Function() isCancelled,
  }) async {
    if (_encoding) throw StateError('Ya se está exportando otro vídeo.');
    _encoding = true;
    File? partial;
    ui.Image? mapBackground;
    JourneyScene? previousScene;
    var started = false;
    try {
      final output = await outputFile(renderer.timeline.wrapped);
      await output.parent.create(recursive: true);
      partial = File(
        '${output.path}.${DateTime.now().microsecondsSinceEpoch}.partial.mp4',
      );
      if (isCancelled()) throw const VideoExportCancelled();
      await FlutterQuickVideoEncoder.setLogLevel(LogLevel.none);
      await FlutterQuickVideoEncoder.setup(
        width: JourneyRenderer.width,
        height: JourneyRenderer.height,
        fps: fps,
        videoBitrate: 5000000,
        profileLevel: ProfileLevel.any,
        audioChannels: 0,
        audioBitrate: 0,
        sampleRate: 0,
        filepath: partial.path,
      );
      started = true;
      final frames = (renderer.timeline.duration.inMilliseconds * fps / 1000)
          .round();
      for (var index = 0; index < frames; index++) {
        if (isCancelled()) throw const VideoExportCancelled();
        final time = index / (frames - 1);
        final scene = renderer.timeline.at(time).scene;
        if (scene != previousScene) {
          mapBackground?.dispose();
          mapBackground = null;
          mapBackground = await renderer.prepareMapBackground(scene);
          previousScene = scene;
        }
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        renderer.paint(
          canvas,
          JourneyRenderer.size,
          time,
          mapBackground: mapBackground,
        );
        final picture = recorder.endRecording();
        try {
          final image = await picture.toImage(
            JourneyRenderer.width,
            JourneyRenderer.height,
          );
          try {
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            if (bytes == null) {
              throw StateError('No se pudo renderizar un fotograma.');
            }
            await FlutterQuickVideoEncoder.appendVideoFrame(
              bytes.buffer.asUint8List(
                bytes.offsetInBytes,
                bytes.lengthInBytes,
              ),
            );
          } finally {
            image.dispose();
          }
        } finally {
          picture.dispose();
        }
        if (index % 5 == 0) onProgress((index + 1) / frames);
      }
      started = false;
      await FlutterQuickVideoEncoder.finish();
      if (isCancelled()) throw const VideoExportCancelled();
      if (!await partial.exists() || await partial.length() == 0) {
        throw StateError('El codificador no generó un vídeo.');
      }
      final saved = await partial.rename(output.path);
      onProgress(1);
      return saved;
    } finally {
      mapBackground?.dispose();
      try {
        if (started) await FlutterQuickVideoEncoder.finish();
      } catch (_) {
        // The encoder may already have stopped after a failed frame.
      } finally {
        try {
          if (partial != null && await partial.exists()) await partial.delete();
        } finally {
          _encoding = false;
        }
      }
    }
  }
}
