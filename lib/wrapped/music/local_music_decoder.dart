import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'audio_track_pcm.dart';
import '../../l10n/tripply_strings.dart';

class LocalMusicDecodeException implements Exception {
  const LocalMusicDecodeException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Asks the platform to decode a local audio file to 16-bit PCM.
class LocalMusicDecoder {
  LocalMusicDecoder({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('tripply/audio_decode');

  final MethodChannel _channel;

  /// Native decoders require a filesystem path. Keep the asset copy private
  /// to this export and release it even when decoding fails.
  Future<DecodedAudio> decodeAssetToPcm(
    String assetPath, {
    required Duration maxDuration,
  }) async {
    final data = await rootBundle.load(assetPath);
    final cache = await getTemporaryDirectory();
    final directory = await cache.createTemp('wrapped_audio_');
    final file = File('${directory.path}/track.mp3');
    try {
      await file.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      return await decodeToPcm(file.path, maxDuration: maxDuration);
    } finally {
      if (await file.exists()) await file.delete();
      await directory.delete();
    }
  }

  Future<DecodedAudio> decodeToPcm(
    String path, {
    required Duration maxDuration,
  }) async {
    final maxSeconds =
        maxDuration.inMicroseconds / Duration.microsecondsPerSecond;
    Object? result;
    try {
      result = await _channel.invokeMethod<Object?>('decodeToPcm', {
        'path': path,
        'maxSeconds': maxSeconds,
      });
    } on PlatformException catch (error) {
      throw LocalMusicDecodeException(
        error.message ?? tr('No se pudo leer el archivo de audio.'),
      );
    } on MissingPluginException {
      throw LocalMusicDecodeException(
        tr('La lectura de audio no está disponible en este dispositivo.'),
      );
    }
    if (result is! Map) {
      throw LocalMusicDecodeException(
        tr('La lectura de audio devolvió un resultado no válido.'),
      );
    }
    final sampleRate = result['sampleRate'];
    final channels = result['channels'];
    final pcm = result['pcm'];
    if (sampleRate is! num || channels is! num || pcm is! Uint8List) {
      throw LocalMusicDecodeException(
        tr('La lectura de audio devolvió datos incompletos.'),
      );
    }
    final rate = sampleRate.toInt();
    final channelCount = channels.toInt();
    if (rate < 8000 ||
        rate > 192000 ||
        channelCount < 1 ||
        channelCount > 8 ||
        pcm.isEmpty ||
        pcm.length % (channelCount * 2) != 0) {
      throw LocalMusicDecodeException(
        tr('El formato de audio no es compatible.'),
      );
    }
    return DecodedAudio(sampleRate: rate, channels: channelCount, pcm16: pcm);
  }
}
