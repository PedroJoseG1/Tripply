import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/trips/trip.dart';
import 'package:tripply/wrapped/animation/journey_renderer.dart';
import 'package:tripply/wrapped/animation/journey_timeline.dart';
import 'package:tripply/wrapped/animation/world_map.dart';
import 'package:tripply/wrapped/travel_wrapped.dart';
import 'package:tripply/wrapped/video/wrapped_video_format.dart';
import 'package:tripply/wrapped/video/wrapped_video_options.dart';

Future<ui.Image> _solidImage() async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, 90, 120),
    Paint()..color = const Color(0xFFAA5533),
  );
  canvas.drawCircle(
    const Offset(45, 60),
    24,
    Paint()..color = const Color(0xFFFFDDAA),
  );
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(90, 120);
  } finally {
    picture.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late WorldMap map;

  setUpAll(() async {
    map = await WorldMap.load();
  });

  testWidgets('Renderer paints every format with its exact dimensions', (
    tester,
  ) async {
    final wrapped = TravelWrapped.create(
      year: 2025,
      confirmedTrips: [
        Trip(
          id: 'format-test',
          destination: 'Mallorca',
          startDate: DateTime(2025, 6, 12),
          endDate: DateTime(2025, 6, 18),
          source: TripSource.gallery,
          originPoint: const GeoPoint(41.3874, 2.1686),
          stops: const [GeoPoint(39.5696, 2.6502)],
          photoIds: const ['p1', 'p2'],
        ),
      ],
    );
    final timeline = JourneyTimeline(wrapped: wrapped, map: map);
    await tester.runAsync(() async {
      for (final format in wrappedVideoFormats) {
        final renderer = JourneyRenderer(
          timeline: timeline,
          map: map,
          options: WrappedVideoOptions(formatId: format.id),
          photoLoader: (id) async => _solidImage(),
        );
        try {
          expect(renderer.width, format.width);
          expect(renderer.height, format.height);
          for (var index = 0; index < timeline.moments.length; index++) {
            await renderer.prepareMoment(index);
            renderer.retainMoments({index});
            final moment = timeline.moments[index];
            final time =
                (moment.start + moment.duration ~/ 2).inMicroseconds /
                timeline.duration.inMicroseconds;
            final recorder = ui.PictureRecorder();
            renderer.paint(ui.Canvas(recorder), renderer.size, time);
            final picture = recorder.endRecording();
            final image = await picture.toImage(format.width, format.height);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            expect(image.width, format.width);
            expect(image.height, format.height);
            expect(bytes?.lengthInBytes, format.width * format.height * 4);
            image.dispose();
            picture.dispose();
          }
        } finally {
          renderer.dispose();
        }
      }
    });
  });

  testWidgets('Changing format invalidates cached resources', (tester) async {
    final wrapped = TravelWrapped.create(
      year: 2025,
      confirmedTrips: [
        Trip(
          id: 'format-cache',
          destination: 'Roma',
          startDate: DateTime(2025, 4, 10),
          endDate: DateTime(2025, 4, 14),
          source: TripSource.manual,
          originPoint: const GeoPoint(41.3874, 2.1686),
          stops: const [GeoPoint(41.9028, 12.4964)],
        ),
      ],
    );
    final timeline = JourneyTimeline(wrapped: wrapped, map: map);
    final renderer = JourneyRenderer(timeline: timeline, map: map);
    try {
      await tester.runAsync(() async {
        await renderer.prepareMoment(1);
        expect(renderer.hasMomentResources(1), isTrue);
        renderer.updateOptions(
          const WrappedVideoOptions().withFormat('square'),
        );
        expect(renderer.hasMomentResources(1), isFalse);
        expect(renderer.width, 1080);
        expect(renderer.height, 1080);
        final bytes = await _renderToBytes(renderer);
        expect(bytes.length, 1080 * 1080 * 4);
        final revision = renderer.revision;
        renderer.showWatermark = false;
        expect(renderer.revision, greaterThan(revision));
        final clean = await _renderToBytes(renderer);
        expect(clean, isNot(equals(bytes)));
        renderer.showWatermark = true;
        expect(await _renderToBytes(renderer), equals(bytes));
      });
    } finally {
      renderer.dispose();
    }
  });
}

Future<Uint8List> _renderToBytes(JourneyRenderer renderer) async {
  final recorder = ui.PictureRecorder();
  renderer.paint(ui.Canvas(recorder), renderer.size, .1);
  final picture = recorder.endRecording();
  final image = await picture.toImage(renderer.width, renderer.height);
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}
