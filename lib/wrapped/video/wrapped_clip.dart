import 'dart:typed_data';

/// A short, silent excerpt. Only the selected frames are kept in the app.
class WrappedClip {
  const WrappedClip({required this.frames, required this.revision});

  static const fps = 12;
  static const maxFrames = 2 * fps;

  final List<Uint8List> frames;
  final int revision;

  Duration get duration => Duration(
    microseconds: (frames.length * Duration.microsecondsPerSecond / fps)
        .round(),
  );
}
