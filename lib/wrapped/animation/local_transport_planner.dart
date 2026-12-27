import 'package:flutter/foundation.dart';

import '../../trips/trip.dart';
import '../../trips/trip_path.dart';
import 'terrain_router.dart';
import 'world_map.dart';

typedef RouteRequests = Map<String, (TripPath, List<TripTransport>)>;

/// Trace every leg on the bundled land map, off the UI thread. Car, bus and
/// train stay on land and boats stay on water; an empty leg denotes a point
/// without a plausible corridor on the selected surface.
Future<Map<String, List<TripPath>>> planLocalRoutes(
  RouteRequests requests, {
  WorldMap? map,
}) async {
  final coast = (map ?? await WorldMap.load()).coast;
  return compute(_plan, (requests, coast));
}

Map<String, List<TripPath>> _plan((RouteRequests, Coastline) input) {
  final (requests, coast) = input;
  final router = TerrainRouter(coast);
  return {
    for (final entry in requests.entries)
      entry.key: [
        for (var i = 0; i < entry.value.$2.length; i++)
          router.route(
            entry.value.$1.betweenStops(i, i + 1),
            entry.value.$2[i],
          ) ??
          TripPath.stops([]),
      ],
  };
}