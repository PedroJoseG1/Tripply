import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_quick_video_encoder/flutter_quick_video_encoder.dart';
import 'package:path_provider/path_provider.dart';

import '../travel_wrapped.dart';
import 'journey_renderer.dart';
import '../../l10n/tripply_strings.dart';

class VideoExportCancelled implements Exception {
  const VideoExportCancelled();
}

class WrappedVideoExporter {
  static const fps = 30;
  static const audioSampleRate = 44100;
  static const audioChannels = 2;
  static const samplesPerFrame = audioSampleRate ~/ fps;
  static const audioFrameBytes = samplesPerFrame * audioChannels * 2;
  static const _audioBitrate = 128000;
  static bool _encoding = false;

  static int frameCountFor(Duration duration) =>
      (duration.inMilliseconds * fps / 1000).round();

  static int audioSampleCountFor(Duration duration) =>
      frameCountFor(duration) * samplesPerFrame;

  Future<File> outputFile(
    TravelWrapped wrapped, {
    bool showWatermark = true,
    int? profileRevision,
    int? clipRevision,
  }) async {
    final directory = await getApplicationDocumentsDirectory();
    final id = wrapped.id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final folder = showWatermark ? 'wrappeds' : 'wrappeds/without-watermark';
    final suffix = profileRevision == null ? '' : '-profile-$profileRevision';
    final clips = clipRevision == null ? '' : '-clips-$clipRevision';
    return File('${directory.path}/$folder/$id$suffix$clips.mp4');
  }

  /// Renders the Wrapped video to an MP4.
  ///
  /// When [audioPcm] is provided it must already be frame-aligned stereo
  /// 16-bit PCM at [audioSampleRate] (see [audioSampleCountFor]).
  Future<File> export(
    JourneyRenderer renderer, {
    required void Function(double) onProgress,
    required bool Function() isCancelled,
    Uint8List? audioPcm,
  }) async {
    if (_encoding) throw StateError(tr('Ya se está exportando otro vídeo.'));
    _encoding = true;
    File? partial;
    var started = false;
    try {
      final output = await outputFile(
        renderer.timeline.wrapped,
        showWatermark: renderer.showWatermark,
        profileRevision: renderer.options.profile?.revision,
        clipRevision: renderer.timeline.clipRevision,
      );
      await output.parent.create(recursive: true);
      partial = File(
        '${output.path}.${DateTime.now().microsecondsSinceEpoch}.partial.mp4',
      );
      if (isCancelled()) throw const VideoExportCancelled();
      final frames = frameCountFor(renderer.timeline.duration);
      if (audioPcm != null) {
        if (audioSampleRate % fps != 0) {
          throw StateError(
            tr('Frecuencia de audio incompatible con el vídeo.'),
          );
        }
        if (audioPcm.length != frames * audioFrameBytes) {
          throw StateError(tr('La pista de audio no coincide con el vídeo.'));
        }
      }
      await FlutterQuickVideoEncoder.setLogLevel(LogLevel.none);
      await FlutterQuickVideoEncoder.setup(
        width: renderer.width,
        height: renderer.height,
        fps: fps,
        videoBitrate: 5000000,
        profileLevel: ProfileLevel.any,
        audioChannels: audioPcm != null ? audioChannels : 0,
        audioBitrate: audioPcm != null ? _audioBitrate : 0,
        sampleRate: audioPcm != null ? audioSampleRate : 0,
        filepath: partial.path,
      );
      started = true;
      int? preparedMoment;
      int? previousMoment;
      // Keep at most two frames in flight so Dart can paint the next frame
      // while the platform converts and feeds the previous one to MediaCodec.
      const maxFramesInFlight = 2;
      final pendingFrames = <_PendingFrame>[];
      Future<void> waitOldestPending() async {
        while (pendingFrames.length >= maxFramesInFlight) {
          await pendingFrames.removeAt(0).wait();
        }
      }

      try {
        for (var index = 0; index < frames; index++) {
          if (isCancelled()) throw const VideoExportCancelled();
          final time = index / (frames - 1);
          final frame = renderer.timeline.at(time);
          if (preparedMoment != frame.index) {
            await renderer.prepareMoment(frame.index);
            previousMoment = preparedMoment;
            preparedMoment = frame.index;
            renderer.retainMoments({
              frame.index,
              if (previousMoment != null) previousMoment,
            });
            if (isCancelled()) throw const VideoExportCancelled();
          }
          if (previousMoment != null) {
            final elapsedUs =
                (frame.moment.duration.inMicroseconds * frame.progress).round();
            if (elapsedUs >=
                JourneyRenderer.sceneTransitionDuration.inMicroseconds) {
              renderer.retainMoments({frame.index});
              previousMoment = null;
            }
          }
          final recorder = ui.PictureRecorder();
          final canvas = ui.Canvas(recorder);
          renderer.paint(canvas, renderer.size, time);
          final picture = recorder.endRecording();
          try {
            final image = await picture.toImage(
              renderer.width,
              renderer.height,
            );
            try {
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.rawRgba,
              );
              if (bytes == null) {
                throw StateError(tr('No se pudo renderizar un fotograma.'));
              }
              final List<Future<void>> calls = [
                FlutterQuickVideoEncoder.appendVideoFrame(
                  bytes.buffer.asUint8List(
                    bytes.offsetInBytes,
                    bytes.lengthInBytes,
                  ),
                ),
              ];
              if (audioPcm != null) {
                final start = index * audioFrameBytes;
                calls.add(
                  FlutterQuickVideoEncoder.appendAudioFrame(
                    audioPcm.sublist(start, start + audioFrameBytes),
                  ),
                );
              }
              pendingFrames.add(
                _PendingFrame(Future.wait<void>(calls).then((_) {})),
              );
              await waitOldestPending();
            } finally {
              image.dispose();
            }
          } finally {
            picture.dispose();
          }
          if (index % 5 == 0) onProgress((index + 1) / frames);
        }
        while (pendingFrames.isNotEmpty) {
          await pendingFrames.removeAt(0).wait();
        }
      } finally {
        // Consume any outstanding callbacks so errors never go unhandled.
        for (final pending in pendingFrames) {
          try {
            await pending.wait();
          } catch (_) {
            // The main export error (if any) is propagated separately.
          }
        }
      }
      started = false;
      await FlutterQuickVideoEncoder.finish();
      if (isCancelled()) throw const VideoExportCancelled();
      if (!await partial.exists() || await partial.length() == 0) {
        throw StateError(tr('El codificador no generó un vídeo.'));
      }
      final saved = await partial.rename(output.path);
      onProgress(1);
      return saved;
    } finally {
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

class _PendingFrame {
  _PendingFrame(Future<void> future) {
    future
        .then<void>(
          (_) {},
          onError: (Object error, StackTrace stack) {
            _error = error;
            _stack = stack;
          },
        )
        .whenComplete(() {
          if (!_done.isCompleted) _done.complete();
        });
  }

  final Completer<void> _done = Completer<void>();
  Object? _error;
  StackTrace? _stack;

  Future<void> wait() async {
    await _done.future;
    final error = _error;
    if (error != null) {
      Error.throwWithStackTrace(error, _stack ?? StackTrace.current);
    }
  }
}
