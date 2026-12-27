import 'package:flutter/services.dart';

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
