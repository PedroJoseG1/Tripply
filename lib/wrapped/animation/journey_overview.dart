import 'dart:math' as math;
import 'dart:ui';

import '../../trips/trip.dart';
import 'journey_timeline.dart';
import 'journey_track.dart' show JourneyCamera;

/// One polyline per continuous map view. Never connect separate journeys
/// or the two sides of an unavailable leg with an invented shortcut.
class JourneyOverview {
  JourneyOverview(JourneyTimeline timeline) {
    final views = timeline.moments
        .where((moment) => moment.kind == JourneyMomentKind.route)
        .map((moment) => moment.view)
        .toSet();
    for (final view in views) {
      final stops = view.unavailable
          ? view.scene.path.stops.sublist(view.firstStop, view.firstStop + 2)
          : view.path.stops;
      final points =
          view.flight?.geographicSamples.toList() ?? view.path.points;
      if (stops.isEmpty && points.isEmpty) continue;
      routes.add((
        tripNumber: view.scene.tripNumber,
        points: points,
        stops: stops,
      ));
    }
  }

  final routes =
      <({int tripNumber, List<GeoPoint> points, List<GeoPoint> stops})>[];

  /// Fit every sample, choosing the smallest longitude interval so a trip
  /// across the date line stays together instead of spanning the whole map.
  JourneyCamera cameraFor(Rect area) {
    final longitudes = <double>[];
    var south = 90.0;
    var north = -90.0;
    for (final route in routes) {
      for (final point in route.points.isEmpty ? route.stops : route.points) {
        longitudes.add(wrapLongitude(point.longitude));
        south = math.min(south, point.latitude);
        north = math.max(north, point.latitude);
      }
    }
    longitudes.sort();
    var gap = longitudes.first + 360 - longitudes.last;
    var west = longitudes.first;
    for (var i = 1; i < longitudes.length; i++) {
      final nextGap = longitudes[i] - longitudes[i - 1];
      if (nextGap > gap) {
        gap = nextGap;
        west = longitudes[i];
      }
    }
    final span = 360 - gap;
    final center = GeoPoint(
      (north + south) / 2,
      wrapLongitude(west + span / 2),
    );
    final available = area.deflate(24);
    final scale = math.min(
      available.width / math.max(span, 1.0),
      available.height / math.max(north - south, 1.0),
    );
    return JourneyCamera(center, scale);
  }

  /// Unwrap each segment independently of the camera's central meridian.
  Path projectRoute(List<GeoPoint> points, JourneyCamera camera, Rect area) {
    final path = Path();
    if (points.length < 2) return path;
    final first = camera.project(points.first, area);
    var x = first.dx;
    path.moveTo(x, first.dy);
    for (var i = 1; i < points.length; i++) {
      x +=
          wrapLongitude(points[i].longitude - points[i - 1].longitude) *
          camera.scale;
      path.lineTo(x, camera.project(points[i], area).dy);
    }
    return path;
  }
}
