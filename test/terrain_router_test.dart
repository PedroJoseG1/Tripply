import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/trips/trip.dart';
import 'package:tripply/trips/trip_path.dart';
import 'package:tripply/wrapped/animation/journey_timeline.dart';
import 'package:tripply/wrapped/animation/terrain_router.dart';
import 'package:tripply/wrapped/animation/world_map.dart';

void main() {
  // An island in open water and a lake on the neighbouring mainland.
  final map = WorldMap.fromGeoJson('''
    {"features":[
      {"geometry":{"type":"Polygon","coordinates":[
        [[-0.1,-0.1],[0.1,-0.1],[0.1,0.1],[-0.1,0.1],[-0.1,-0.1]]
      ]}},
      {"geometry":{"type":"Polygon","coordinates":[
        [[1,-1],[3,-1],[3,1],[1,1],[1,-1]],
        [[1.9,-0.1],[2.1,-0.1],[2.1,0.1],[1.9,0.1],[1.9,-0.1]]
      ]}}
    ]}
  ''');
  final router = TerrainRouter(map.coast);

  void checkSurface(TripPath path, bool land) {
    for (var i = 1; i < path.points.length; i++) {
      final from = path.points[i - 1];
      final to = path.points[i];
      expect(map.coast.crossesShore(from, to), isFalse);
      for (var step = 0; step <= 100; step++) {
        expect(map.isLand(interpolateLocation(from, to, step / 100)), land);
      }
    }
  }

  test('Road and rail detour around water even with a bad GPS sample', () {
    final path = TripPath(
      const [GeoPoint(0, 1.8), GeoPoint(0, 2), GeoPoint(0, 2.2)],
      const [0, 2],
    );
    for (final mode in [Transport.car, Transport.bus, Transport.train]) {
      final result = router.route(path, mode)!;
      expect(result.distanceKm, greaterThan(path.distanceKm));
      checkSurface(result, true);
    }
  });

  test('Boat sails around an island and keeps valid recorded positions', () {
    final path = TripPath(
      const [GeoPoint(0, -0.3), GeoPoint(0, -0.2), GeoPoint(0, 0.3)],
      const [0, 2],
    );
    final result = router.route(path, Transport.boat)!;
    expect(result.points, contains(path.points[1]));
    expect(result.distanceKm, greaterThan(path.distanceKm));
    checkSurface(result, false);
  });

  test('An isolated island has no road connection to the mainland', () {
    final path = TripPath.stops(const [GeoPoint(0, 0), GeoPoint(0, 1.5)]);
    expect(router.route(path, Transport.train), isNull);
    expect(router.route(path, Transport.boat), isNull);
    expect(router.route(path, Transport.plane), same(path));
  });

  test('Changing to a boat moves only the maritime endpoint', () {
    final path = TripPath.stops(const [
      GeoPoint(0, 1.5),
      GeoPoint(0, 1.02),
      GeoPoint(0, 0.2),
    ]);
    final legs = router.plan(path, [Transport.bus, Transport.boat]);
    expect(legs.first.points.last, same(path.stops[1]));
    expect(legs.last.points.first.distanceTo(path.stops[1]), lessThan(5));
    checkSurface(legs.first, true);
    checkSurface(legs.last, false);
  });
}
