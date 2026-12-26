import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/wrapped/music/audio_track_pcm.dart';

DecodedAudio _constantAudio({
  required int frames,
  required int channels,
  int sampleRate = 44100,
  int value = 10000,
}) {
  final data = ByteData(frames * channels * 2);
  for (var frame = 0; frame < frames; frame++) {
    for (var channel = 0; channel < channels; channel++) {
      data.setInt16((frame * channels + channel) * 2, value, Endian.little);
    }
  }
  return DecodedAudio(
    sampleRate: sampleRate,
    channels: channels,
    pcm16: data.buffer.asUint8List(),
  );
}

int _sampleAt(Uint8List pcm, int frame, int channel) =>
    ByteData.sublistView(pcm).getInt16(frame * 4 + channel * 2, Endian.little);

void main() {
  test('Builds stereo 44.1 kHz PCM with exact frame count and fades', () {
    final source = _constantAudio(frames: 44100, channels: 2, value: 12000);
    const totalSamples = 44100 * 4;
    final pcm = AudioTrackPcm.build(source, totalSamples: totalSamples);
    expect(pcm.length, totalSamples * 2 * 2);
    expect(_sampleAt(pcm, 0, 0), 0);
    expect(_sampleAt(pcm, totalSamples - 1, 1), 0);
    final middle = _sampleAt(pcm, totalSamples ~/ 2, 0);
    expect(middle, closeTo(12000, 2));
  });

  test('Trims audio longer than the video', () {
    final source = _constantAudio(frames: 44100 * 3, channels: 2, value: 9000);
    const totalSamples = 44100;
    final pcm = AudioTrackPcm.build(
      source,
      totalSamples: totalSamples,
      fadeIn: Duration.zero,
      fadeOut: Duration.zero,
    );
    expect(pcm.length, totalSamples * 4);
    expect(_sampleAt(pcm, 0, 0), 9000);
    expect(_sampleAt(pcm, totalSamples - 1, 1), 9000);
  });

  test('Loops audio shorter than the video', () {
    const sourceFrames = 1000;
    final sourceData = ByteData(sourceFrames * 2 * 2);
    for (var frame = 0; frame < sourceFrames; frame++) {
      final value = (frame * 10).clamp(-32768, 32767);
      sourceData.setInt16(frame * 4, value, Endian.little);
      sourceData.setInt16(frame * 4 + 2, -value, Endian.little);
    }
    final source = DecodedAudio(
      sampleRate: 44100,
      channels: 2,
      pcm16: sourceData.buffer.asUint8List(),
    );
    final pcm = AudioTrackPcm.build(
      source,
      totalSamples: 3500,
      fadeIn: Duration.zero,
      fadeOut: Duration.zero,
    );
    expect(_sampleAt(pcm, 1000, 0), 0);
    expect(_sampleAt(pcm, 1500, 0), 5000);
    expect(_sampleAt(pcm, 2500, 0), 5000);
    expect(_sampleAt(pcm, 2999, 0), 9990);
    expect(_sampleAt(pcm, 3500 - 1, 0), 4990);
    expect(_sampleAt(pcm, 1000, 1), 0);
    expect(_sampleAt(pcm, 1500, 1), -5000);
  });

  test('Duplicates mono audio into both stereo channels', () {
    final source = _constantAudio(frames: 44100, channels: 1, value: 7000);
    final pcm = AudioTrackPcm.build(
      source,
      totalSamples: 4410,
      fadeIn: Duration.zero,
      fadeOut: Duration.zero,
    );
    expect(_sampleAt(pcm, 100, 0), 7000);
    expect(_sampleAt(pcm, 100, 1), 7000);
  });

  test('Resamples 48 kHz audio to 44.1 kHz without clipping', () {
    const sourceRate = 48000;
    const frequency = 440.0;
    const sourceFrames = 4800;
    final sourceData = ByteData(sourceFrames * 2);
    for (var frame = 0; frame < sourceFrames; frame++) {
      final value =
          (math.sin(2 * math.pi * frequency * frame / sourceRate) * 20000)
              .round();
      sourceData.setInt16(frame * 2, value, Endian.little);
    }
    final source = DecodedAudio(
      sampleRate: sourceRate,
      channels: 1,
      pcm16: sourceData.buffer.asUint8List(),
    );
    final pcm = AudioTrackPcm.build(
      source,
      totalSamples: 4410,
      fadeIn: Duration.zero,
      fadeOut: Duration.zero,
    );
    expect(pcm.length, 4410 * 4);
    var peak = 0;
    var energy = 0.0;
    for (var frame = 0; frame < 4410; frame++) {
      final value = _sampleAt(pcm, frame, 0);
      peak = math.max(peak, value.abs());
      energy += value * value;
    }
    expect(peak, greaterThan(15000));
    expect(peak, lessThanOrEqualTo(32767));
    expect(energy, greaterThan(1e8));
    // Left and right should match for a mono source.
    expect(_sampleAt(pcm, 123, 0), _sampleAt(pcm, 123, 1));
  });

  test('Rejects empty audio', () {
    final source = DecodedAudio(
      sampleRate: 44100,
      channels: 2,
      pcm16: Uint8List(0),
    );
    expect(
      () => AudioTrackPcm.build(source, totalSamples: 100),
      throwsArgumentError,
    );
  });
}
