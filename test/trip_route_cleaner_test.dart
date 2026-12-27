import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/trips/trip.dart';
import 'package:tripply/trips/trip_detector.dart';
import 'package:tripply/trips/trip_route_cleaner.dart';
import 'package:tripply/wrapped/animation/journey_timeline.dart';
import 'package:tripply/wrapped/animation/world_map.dart';
import 'package:tripply/wrapped/travel_wrapped.dart';
import 'package:tripply/wrapped/video/wrapped_stats.dart';

class _Shot {
  const _Shot(this.id, this.at, this.point);

  final String id;
  final DateTime at;
  final GeoPoint point;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const madrid = GeoPoint(40.4168, -3.7038);
  const albufeira = GeoPoint(37.0891, -8.2470);
  const albufeiraNorth = GeoPoint(37.1391, -8.2470);
  const albufeiraEast = GeoPoint(37.0891, -8.1970);
  const sevilla = GeoPoint(37.3891, -5.9845);
  const cordoba = GeoPoint(37.8882, -4.7794);
  const lisboa = GeoPoint(38.7223, -9.1393);
  const paris = GeoPoint(48.8566, 2.3522);
  const lyon = GeoPoint(45.7640, 4.8357);
  const africaOutlier = GeoPoint(9.0, 20.0);
  const newYork = GeoPoint(40.7128, -74.0060);
  late WorldMap map;

  setUpAll(() async {
    map = await WorldMap.load();
  });

  test('Plausible coordinates reject Null Island and invalid ranges', () {
    expect(isPlausibleTripPoint(albufeira), isTrue);
    expect(isPlausibleTripPoint(const GeoPoint(0, 0)), isFalse);
    expect(isPlausibleTripPoint(const GeoPoint(0.05, -0.04)), isFalse);
    expect(isPlausibleTripPoint(const GeoPoint(95, 0)), isFalse);
  });

  test('Photo filter drops an isolated photo on another continent', () {
    final shots = [
      _Shot('albufeira', DateTime(2025, 6, 1, 10), albufeira),
      _Shot('sevilla', DateTime(2025, 6, 2, 10), sevilla),
      _Shot('cordoba', DateTime(2025, 6, 3, 10), cordoba),
      _Shot('africa', DateTime(2025, 6, 4, 10), africaOutlier),
    ];
    final filtered = filterPlausiblePhotos(
      shots,
      locationOf: (shot) => shot.point,
      timeOf: (shot) => shot.at,
    );
    expect(filtered.map((shot) => shot.id), [
      'albufeira',
      'sevilla',
      'cordoba',
    ]);

    // Without a reference, a reference near home also discards it even when
    // the wrong photo is the earliest one.
    final earlyOutlier = [
      _Shot('africa', DateTime(2025, 6, 1, 8), africaOutlier),
      _Shot('albufeira', DateTime(2025, 6, 2, 10), albufeira),
      _Shot('sevilla', DateTime(2025, 6, 3, 10), sevilla),
    ];
    final filteredEarly = filterPlausiblePhotos(
      earlyOutlier,
      locationOf: (shot) => shot.point,
      timeOf: (shot) => shot.at,
      reference: madrid,
    );
    expect(filteredEarly.map((shot) => shot.id), ['albufeira', 'sevilla']);
  });

  test('Photo filter removes impossible speeds between close clusters', () {
    final shots = [
      _Shot('p1', DateTime(2025, 5, 1, 10), paris),
      _Shot('p2', DateTime(2025, 5, 1, 10, 5), paris),
      _Shot('fast', DateTime(2025, 5, 1, 10, 15), lyon),
      _Shot('p3', DateTime(2025, 5, 1, 12), paris),
    ];
    final filtered = filterPlausiblePhotos(
      shots,
      locationOf: (shot) => shot.point,
      timeOf: (shot) => shot.at,
    );
    expect(filtered.map((shot) => shot.id), ['p1', 'p2', 'p3']);
  });

  test('Stops cluster nearby points, remove loops and far outliers', () {
    expect(isPlausibleTripPoint(albufeira), isTrue);
    final clustered = cleanTripStops([
      albufeira,
      albufeiraNorth,
      albufeiraEast,
      sevilla,
    ]);
    expect(clustered.stops, [albufeira, sevilla]);
    expect(clustered.discarded, isEmpty);

    final loop = cleanTripStops([albufeira, sevilla, albufeira]);
    expect(loop.stops, [albufeira, sevilla]);

    final outlier = cleanTripStops([
      albufeira,
      sevilla,
      cordoba,
      africaOutlier,
    ]);
    expect(outlier.stops, [albufeira, sevilla, cordoba]);
    expect(outlier.discarded, hasLength(1));
    expect(
      outlier.discarded.single.distanceTo(africaOutlier),
      closeTo(0, .0001),
    );

    final invalid = cleanTripStops(const [GeoPoint(0, 0), albufeira]);
    expect(invalid.stops, [albufeira]);
    expect(invalid.discarded, const [GeoPoint(0, 0)]);

    final reference = cleanTripStops([
      africaOutlier,
      lisboa,
    ], reference: madrid);
    expect(reference.stops, [lisboa]);
    expect(reference.discarded, hasLength(1));
    expect(
      reference.discarded.single.distanceTo(africaOutlier),
      closeTo(0, .0001),
    );
  });

  test('Album route ignores wrong GPS photo and stats stay coherent', () {
    final trip = Trip(
      id: 'albufeira',
      destination: 'Albufeira',
      startDate: DateTime(2025, 6, 1),
      endDate: DateTime(2025, 6, 8),
      source: TripSource.gallery,
      originPoint: madrid,
      stops: const [albufeira, sevilla, cordoba, africaOutlier],
    );
    final wrapped = TravelWrapped.create(year: 2025, confirmedTrips: [trip]);
    final route = buildTripRoutes(wrapped).single;
    expect(route.origin!.distanceTo(madrid), closeTo(0, .0001));
    expect(route.originLabel, 'Casa');
    expect(route.path.points.map((point) => point.label), [
      madrid.label,
      albufeira.label,
      sevilla.label,
      cordoba.label,
    ]);
    expect(route.destination!.distanceTo(cordoba), closeTo(0, .0001));
    expect(route.destinationLabel, 'Albufeira');
    expect(route.discardedStops, hasLength(1));
    expect(
      route.discardedStops.single.distanceTo(africaOutlier),
      closeTo(0, .0001),
    );
    expect(route.needsReview, isTrue);
    final expected =
        madrid.distanceTo(albufeira) +
        albufeira.distanceTo(sevilla) +
        sevilla.distanceTo(cordoba);
    expect(route.distanceKm, closeTo(expected, .01));

    final stats = WrappedStats.fromWrapped(wrapped);
    expect(stats.kilometers, route.distanceKm.round());

    final timeline = JourneyTimeline(wrapped: wrapped, map: map);
    expect(timeline.scenes, hasLength(1));
    expect(timeline.scenes.single.discardedStops, hasLength(1));
    expect(timeline.scenes.single.needsReview, isTrue);
    expect(timeline.scenes.single.destinationLabel, 'Albufeira');
    expect(timeline.scenes.single.distanceKm.round(), stats.kilometers);
  });

  test('Detector filtering keeps real destination and drops outlier photo', () {
    final trips = const TripDetector().detect([
      PhotoMetadata(
        id: 'a1',
        takenAt: DateTime(2025, 6, 1, 10),
        location: albufeira,
      ),
      PhotoMetadata(
        id: 'a2',
        takenAt: DateTime(2025, 6, 1, 12),
        location: albufeiraNorth,
      ),
      PhotoMetadata(
        id: 'a3',
        takenAt: DateTime(2025, 6, 2, 10),
        location: albufeiraEast,
      ),
      PhotoMetadata(
        id: 'wrong',
        takenAt: DateTime(2025, 6, 2, 12),
        location: africaOutlier,
      ),
    ]);
    expect(trips, hasLength(1));
    expect(trips.single.stops, hasLength(1));
    expect(trips.single.stops.single.distanceTo(albufeira), lessThan(10));
  });

  test('Origin falls back to previous destination and never invents one', () {
    final trips = [
      Trip(
        id: 'first',
        destination: 'Albufeira',
        startDate: DateTime(2025, 4, 1),
        endDate: DateTime(2025, 4, 5),
        source: TripSource.gallery,
        originPoint: madrid,
        stops: const [albufeira],
      ),
      Trip(
        id: 'second',
        destination: 'Sevilla',
        startDate: DateTime(2025, 5, 1),
        endDate: DateTime(2025, 5, 3),
        source: TripSource.gallery,
        stops: const [sevilla],
      ),
      Trip(
        id: 'unknown',
        destination: 'Nueva York',
        startDate: DateTime(2025, 6, 1),
        endDate: DateTime(2025, 6, 2),
        source: TripSource.manual,
        stops: const [newYork],
      ),
    ];
    final wrapped = TravelWrapped.create(year: 2025, confirmedTrips: trips);
    final routes = buildTripRoutes(wrapped);
    expect(routes[0].origin!.distanceTo(madrid), closeTo(0, .0001));
    expect(routes[1].origin!.distanceTo(albufeira), closeTo(0, .0001));
    expect(routes[1].originLabel, 'Albufeira');
    expect(routes[1].destination!.distanceTo(sevilla), closeTo(0, .0001));
    expect(routes[1].distanceKm, closeTo(albufeira.distanceTo(sevilla), .01));
    // The third trip inherits the previous destination as valid origin, while
    // a trip without any known point keeps only the destination.
    expect(routes[2].origin!.distanceTo(sevilla), closeTo(0, .0001));

    final lone = TravelWrapped.create(
      year: 2025,
      confirmedTrips: [
        Trip(
          id: 'lone',
          destination: 'Nueva York',
          startDate: DateTime(2025, 7, 1),
          endDate: DateTime(2025, 7, 2),
          source: TripSource.manual,
          stops: const [newYork],
        ),
      ],
    );
    final loneRoute = buildTripRoutes(lone).single;
    expect(loneRoute.origin, isNull);
    expect(loneRoute.hasOrigin, isFalse);
    expect(loneRoute.distanceKm, 0);
    expect(loneRoute.destination!.distanceTo(newYork), closeTo(0, .0001));
  });

  test('Manual transport override survives JSON and copy helpers', () {
    final trip = Trip(
      id: 'override',
      destination: 'Nueva York',
      startDate: DateTime(2025, 7, 1),
      endDate: DateTime(2025, 7, 2),
      source: TripSource.manual,
      transportOverride: TripTransport.plane,
    );
    final restored = Trip.fromJson(trip.toJson());
    expect(restored.transportOverride, TripTransport.plane);
    expect(
      trip.withDestination('Boston').transportOverride,
      TripTransport.plane,
    );
    expect(
      Trip.fromJson({
        ...trip.toJson(),
        'transportOverride': 'boat',
      }).transportOverride,
      TripTransport.boat,
    );
    expect(
      Trip.fromJson({
        ...trip.toJson(),
        'transportOverride': 'unknown',
      }).transportOverride,
      isNull,
    );

    final wrapped = TravelWrapped.create(year: 2025, confirmedTrips: [trip]);
    final timeline = JourneyTimeline(wrapped: wrapped, map: map);
    // Override is kept even without coordinates, but there is no route to
    // draw when the destination has no validated point.
    expect(
      timeline.moments.any((m) => m.kind == JourneyMomentKind.route),
      isTrue,
    );
  });

  test(
    'Transport chooses plane only for long trips and boat only over water',
    () {
      const barcelona = GeoPoint(41.3874, 2.1686);
      const palma = GeoPoint(39.5696, 2.6502);
      const marseille = GeoPoint(43.2965, 5.3698);
      const parisCity = GeoPoint(48.8566, 2.3522);
      expect(classifyTransport(madrid, lisboa, map), Transport.car);
      expect(classifyTransport(madrid, parisCity, map), Transport.car);
      expect(classifyTransport(barcelona, marseille, map), Transport.car);
      expect(classifyTransport(barcelona, palma, map), Transport.boat);
      expect(classifyTransport(madrid, newYork, map), Transport.plane);
    },
  );
}
