import '../trips/trip.dart';
import '../trips/trip_path.dart';
import '../trips/trip_route_cleaner.dart';
import '../wrapped/travel_wrapped.dart';
import 'timeline_history.dart';

/// Save only the matched part of the local history. Reopening a Wrapped is
/// independent of later imports or removal of the user's Timeline.
TravelWrapped snapshotTimelineRoutes(
  TravelWrapped wrapped,
  TimelineHistory? history,
) {
  if (history == null) return wrapped;
  final paths = <String, TripPath>{};
  for (final route in buildTripRoutes(wrapped)) {
    final stops = route.path.points;
    if (stops.length < 2) continue;
    final records = history
        .recordsForDates(route.trip.startDate, route.trip.endDate)
        .where((record) => isPlausibleTripPoint(record.location))
        .toList();
    final path = _matchPath(stops, records);
    if (path != null) paths[route.trip.id] = path;
  }
  if (paths.isEmpty) return wrapped;
  return TravelWrapped(
    id: wrapped.id,
    year: wrapped.year,
    createdAt: wrapped.createdAt,
    trips: wrapped.trips,
    recordedPaths: paths,
    routedLegs: {
      for (final entry in wrapped.routedLegs.entries)
        if (!paths.containsKey(entry.key)) entry.key: entry.value,
    },
    hasNetworkRoutes: wrapped.hasNetworkRoutes,
    legTransports: wrapped.legTransports,
  );
}

/// Match each stop in order. Never attach a whole day of unrelated locations
/// to a trip just because it has the same date.
TripPath? _matchPath(List<GeoPoint> stops, List<TimelineRecord> records) {
  final anchors = <int>[];
  var cursor = 0;
  for (final stop in stops) {
    var best = -1;
    var closest = routeClusterRadiusKm;
    for (var i = cursor; i < records.length; i++) {
      final distance = stop.distanceTo(records[i].location);
      if (distance < closest) {
        closest = distance;
        best = i;
      } else if (best >= 0 && distance > routeClusterRadiusKm) {
        break;
      }
    }
    if (best < 0) return null;
    anchors.add(best);
    cursor = best + 1;
  }
  final points = [stops.first];
  final pins = <int>{0};
  for (var leg = 1; leg < stops.length; leg++) {
    final end = stops[leg];
    final first = anchors[leg - 1];
    final last = anchors[leg];
    for (var i = first + 1; i < last; i++) {
      final record = records[i];
      final point = record.location;
      final previous = records[i - 1];
      final hours = record.start.difference(previous.start).inSeconds / 3600;
      final jump = point.distanceTo(previous.location);
      if (jump > routeClusterRadiusKm &&
          jump > hours * routeMaxPlausibleSpeedKmh) {
        return null;
      }
      if (points.last.distanceTo(point) < .1 || point.distanceTo(end) < .1) {
        continue;
      }
      points.add(point);
      if (record.isVisit &&
          point.distanceTo(stops[leg - 1]) > 1 &&
          point.distanceTo(end) > 1) {
        pins.add(points.length - 1);
      }
    }
    points.add(end);
    pins.add(points.length - 1);
  }
  return points.length > stops.length ? TripPath(points, pins) : null;
}
