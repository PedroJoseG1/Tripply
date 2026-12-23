import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/trips/trip.dart';
import 'package:tripply/wrapped/animation/journey_renderer.dart';
import 'package:tripply/wrapped/animation/journey_timeline.dart';
import 'package:tripply/wrapped/animation/world_map.dart';
import 'package:tripply/wrapped/travel_wrapped.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const madrid = GeoPoint(40.4168, -3.7038);
  const barcelona = GeoPoint(41.3874, 2.1686);
  const palma = GeoPoint(39.5696, 2.6502);
  const newYork = GeoPoint(40.7128, -74.0060);
  late WorldMap map;

  setUpAll(() async {
    map = await WorldMap.load();
  });

  test(
    'Offline map distinguishes land, short sea crossings, and long flights',
    () {
      expect(map.isLand(madrid), isTrue);
      expect(map.isLand(const GeoPoint(40, 3)), isFalse);
      expect(classifyTransport(madrid, barcelona, map), Transport.car);
      expect(classifyTransport(barcelona, palma, map), Transport.boat);
      expect(classifyTransport(madrid, newYork, map), Transport.plane);
    },
  );

  test(
    'Interpolation takes the short route across the international date line',
    () {
      final middle = interpolateLocation(
        const GeoPoint(10, 179),
        const GeoPoint(10, -179),
        .5,
      );
      expect(middle.longitude.abs(), closeTo(180, 0.0001));
    },
  );

  test(
    'Timeline preserves trip order, stops with unknown origins and missing coordinates',
    () {
      final trips = [
        Trip(
          id: 'route',
          destination: 'Mallorca',
          startDate: DateTime(2025, 5),
          endDate: DateTime(2025, 5, 3),
          source: TripSource.gallery,
          originPoint: madrid,
          stops: const [barcelona, palma],
        ),
        Trip(
          id: 'pin',
          destination: 'Nueva York',
          startDate: DateTime(2025, 7),
          endDate: DateTime(2025, 7, 2),
          source: TripSource.manual,
          stops: const [newYork],
        ),
        Trip(
          id: 'missing',
          destination: 'Sin coordenadas',
          startDate: DateTime(2025, 8),
          endDate: DateTime(2025, 8, 2),
          source: TripSource.manual,
          originPoint: madrid,
        ),
      ];
      final timeline = JourneyTimeline(
        wrapped: TravelWrapped.create(
          year: 2025,
          confirmedTrips: trips.reversed,
        ),
        map: map,
      );
      expect(timeline.scenes.map((scene) => scene.transport), [
        Transport.car,
        Transport.boat,
        null,
        null,
      ]);
      expect(timeline.scenes.last.to, isNull);
      expect(timeline.scenes[2].to?.label, newYork.label);
      expect(timeline.duration.inSeconds, 12);
      expect(timeline.at(1).scene.trip.id, 'missing');
      expect(timeline.at(1).progress, 1);
    },
  );

  testWidgets(
    'Renderer produces a portrait frame using the same offline map as the preview',
    (tester) async {
      final trip = Trip(
        id: 'trip',
        destination: 'Mallorca',
        startDate: DateTime(2025),
        endDate: DateTime(2025),
        source: TripSource.gallery,
        originPoint: barcelona,
        stops: const [palma],
      );
      final timeline = JourneyTimeline(
        wrapped: TravelWrapped.create(year: 2025, confirmedTrips: [trip]),
        map: map,
      );
      final renderer = JourneyRenderer(
        timeline: timeline,
        map: map,
        photos: {},
      );
      await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        renderer.paint(ui.Canvas(recorder), JourneyRenderer.size, .5);
        final picture = recorder.endRecording();
        final image = await picture.toImage(
          JourneyRenderer.width,
          JourneyRenderer.height,
        );
        final bytes = await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        expect(image.width, 720);
        expect(image.height, 1280);
        expect(bytes?.lengthInBytes, 720 * 1280 * 4);
        image.dispose();
        picture.dispose();
      });
      renderer.dispose();
    },
  );
}
