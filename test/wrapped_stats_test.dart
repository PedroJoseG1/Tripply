import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/trips/trip.dart';
import 'package:tripply/wrapped/animation/journey_timeline.dart';
import 'package:tripply/wrapped/animation/world_map.dart';
import 'package:tripply/wrapped/travel_wrapped.dart';
import 'package:tripply/wrapped/video/wrapped_stats.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const madrid = GeoPoint(40.4168, -3.7038);
  const barcelona = GeoPoint(41.3874, 2.1686);
  const palma = GeoPoint(39.5696, 2.6502);
  late WorldMap map;

  setUpAll(() async {
    map = await WorldMap.load();
  });

  test('Stats sum distance, unique destinations and inclusive days', () {
    final wrapped = TravelWrapped.create(
      year: 2025,
      confirmedTrips: [
        Trip(
          id: 'a',
          destination: 'Roma',
          startDate: DateTime(2025, 4, 10),
          endDate: DateTime(2025, 4, 14),
          source: TripSource.gallery,
          originPoint: madrid,
          stops: const [barcelona, palma],
        ),
        Trip(
          id: 'b',
          destination: ' roma ',
          startDate: DateTime(2025, 6, 1),
          endDate: DateTime(2025, 6, 1),
          source: TripSource.manual,
        ),
      ],
    );
    final stats = WrappedStats.fromWrapped(wrapped);
    final expectedKm =
        madrid.distanceTo(barcelona) + barcelona.distanceTo(palma);
    expect(stats.kilometers, expectedKm.round());
    expect(stats.trips, 2);
    expect(stats.destinations, 1);
    expect(stats.days, 6);

    final timeline = JourneyTimeline(wrapped: wrapped, map: map);
    final routeKm = timeline.scenes.fold<double>(
      0,
      (sum, scene) => sum + scene.distanceKm,
    );
    expect(stats.kilometers, routeKm.round());
  });

  test('Trips without coordinates count with zero distance', () {
    final wrapped = TravelWrapped.create(
      year: 2025,
      confirmedTrips: [
        Trip(
          id: 'manual',
          destination: 'Lisboa',
          startDate: DateTime(2025, 8, 20),
          endDate: DateTime(2025, 8, 22),
          source: TripSource.manual,
        ),
      ],
    );
    final stats = WrappedStats.fromWrapped(wrapped);
    expect(stats.kilometers, 0);
    expect(stats.trips, 1);
    expect(stats.destinations, 1);
    expect(stats.days, 3);
  });

  test('Number formatting uses Spanish thousand separators', () {
    expect(WrappedStats.formatNumber(0), '0');
    expect(WrappedStats.formatNumber(999), '999');
    expect(WrappedStats.formatNumber(1000), '1.000');
    expect(WrappedStats.formatNumber(12345), '12.345');
    expect(WrappedStats.formatNumber(1234567), '1.234.567');
  });
}
