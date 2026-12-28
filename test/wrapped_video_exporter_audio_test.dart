import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/trips/trip.dart';
import 'package:tripply/wrapped/animation/journey_renderer.dart';
import 'package:tripply/wrapped/animation/journey_timeline.dart';
import 'package:tripply/wrapped/animation/world_map.dart';
import 'package:tripply/wrapped/animation/wrapped_video_exporter.dart';
import 'package:tripply/wrapped/travel_wrapped.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late WorldMap map;
  setUpAll(() async {
    map = await WorldMap.load();
  });

  JourneyRenderer createRenderer() {
    final trip = Trip(
      id: 'audio-export-test',
      destination: 'Mallorca',
      startDate: DateTime(2025, 6, 1),
      endDate: DateTime(2025, 6, 2),
      source: TripSource.manual,
    );
    final wrapped = TravelWrapped.create(year: 2025, confirmedTrips: [trip]);
    return JourneyRenderer(
      timeline: JourneyTimeline(wrapped: wrapped, map: map),
      map: map,
      photos: {},
    );
  }

  Future<(Directory, List<MethodCall>)> mockChannels(
    TestWidgetsFlutterBinding binding,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const pathProviderChannel = MethodChannel(
      'plugins.flutter.io/path_provider',
    );
    const encoderChannel = MethodChannel('flutter_quick_video_encoder/methods');
    final tempDirectory = Directory.systemTemp.createTempSync(
      'tripply_export_audio_',
    );
    final calls = <MethodCall>[];
    addTearDown(() {
      messenger.setMockMethodCallHandler(pathProviderChannel, null);
      messenger.setMockMethodCallHandler(encoderChannel, null);
      if (tempDirectory.existsSync()) {
        tempDirectory.deleteSync(recursive: true);
      }
    });
    messenger.setMockMethodCallHandler(
      pathProviderChannel,
      (_) async => tempDirectory.path,
    );
    messenger.setMockMethodCallHandler(encoderChannel, (call) async {
      calls.add(call);
      if (call.method == 'setup') {
        final arguments = call.arguments as Map<Object?, Object?>;
        final filepath = arguments['filepath'] as String;
        File(filepath).writeAsBytesSync(const [0, 1, 2, 3]);
      }
      return null;
    });
    return (tempDirectory, calls);
  }

  testWidgets('A clean export never reuses a watermarked MP4', (tester) async {
    await mockChannels(TestWidgetsFlutterBinding.instance);
    final renderer = createRenderer();
    addTearDown(renderer.dispose);
    final exporter = WrappedVideoExporter();
    final wrapped = renderer.timeline.wrapped;
    final original = await exporter.outputFile(wrapped);
    final clean = await exporter.outputFile(wrapped, showWatermark: false);
    expect(original.path, endsWith('/wrappeds/audio-export-test.mp4'));
    expect(
      clean.path,
      endsWith('/wrappeds/without-watermark/audio-export-test.mp4'),
    );
  });

  testWidgets(
    'Exporter writes a silent video when no audio is provided',
    (tester) async {
      final (_, calls) = await mockChannels(TestWidgetsFlutterBinding.instance);
      final renderer = createRenderer();
      try {
        final exported = await tester.runAsync(
          () => WrappedVideoExporter().export(
            renderer,
            onProgress: (_) {},
            isCancelled: () => false,
          ),
        );
        expect(exported, isNotNull);
        expect(exported!.existsSync(), isTrue);

        final setup = calls.firstWhere((call) => call.method == 'setup');
        final setupArgs = setup.arguments as Map<Object?, Object?>;
        expect(setupArgs['audioChannels'], 0);
        expect(setupArgs['sampleRate'], 0);
        expect(setupArgs['audioBitrate'], 0);
        expect(
          calls.where((call) => call.method == 'appendAudioFrame'),
          isEmpty,
        );
        expect(calls.last.method, 'finish');
      } finally {
        renderer.dispose();
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets(
    'Exporter muxes frame-aligned PCM when audio is provided',
    (tester) async {
      final (_, calls) = await mockChannels(TestWidgetsFlutterBinding.instance);
      final renderer = createRenderer();
      try {
        final frames = WrappedVideoExporter.frameCountFor(
          renderer.timeline.duration,
        );
        final pcm = Uint8List(
          WrappedVideoExporter.audioSampleCountFor(renderer.timeline.duration) *
              4,
        );
        for (var index = 0; index < frames; index++) {
          pcm[index * WrappedVideoExporter.audioFrameBytes] = index % 256;
        }
        final exported = await tester.runAsync(
          () => WrappedVideoExporter().export(
            renderer,
            audioPcm: pcm,
            onProgress: (_) {},
            isCancelled: () => false,
          ),
        );
        expect(exported, isNotNull);
        expect(exported!.existsSync(), isTrue);

        final setup = calls.firstWhere((call) => call.method == 'setup');
        final setupArgs = setup.arguments as Map<Object?, Object?>;
        expect(setupArgs['audioChannels'], 2);
        expect(setupArgs['sampleRate'], 44100);
        expect(setupArgs['audioBitrate'], 128000);

        final videoFrames = calls
            .where((call) => call.method == 'appendVideoFrame')
            .length;
        final audioFrames = calls
            .where((call) => call.method == 'appendAudioFrame')
            .toList();
        expect(videoFrames, frames);
        expect(audioFrames.length, frames);
        for (var index = 0; index < frames; index++) {
          final args = audioFrames[index].arguments as Map<Object?, Object?>;
          final chunk = args['rawPcm'] as Uint8List;
          expect(chunk.length, WrappedVideoExporter.audioFrameBytes);
          expect(chunk.first, index % 256);
        }
        expect(calls.last.method, 'finish');
      } finally {
        renderer.dispose();
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets(
    'Exporter rejects PCM that does not match the video length',
    (tester) async {
      final (_, _) = await mockChannels(TestWidgetsFlutterBinding.instance);
      final renderer = createRenderer();
      try {
        await tester.runAsync(() async {
          await expectLater(
            WrappedVideoExporter().export(
              renderer,
              audioPcm: Uint8List(8),
              onProgress: (_) {},
              isCancelled: () => false,
            ),
            throwsA(isA<StateError>()),
          );
        });
      } finally {
        renderer.dispose();
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
