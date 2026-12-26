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
  const marseille = GeoPoint(43.2965, 5.3698);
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
      expect(classifyTransport(barcelona, marseille, map), Transport.car);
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
      // One map scene per trip, even when the trip visited several cities.
      expect(timeline.scenes.map((scene) => scene.transport), [
        Transport.car,
        Transport.plane,
        null,
      ]);
      expect(timeline.scenes.first.from?.distanceTo(madrid), closeTo(0, .0001));
      expect(timeline.scenes.first.to?.label, barcelona.label);
      expect(timeline.scenes[1].from?.distanceTo(barcelona), closeTo(0, .0001));
      expect(timeline.scenes[1].to?.label, newYork.label);
      expect(timeline.scenes.last.to, isNull);
      // Heat-map destinations accumulate trip by trip.
      expect(timeline.scenes[0].visitedDestinations, hasLength(1));
      expect(timeline.scenes[1].visitedDestinations, hasLength(2));
      expect(timeline.scenes[2].visitedDestinations, hasLength(2));
      expect(timeline.moments.map((moment) => moment.kind), [
        JourneyMomentKind.cover,
        JourneyMomentKind.timeline,
        JourneyMomentKind.route,
        JourneyMomentKind.destination,
        JourneyMomentKind.route,
        JourneyMomentKind.destination,
        JourneyMomentKind.route,
        JourneyMomentKind.destination,
        JourneyMomentKind.stats,
      ]);
      expect(
        timeline.duration,
        JourneyTimeline.coverDuration +
            JourneyTimeline.timelineDuration +
            JourneyTimeline.sceneDuration * 3 +
            JourneyTimeline.destinationFallbackDuration * 3 +
            JourneyTimeline.statsDuration,
      );
      final missingRoute = timeline.moments[6];
      expect(missingRoute.kind, JourneyMomentKind.route);
      expect(missingRoute.scene?.trip.id, 'missing');
      expect(missingRoute.scene?.to, isNull);
      expect(missingRoute.tripNumber, 3);
      final middle = missingRoute.start + missingRoute.duration ~/ 2;
      final normalized =
          middle.inMicroseconds / timeline.duration.inMicroseconds;
      final frame = timeline.at(normalized);
      expect(frame.index, 6);
      expect(frame.moment.scene?.trip.id, 'missing');
      expect(frame.progress, closeTo(.5, .001));
      expect(timeline.at(0).index, 0);
      expect(timeline.at(0).progress, 0);
      expect(timeline.at(1).index, timeline.moments.length - 1);
      expect(timeline.at(1).moment.kind, JourneyMomentKind.stats);
      expect(timeline.at(1).progress, 1);
    },
  );

  test('Timeline adds cover, photo montage and stats moments', () {
    final photoTrip = Trip(
      id: 'fotos',
      destination: 'Roma',
      startDate: DateTime(2025, 4, 10),
      endDate: DateTime(2025, 4, 14),
      source: TripSource.gallery,
      originPoint: madrid,
      stops: const [barcelona],
      photoIds: const ['p1', 'p2', 'p3', 'p4', 'p5'],
    );
    final timeline = JourneyTimeline(
      wrapped: TravelWrapped.create(year: 2025, confirmedTrips: [photoTrip]),
      map: map,
    );
    expect(timeline.moments.map((moment) => moment.kind), [
      JourneyMomentKind.cover,
      JourneyMomentKind.timeline,
      JourneyMomentKind.route,
      JourneyMomentKind.destination,
      JourneyMomentKind.stats,
    ]);
    final destination = timeline.moments[3];
    expect(destination.photoIds, ['p1', 'p2', 'p3', 'p4']);
    expect(destination.duration, JourneyTimeline.destinationPhotoDuration * 4);
    expect(destination.scene, isNotNull);
    expect(
      timeline.duration,
      JourneyTimeline.coverDuration +
          JourneyTimeline.timelineDuration +
          JourneyTimeline.sceneDuration +
          destination.duration +
          JourneyTimeline.statsDuration,
    );

    final manualTrip = Trip(
      id: 'manual',
      destination: 'Palma',
      startDate: DateTime(2025, 6, 1),
      endDate: DateTime(2025, 6, 2),
      source: TripSource.manual,
      originPoint: barcelona,
      stops: const [palma],
    );
    final manualTimeline = JourneyTimeline(
      wrapped: TravelWrapped.create(year: 2025, confirmedTrips: [manualTrip]),
      map: map,
    );
    final fallback = manualTimeline.moments.firstWhere(
      (moment) => moment.kind == JourneyMomentKind.destination,
    );
    expect(fallback.kind, JourneyMomentKind.destination);
    expect(fallback.photoIds, isEmpty);
    expect(fallback.duration, JourneyTimeline.destinationFallbackDuration);
  });

  test(
    'Three trips fit the 30-40 s budget and many trips use fewer photos',
    () {
      Trip trip(int index, {int photos = 4}) => Trip(
        id: 'trip-$index',
        destination: 'Destino $index',
        startDate: DateTime(2025, 1 + index),
        endDate: DateTime(2025, 1 + index, 3),
        source: TripSource.gallery,
        originPoint: madrid,
        stops: const [barcelona],
        photoIds: [for (var i = 0; i < photos; i++) 'trip-$index-p$i'],
      );

      final three = JourneyTimeline(
        wrapped: TravelWrapped.create(
          year: 2025,
          confirmedTrips: [trip(0), trip(1), trip(2)],
        ),
        map: map,
      );
      expect(
        three.moments.where((moment) => moment.kind == JourneyMomentKind.route),
        hasLength(3),
      );
      expect(three.duration.inSeconds, inInclusiveRange(30, 40));
      expect(
        three.moments
            .where((moment) => moment.kind == JourneyMomentKind.destination)
            .every((moment) => moment.photoIds.length == 3),
        isTrue,
      );
      expect(
        three.moments.every((moment) => moment.duration > Duration.zero),
        isTrue,
      );
      expect(three.moments.first.scene, isNull);

      final many = JourneyTimeline(
        wrapped: TravelWrapped.create(
          year: 2025,
          confirmedTrips: [for (var i = 0; i < 5; i++) trip(i)],
        ),
        map: map,
      );
      expect(many.duration.inSeconds, lessThanOrEqualTo(40));
      expect(
        many.moments
            .where((moment) => moment.kind == JourneyMomentKind.destination)
            .every((moment) => moment.photoIds.length == 2),
        isTrue,
      );
      expect(
        many.moments.every((moment) => moment.duration > Duration.zero),
        isTrue,
      );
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
        renderer.paint(ui.Canvas(recorder), renderer.size, .5);
        final picture = recorder.endRecording();
        final image = await picture.toImage(renderer.width, renderer.height);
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
