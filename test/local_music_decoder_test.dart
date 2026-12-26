import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/wrapped/music/local_music_decoder.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('tripply/audio_decode');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('Parses native PCM decode responses and forwards arguments', () async {
    MethodCall? received;
    messenger.setMockMethodCallHandler(channel, (call) async {
      received = call;
      return {'sampleRate': 44100, 'channels': 2, 'pcm': Uint8List(16)};
    });
    final decoder = LocalMusicDecoder(channel: channel);
    final decoded = await decoder.decodeToPcm(
      '/tmp/song.mp3',
      maxDuration: const Duration(seconds: 5),
    );
    expect(received?.method, 'decodeToPcm');
    final args = received?.arguments as Map<Object?, Object?>;
    expect(args['path'], '/tmp/song.mp3');
    expect(args['maxSeconds'], 5.0);
    expect(decoded.sampleRate, 44100);
    expect(decoded.channels, 2);
    expect(decoded.frameCount, 4);
  });

  test('Surfaces platform decode errors', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(
        code: 'decode_audio',
        message: 'No se pudo leer el archivo de audio.',
      );
    });
    final decoder = LocalMusicDecoder(channel: channel);
    await expectLater(
      decoder.decodeToPcm(
        '/tmp/bad.mp3',
        maxDuration: const Duration(seconds: 3),
      ),
      throwsA(
        isA<LocalMusicDecodeException>().having(
          (error) => error.message,
          'message',
          contains('No se pudo leer'),
        ),
      ),
    );
  });

  test('Rejects malformed native responses', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      return {'sampleRate': 0, 'channels': 2, 'pcm': Uint8List(4)};
    });
    final decoder = LocalMusicDecoder(channel: channel);
    await expectLater(
      decoder.decodeToPcm(
        '/tmp/song.mp3',
        maxDuration: const Duration(seconds: 3),
      ),
      throwsA(isA<LocalMusicDecodeException>()),
    );
  });
}
