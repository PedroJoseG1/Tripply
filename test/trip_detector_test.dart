import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/trips/trip.dart';
import 'package:tripply/trips/trip_detector.dart';

void main() {
  const madrid = GeoPoint(40.4168, -3.7038);
  const paris = GeoPoint(48.8566, 2.3522);
  const london = GeoPoint(51.5072, -0.1276);
  final detector = const TripDetector();

  PhotoMetadata photo(String id, int month, int day, GeoPoint point) =>
      PhotoMetadata(
        id: id,
        takenAt: DateTime(2025, month, day, 12),
        location: point,
      );

  test('Infer home from recurring dates and group destinations into trips', () {
    final trips = detector.detect(
      [
        photo('home1', 1, 1, madrid),
        photo('home2', 2, 1, madrid),
        photo('a', 2, 3, paris),
        photo('b', 2, 5, london),
        photo('home3', 2, 6, madrid),
        photo('c', 2, 7, paris),
        photo('home4', 3, 1, madrid),
      ].reversed,
    );

    expect(trips, hasLength(2));
    expect(trips.first.photoIds, ['a', 'b']);
    expect(trips.first.stops, [paris, london]);
    expect(trips.first.originPoint, madrid);
    expect(trips.last.photoIds, ['c']);
  });

  test('Keep single-destination holidays when home cannot be inferred', () {
    final trips = detector.detect([
      photo('a', 6, 1, paris),
      photo('b', 6, 2, paris),
      photo('b', 6, 2, paris),
      photo('c', 7, 1, paris),
      photo('invalid', 6, 2, const GeoPoint(100, 10)),
    ]);
    expect(trips, hasLength(2));
    expect(trips.first.photoIds, ['a', 'b']);
    expect(trips.first.originPoint, isNull);
  });

  test('A home-only collection produces no trips', () {
    expect(
      detector.detect([
        photo('a', 1, 1, madrid),
        photo('b', 2, 1, madrid),
        photo('c', 3, 1, madrid),
      ]),
      isEmpty,
    );
  });

  test(
    'A saved trip retains metadata and its coordinates on serialization',
    () {
      final trip = detector.detect([photo('a', 1, 1, paris)]).single;
      final restored = Trip.fromJson(trip.toJson());
      expect(restored.id, trip.id);
      expect(restored.photoIds, trip.photoIds);
      expect(restored.stops.single.label, paris.label);
      expect(restored.startDate, trip.startDate);
    },
  );
}
