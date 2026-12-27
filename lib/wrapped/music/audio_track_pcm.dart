import 'dart:math' as math;
import 'dart:typed_data';
import '../../l10n/tripply_strings.dart';

/// Decoded PCM returned by the native audio decoders.
class DecodedAudio {
  const DecodedAudio({
    required this.sampleRate,
    required this.channels,
    required this.pcm16,
  });

  final int sampleRate;
  final int channels;

  /// Interleaved signed 16-bit little-endian PCM.
  final Uint8List pcm16;

  int get frameCount => channels > 0 ? pcm16.length ~/ (channels * 2) : 0;
}

/// Converts decoded PCM into the exact stereo 44.1 kHz 16-bit stream expected
/// by the video encoder, trimming or looping to fit the video duration.
abstract final class AudioTrackPcm {
  static const targetSampleRate = 44100;
  static const targetChannels = 2;
  static const fadeInDuration = Duration(milliseconds: 250);
  static const fadeOutDuration = Duration(milliseconds: 1000);

  static Uint8List build(
    DecodedAudio source, {
    required int totalSamples,
    Duration fadeIn = fadeInDuration,
    Duration fadeOut = fadeOutDuration,
  }) {
    if (totalSamples <= 0) return Uint8List(0);
    final channels = source.channels;
    final sourceRate = source.sampleRate;
    final frames = source.frameCount;
    if (sourceRate < 8000 || sourceRate > 192000) {
      throw ArgumentError.value(
        sourceRate,
        'sampleRate',
        tr('Frecuencia no válida'),
      );
    }
    if (channels < 1 || channels > 8) {
      throw ArgumentError.value(channels, 'channels', tr('Canales no válidos'));
    }
    if (frames <= 0) {
      throw ArgumentError(tr('El audio no contiene muestras.'));
    }

    final input = ByteData.sublistView(source.pcm16);
    final output = Uint8List(totalSamples * targetChannels * 2);
    final outData = ByteData.sublistView(output);

    double read(int frame, int channel) {
      final offset = (frame * channels + channel) * 2;
      return input.getInt16(offset, Endian.little).toDouble();
    }

    double leftAt(int frame) {
      if (channels == 1) return read(frame, 0);
      if (channels == 2) return read(frame, 0);
      final center = read(frame, 2) * .7071;
      final surround = channels > 4 ? read(frame, 4) * .5 : 0.0;
      return (read(frame, 0) + center + surround) / 2.2;
    }

    double rightAt(int frame) {
      if (channels == 1) return read(frame, 0);
      if (channels == 2) return read(frame, 1);
      final center = read(frame, 2) * .7071;
      final surround = channels > 5 ? read(frame, 5) * .5 : 0.0;
      return (read(frame, 1) + center + surround) / 2.2;
    }

    final sameRate = sourceRate == targetSampleRate;
    final ratio = sourceRate / targetSampleRate;
    final fadeInSamples = math.min(
      totalSamples,
      (fadeIn.inMicroseconds * targetSampleRate / 1000000).round(),
    );
    final fadeOutSamples = math.min(
      totalSamples,
      (fadeOut.inMicroseconds * targetSampleRate / 1000000).round(),
    );

    double cubic(double p0, double p1, double p2, double p3, double t) {
      final a = -.5 * p0 + 1.5 * p1 - 1.5 * p2 + .5 * p3;
      final b = p0 - 2.5 * p1 + 2 * p2 - .5 * p3;
      final c = -.5 * p0 + .5 * p2;
      return ((a * t + b) * t + c) * t + p1;
    }

    for (var i = 0; i < totalSamples; i++) {
      double left;
      double right;
      if (sameRate) {
        final frame = i % frames;
        left = leftAt(frame);
        right = rightAt(frame);
      } else {
        final position = i * ratio;
        final base = position.floor();
        final t = position - base;
        final f0 = (base - 1) % frames;
        final f1 = base % frames;
        final f2 = (base + 1) % frames;
        final f3 = (base + 2) % frames;
        left = cubic(leftAt(f0), leftAt(f1), leftAt(f2), leftAt(f3), t);
        right = cubic(rightAt(f0), rightAt(f1), rightAt(f2), rightAt(f3), t);
      }

      var gain = 1.0;
      if (i < fadeInSamples) {
        final t = i / fadeInSamples;
        gain *= t * t * (3 - 2 * t);
      }
      final remaining = totalSamples - 1 - i;
      if (remaining < fadeOutSamples) {
        final t = remaining / fadeOutSamples;
        gain *= t * t * (3 - 2 * t);
      }
      left *= gain;
      right *= gain;

      final leftSample = left.round().clamp(-32768, 32767);
      final rightSample = right.round().clamp(-32768, 32767);
      outData.setInt16(i * 4, leftSample, Endian.little);
      outData.setInt16(i * 4 + 2, rightSample, Endian.little);
    }
    return output;
  }
}
