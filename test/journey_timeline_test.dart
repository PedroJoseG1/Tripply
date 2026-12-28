import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/trips/trip.dart';
import 'package:tripply/trips/trip_path.dart';
import 'package:tripply/wrapped/animation/globe_flight.dart';
import 'package:tripply/wrapped/animation/journey_overview.dart';
import 'package:tripply/wrapped/animation/journey_track.dart'
    show JourneyCamera, JourneyTrack;
import 'package:tripply/wrapped/animation/journey_renderer.dart';
import 'package:tripply/wrapped/animation/journey_timeline.dart';
import 'package:tripply/wrapped/animation/world_map.dart';
import 'package:tripply/wrapped/travel_wrapped.dart';
import 'package:tripply/wrapped/video/wrapped_clip.dart';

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
    'Saved bus and train choices override automatic route classification',
    () {
      final wrapped = TravelWrapped.create(
        year: 2025,
        confirmedTrips: [
          for (final transport in [TripTransport.bus, TripTransport.train])
            Trip(
              id: transport.name,
              destination: 'París',
              startDate: DateTime(2025, transport.index),
              endDate: DateTime(2025, transport.index, 2),
              source: TripSource.manual,
              originPoint: madrid,
              stops: const [marseille],
              transportOverride: transport,
            ),
        ],
      );
      final timeline = JourneyTimeline(
        wrapped: TravelWrapped.fromJson(wrapped.toJson()),
        map: map,
      );
      expect(timeline.scenes.map((scene) => scene.transport), [
        Transport.bus,
        Transport.train,
      ]);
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
    'Camera centers the vehicle and its map location across the date line',
    () {
      final track = JourneyTrack(
        TripPath.stops(const [
          GeoPoint(40, 179),
          GeoPoint(41, -179),
          GeoPoint(42, -175),
        ]),
        Transport.plane,
      );
      const area = ui.Rect.fromLTWH(28, 218, 664, 760);
      for (final progress in [0.0, .1, track.stopProgress(1), .6, 1.0]) {
        final camera = JourneyCamera.follow(track, progress, 100);
        final position = camera.pose!.position;
        final marker = camera.pathOffset(area) + position * camera.scale;
        expect((marker - area.center).distance, lessThan(.0001));
        final world = GeoPoint(-position.dy, wrapLongitude(position.dx));
        expect(
          (camera.project(world, area) - marker).distance,
          lessThan(.0001),
        );
      }
      final stop = JourneyCamera.follow(track, track.stopProgress(1), 100);
      expect(stop.center.latitude, closeTo(41, .0001));
      expect(stop.center.longitude, closeTo(-179, .0001));
    },
  );

  test(
    'The globe hides the far side and projects the aircraft at its center',
    () {
      final flight = GlobeFlight(
        TripPath.stops(const [
          GeoPoint(0, 0),
          GeoPoint(0, 120),
          GeoPoint(0, -120),
          GeoPoint(0, 0),
        ]),
      );
      final departure = flight.frameAt(0);
      expect(departure.stops.first, ui.Offset.zero);
      expect(departure.stops[1], isNull);
      expect(departure.stops[2], isNull);
      // Two separated visible arcs must not be joined through the hidden side.
      expect(departure.planned.computeMetrics(), hasLength(2));
      for (var i = 0; i <= 30; i++) {
        final frame = flight.frameAt(i / 30);
        expect(
          frame.view.project(frame.view.center)!.distance,
          lessThan(.00001),
        );
        for (final path in [frame.planned, frame.travelled]) {
          for (final segment in path.computeMetrics()) {
            for (var j = 0; j <= 10; j++) {
              final tangent = segment.getTangentForOffset(
                segment.length * j / 10,
              )!;
              expect(tangent.position.distance, lessThanOrEqualTo(1.00001));
            }
          }
        }
      }
    },
  );

  test(
    'Every flight stop arrives at the center, including across the date line',
    () {
      final flight = GlobeFlight(
        TripPath.stops(const [
          GeoPoint(55, 170),
          GeoPoint(64, -175),
          GeoPoint(51, -125),
        ]),
      );
      for (var i = 0; i < 3; i++) {
        final frame = flight.frameAt(flight.stopProgress(i));
        expect(frame.stops[i]!.distance, lessThan(.00001));
        expect(frame.direction.distance, closeTo(1, .00001));
      }
      final crossing = flight.frameAt(flight.stopProgress(1) / 2);
      expect(crossing.view.center.x, lessThan(0));
    },
  );

  test('The vehicle pauses at the intermediate stop on a return journey', () {
    final track = JourneyTrack(
      TripPath.stops(const [
        GeoPoint(40, 179),
        GeoPoint(40, -179),
        GeoPoint(40, 179),
      ]),
      Transport.train,
    );
    expect(track.bounds.width, closeTo(2, .001));
    expect(track.legProgress(1, 0), 0);
    expect(track.legProgress(1, 1), .5);
    expect(track.legProgress(2, 0), .5);
    expect(track.legProgress(2, 1), 1);
    final midway = track.metric!.getTangentForOffset(
      track.metric!.length * .5,
    )!;
    expect(midway.position, track.stops[1]);
  });

  test('Photos interrupt the route at the matching stop and resume there', () {
    final trip = Trip(
      id: 'stops',
      destination: 'Mallorca',
      startDate: DateTime(2025, 5),
      endDate: DateTime(2025, 5, 3),
      source: TripSource.gallery,
      originPoint: madrid,
      stops: const [palma, barcelona],
      itinerary: const [barcelona, palma],
      photoIds: const ['bcn', 'bcn-hidden', 'palma', 'unknown'],
      coverPhotoId: 'palma',
      excludedPhotoIds: const ['bcn-hidden'],
      photoPositions: [
        PhotoPosition(id: 'bcn', date: DateTime(2025, 5), location: barcelona),
        PhotoPosition(
          id: 'bcn-hidden',
          date: DateTime(2025, 5),
          location: barcelona,
        ),
        PhotoPosition(id: 'palma', date: DateTime(2025, 5, 2), location: palma),
      ],
      confirmedPhotos: [
        ConfirmedPhoto(
          id: 'confirmed',
          date: DateTime(2025, 5, 2),
          location: barcelona,
          source: ConfirmedPhotoSource.timeline,
        ),
      ],
    );
    final saved = TravelWrapped.create(year: 2025, confirmedTrips: [trip]);
    final timeline = JourneyTimeline(
      wrapped: TravelWrapped.fromJson(saved.toJson()),
      map: map,
    );
    final moments = timeline.moments;
    expect(timeline.scenes, hasLength(1));
    expect(moments[2].kind, JourneyMomentKind.route);
    expect(moments[3].kind, JourneyMomentKind.destination);
    expect(moments[3].photoIds, ['bcn', 'confirmed']);
    expect(moments[4].kind, JourneyMomentKind.route);
    expect(moments[5].photoIds, ['palma']);
    expect(moments[6].photoIds, ['unknown']);
    expect(moments[6].stopIndex, isNull);
    expect(moments[2].routeProgress(1), moments[3].arrivalProgress);
    // The sea leg starts at its own coastal pin after the photos in Barcelona.
    expect(moments[4].transport, Transport.boat);
    expect(moments[4].routeProgress(0), 0);
    expect(map.isLand(moments[4].view.path.points.first), isFalse);
    expect(map.isLand(moments[4].view.path.points.last), isFalse);
    expect(moments[4].routeProgress(1), 1);
  });

  test('A transfer keeps the stop photos and switches from rail to globe', () {
    final trip = Trip(
      id: 'transfer',
      originPoint: madrid,
      destination: 'Palma',
      stops: const [barcelona, palma],
      startDate: DateTime(2025, 6, 1),
      endDate: DateTime(2025, 6, 2),
      source: TripSource.gallery,
      transportOverride: TripTransport.car,
      photoIds: const ['bcn', 'palma'],
      photoPositions: [
        PhotoPosition(
          id: 'bcn',
          date: DateTime(2025, 6, 1),
          location: barcelona,
        ),
        PhotoPosition(id: 'palma', date: DateTime(2025, 6, 2), location: palma),
      ],
    );
    final wrapped = TravelWrapped(
      id: 'multi',
      year: 2025,
      createdAt: DateTime(2025),
      trips: [trip],
      legTransports: const {
        'transfer': [Transport.train, Transport.plane],
      },
      recordedPaths: {
        'transfer': TripPath(
          const [madrid, GeoPoint(41.65, -0.88), barcelona, palma],
          const [0, 2, 3],
        ),
      },
    );
    final timeline = JourneyTimeline(
      wrapped: TravelWrapped.fromJson(wrapped.toJson()),
      map: map,
    );
    final moments = timeline.moments;
    expect(timeline.scenes, hasLength(1));
    expect(moments[2].transport, Transport.train);
    expect(moments[2].view.path.points, hasLength(3));
    expect(moments[2].view.flight, isNull);
    expect(moments[3].photoIds, ['bcn']);
    expect(moments[3].view, same(moments[2].view));
    expect(moments[4].transport, Transport.plane);
    expect(moments[4].view.flight, isNotNull);
    expect(moments[4].view.path.points.first.label, barcelona.label);
    expect(moments[4].routeProgress(0), 0);
    expect(moments[5].photoIds, ['palma']);
    expect(moments[5].view, same(moments[4].view));
    final overview = JourneyOverview(timeline);
    expect(overview.routes, hasLength(2));
    expect(overview.routes.first.points[1].label, '41.650, -0.880');
    expect(overview.routes.last.points.length, greaterThan(2));
    expect(overview.routes.last.stops.last.label, palma.label);
    expect(
      timeline.scenes.single.distanceKm,
      closeTo(wrapped.recordedPaths['transfer']!.distanceKm, .001),
    );
  });

  test(
    'The summary fits a date-line flight without a line across the world',
    () {
      const start = GeoPoint(40, 179);
      const end = GeoPoint(40, -179);
      final wrapped = TravelWrapped.create(
        year: 2025,
        confirmedTrips: [
          Trip(
            id: 'date-line',
            destination: 'Pacific',
            originPoint: start,
            stops: const [end],
            startDate: DateTime(2025, 6, 1),
            endDate: DateTime(2025, 6, 2),
            source: TripSource.manual,
            transportOverride: TripTransport.plane,
          ),
        ],
      );
      final overview = JourneyOverview(
        JourneyTimeline(wrapped: wrapped, map: map),
      );
      const area = ui.Rect.fromLTWH(36, 924, 648, 238);
      final camera = overview.cameraFor(area);
      final points = overview.routes.single.points;
      final bounds = overview.projectRoute(points, camera, area).getBounds();
      expect(camera.center.longitude.abs(), closeTo(180, .01));
      expect(bounds.width, greaterThan(250));
      expect(bounds.left, greaterThanOrEqualTo(area.left));
      expect(bounds.right, lessThanOrEqualTo(area.right));
      expect(bounds.top, greaterThanOrEqualTo(area.top));
      expect(bounds.bottom, lessThanOrEqualTo(area.bottom));
    },
  );

  test('An empty intermediate stop does not show another place’s photos', () {
    final trip = Trip(
      id: 'no-photos-on-first-stop',
      destination: 'Mallorca',
      startDate: DateTime(2025, 5),
      endDate: DateTime(2025, 5, 3),
      source: TripSource.gallery,
      originPoint: madrid,
      stops: const [barcelona, palma],
      photoIds: const ['palma'],
      photoPositions: [
        PhotoPosition(id: 'palma', date: DateTime(2025, 5, 3), location: palma),
      ],
    );
    final timeline = JourneyTimeline(
      wrapped: TravelWrapped.create(year: 2025, confirmedTrips: [trip]),
      map: map,
    );
    expect(timeline.moments[2].kind, JourneyMomentKind.route);
    expect(timeline.moments[3].kind, JourneyMomentKind.route);
    expect(timeline.moments[4].photoIds, ['palma']);
  });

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
      expect(timeline.scenes.first.to?.label, palma.label);
      expect(timeline.scenes.first.path.points[1].label, barcelona.label);
      expect(timeline.scenes[1].from?.distanceTo(palma), closeTo(0, .0001));
      expect(timeline.scenes[1].to?.label, newYork.label);
      expect(timeline.scenes.last.to, isNull);
      // Heat-map destinations accumulate trip by trip.
      expect(timeline.scenes[0].visitedDestinations, hasLength(2));
      expect(timeline.scenes[1].visitedDestinations, hasLength(3));
      expect(timeline.scenes[2].visitedDestinations, hasLength(3));
      expect(timeline.moments.map((moment) => moment.kind), [
        JourneyMomentKind.cover,
        JourneyMomentKind.timeline,
        JourneyMomentKind.route,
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
            JourneyTimeline.sceneDuration * 4 +
            JourneyTimeline.destinationFallbackDuration * 3 +
            JourneyTimeline.statsDuration,
      );
      final missingRoute = timeline.moments[7];
      expect(missingRoute.kind, JourneyMomentKind.route);
      expect(missingRoute.scene?.trip.id, 'missing');
      expect(missingRoute.scene?.to, isNull);
      expect(missingRoute.tripNumber, 3);
      final middle = missingRoute.start + missingRoute.duration ~/ 2;
      final normalized =
          middle.inMicroseconds / timeline.duration.inMicroseconds;
      final frame = timeline.at(normalized);
      expect(frame.index, 7);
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
    expect(destination.photoIds, ['p1', 'p2', 'p3', 'p4', 'p5']);
    expect(destination.duration, JourneyTimeline.destinationPhotoDuration * 5);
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
    'Shorter Wrappeds show more photos and longer ones fit the 60 s budget',
    () {
      Trip trip(int index, {int photos = 7}) => Trip(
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
      expect(three.duration.inSeconds, inInclusiveRange(30, 60));
      expect(
        three.moments
            .where((moment) => moment.kind == JourneyMomentKind.destination)
            .every((moment) => moment.photoIds.length == 5),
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
      expect(many.duration.inSeconds, lessThanOrEqualTo(60));
      expect(
        many.moments
            .where((moment) => moment.kind == JourneyMomentKind.destination)
            .every((moment) => moment.photoIds.length == 4),
        isTrue,
      );
      expect(
        many.moments.every((moment) => moment.duration > Duration.zero),
        isTrue,
      );
    },
  );

  test(
    'A clip follows its own trip and retains its duration in a long Wrapped',
    () {
      final trips = [
        for (var i = 0; i < 6; i++)
          Trip(
            id: 'trip-$i',
            destination: 'Destino $i',
            startDate: DateTime(2025, i + 1),
            endDate: DateTime(2025, i + 1, 3),
            source: TripSource.gallery,
            originPoint: madrid,
            stops: const [barcelona],
            photoIds: const ['p1', 'p2', 'p3', 'p4'],
          ),
      ];
      final clip = WrappedClip(
        frames: List.generate(WrappedClip.maxFrames, (_) => Uint8List(1)),
        revision: 1,
      );
      final timeline = JourneyTimeline(
        wrapped: TravelWrapped.create(year: 2025, confirmedTrips: trips),
        map: map,
        clips: {'trip-1': clip},
      );
      final scene = timeline.moments.singleWhere(
        (m) => m.kind == JourneyMomentKind.clip,
      );
      final index = timeline.moments.indexOf(scene);
      expect(scene.trip?.id, 'trip-1');
      expect(timeline.moments[index - 1].kind, JourneyMomentKind.destination);
      expect(timeline.moments[index + 1].trip?.id, 'trip-2');
      expect(scene.duration, const Duration(seconds: 2));
      expect(
        timeline.duration,
        lessThanOrEqualTo(JourneyTimeline.maxTotalDuration),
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
