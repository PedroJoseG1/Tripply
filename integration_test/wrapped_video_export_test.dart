import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tripply/trips/trip.dart';
import 'package:tripply/wrapped/animation/journey_renderer.dart';
import 'package:tripply/wrapped/animation/journey_timeline.dart';
import 'package:tripply/wrapped/animation/world_map.dart';
import 'package:tripply/wrapped/animation/wrapped_video_exporter.dart';
import 'package:tripply/wrapped/travel_wrapped.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  JourneyRenderer buildRenderer(WorldMap map, String id) {
    final trip = Trip(
      id: id,
      destination: 'Mallorca',
      startDate: DateTime(2025, 6, 1),
      endDate: DateTime(2025, 6, 2),
      source: TripSource.manual,
      originPoint: const GeoPoint(41.3874, 2.1686),
      stops: const [GeoPoint(39.5696, 2.6502)],
    );
    final wrapped = TravelWrapped.create(year: 2025, confirmedTrips: [trip]);
    return JourneyRenderer(
      timeline: JourneyTimeline(wrapped: wrapped, map: map),
      map: map,
      photos: {},
    );
  }

  testWidgets('Native export creates a portrait H.264 MP4', (tester) async {
    final map = await WorldMap.load();
    final renderer = buildRenderer(map, 'encoder-test');
    try {
      final file = await WrappedVideoExporter().export(
        renderer,
        onProgress: (_) {},
        isCancelled: () => false,
      );
      try {
        final bytes = await file.readAsBytes();
        expect(bytes.length, greaterThan(1024));
        expect(String.fromCharCodes(bytes.sublist(4, 8)), 'ftyp');
        final data = ByteData.sublistView(bytes);
        var portraitAvc = false;
        for (var index = 4; index + 32 < bytes.length; index++) {
          if (bytes[index] == 97 &&
              bytes[index + 1] == 118 &&
              bytes[index + 2] == 99 &&
              bytes[index + 3] == 49) {
            if (data.getUint16(index + 28) == JourneyRenderer.width &&
                data.getUint16(index + 30) == JourneyRenderer.height) {
              portraitAvc = true;
              break;
            }
          }
        }
        expect(
          portraitAvc,
          isTrue,
          reason: 'MP4 must contain a 720×1280 AVC video sample entry',
        );
      } finally {
        await file.delete();
      }
    } finally {
      renderer.dispose();
    }
  });

  testWidgets('Native export muxes local audio PCM into the MP4', (
    tester,
  ) async {
    final map = await WorldMap.load();
    final renderer = buildRenderer(map, 'encoder-audio-test');
    try {
      final totalSamples = WrappedVideoExporter.audioSampleCountFor(
        renderer.timeline.duration,
      );
      final pcm = Uint8List(totalSamples * 4);
      final file = await WrappedVideoExporter().export(
        renderer,
        audioPcm: pcm,
        onProgress: (_) {},
        isCancelled: () => false,
      );
      try {
        final bytes = await file.readAsBytes();
        expect(bytes.length, greaterThan(1024));
        // AAC audio sample entries are stored as an `mp4a` box.
        var hasAudioTrack = false;
        for (var index = 0; index + 4 <= bytes.length; index++) {
          if (bytes[index] == 0x6D &&
              bytes[index + 1] == 0x70 &&
              bytes[index + 2] == 0x34 &&
              bytes[index + 3] == 0x61) {
            hasAudioTrack = true;
            break;
          }
        }
        expect(
          hasAudioTrack,
          isTrue,
          reason: 'MP4 must contain an AAC audio track for the local file',
        );
      } finally {
        await file.delete();
      }
    } finally {
      renderer.dispose();
    }
  });
}
