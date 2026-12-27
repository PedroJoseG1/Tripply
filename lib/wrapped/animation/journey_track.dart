import 'dart:ui';

import '../../trips/trip.dart';
import '../../trips/trip_path.dart';

double wrapLongitude(double longitude) => (longitude + 180) % 360 - 180;

/// Positions on the land map wrap at ±180°, while the path is continuous.
/// Both coordinate systems share the same focal point and scale.
class JourneyCamera {
  const JourneyCamera(this.center, this.scale, {this.pose});

  factory JourneyCamera.follow(
    JourneyTrack track,
    double progress,
    double scale,
  ) {
    final pose = track.poseAt(progress, scale);
    final center = pose?.position ?? track.bounds.center;
    return JourneyCamera(
      GeoPoint(-center.dy, wrapLongitude(center.dx)),
      scale,
      pose: pose,
    );
  }

  final GeoPoint center;
  final double scale;
  final Tangent? pose;

  Offset project(GeoPoint point, Rect area) =>
      area.center +
      Offset(
        wrapLongitude(point.longitude - center.longitude) * scale,
        (center.latitude - point.latitude) * scale,
      );

  Offset pathOffset(Rect area) => area.center - pose!.position * scale;
}

/// Project the itinerary once, using continuous longitudes across the date line.
/// The same path supplies the camera bounds, trail, pins and vehicle position.
class JourneyTrack {
  JourneyTrack(TripPath itinerary, TripTransport? transport) {
    final points = itinerary.points;
    if (points.length < 2) return;
    var longitude = points.first.longitude;
    var previous = Offset(longitude, -points.first.latitude);
    path.moveTo(previous.dx, previous.dy);
    stops.add(previous);
    var distance = 0.0;
    for (var i = 1; i < points.length; i++) {
      longitude += wrapLongitude(points[i].longitude - points[i - 1].longitude);
      final next = Offset(longitude, -points[i].latitude);
      final delta = next - previous;
      if (points.length == 2) {
        // A single unrecorded leg keeps the stylized arc. Recorded points
        // and intermediate stops must be traversed exactly in order.
        final normal = Offset(delta.dy, -delta.dx);
        final bend = transport == TripTransport.plane ? .42 : .22;
        final control =
            (previous + next) / 2 + normal * (delta.dx < 0 ? -bend : bend);
        path.quadraticBezierTo(control.dx, control.dy, next.dx, next.dy);
      } else {
        path.lineTo(next.dx, next.dy);
      }
      distance += delta.distance;
      if (itinerary.stopIndices.contains(i)) {
        stops.add(next);
        _stopDistances.add(distance);
      }
      previous = next;
    }
    metric = path.computeMetrics().firstOrNull;
    bounds = path.getBounds();
  }

  final path = Path();
  final stops = <Offset>[];
  final _stopDistances = <double>[0];
  PathMetric? metric;
  Rect bounds = Rect.zero;

  /// Follow the exact path position. Sample a short distance either side to
  /// avoid abrupt turns caused by noisy GPS samples on an otherwise smooth road.
  Tangent? poseAt(double progress, double scale) {
    final line = metric;
    if (line == null) return null;
    final distance = line.length * progress.clamp(0.0, 1.0);
    final current = line.getTangentForOffset(distance);
    if (current == null) return null;
    final lookAhead = (22 / scale).clamp(0.0, line.length * .06);
    final before = line.getTangentForOffset(
      (distance - lookAhead).clamp(0.0, line.length),
    );
    final after = line.getTangentForOffset(
      (distance + lookAhead).clamp(0.0, line.length),
    );
    if (before == null || after == null) return current;
    final direction = after.position - before.position;
    return direction.distanceSquared == 0
        ? current
        : Tangent(current.position, direction / direction.distance);
  }

  bool isAtStop(int index, double distance) =>
      (distance - stopProgress(index) * metric!.length).abs() < .00001;

  /// Signed change in heading across a short bend, independent of screen zoom.
  double turnAt(double progress) {
    final line = metric;
    if (line == null) return 0;
    final before = line.getTangentForOffset(
      line.length * (progress - .035).clamp(0.0, 1.0),
    );
    final after = line.getTangentForOffset(
      line.length * (progress + .035).clamp(0.0, 1.0),
    );
    if (before == null || after == null) return 0;
    final a = before.vector;
    final b = after.vector;
    return (a.dx * b.dy - a.dy * b.dx).clamp(-1.0, 1.0);
  }

  double stopProgress(int index) {
    if (index <= 0 || _stopDistances.last == 0) return 0;
    return _stopDistances[index] / _stopDistances.last;
  }

  /// Each leg starts at the preceding pin, even after a photo sequence.
  double legProgress(int stop, double progress) {
    final start = stopProgress(stop - 1);
    final end = stopProgress(stop);
    return start + (end - start) * progress;
  }
}
