import 'dart:math' as math;
import 'dart:ui';

import '../../trips/trip.dart';
import '../../trips/trip_path.dart';

/// Unit Cartesian coordinates on the Earth. Keeping longitudes out of the
/// interpolation avoids jumps at the date line and distortion near the poles.
class GlobePoint {
  const GlobePoint(this.x, this.y, this.z);

  factory GlobePoint.fromGeo(GeoPoint point) {
    final latitude = point.latitude * math.pi / 180;
    final longitude = point.longitude * math.pi / 180;
    final cosLat = math.cos(latitude);
    return GlobePoint(
      cosLat * math.cos(longitude),
      cosLat * math.sin(longitude),
      math.sin(latitude),
    );
  }

  final double x;
  final double y;
  final double z;

  double dot(GlobePoint other) => x * other.x + y * other.y + z * other.z;
  GlobePoint operator *(double factor) =>
      GlobePoint(x * factor, y * factor, z * factor);
  GlobePoint operator +(GlobePoint other) =>
      GlobePoint(x + other.x, y + other.y, z + other.z);
  GlobePoint get unit => this * (1 / math.sqrt(dot(this)));

  GlobePoint toward(GlobePoint other, double fraction) {
    if (fraction <= 0) return this;
    if (fraction >= 1) return other;
    final cosine = dot(other).clamp(-1.0, 1.0);
    final angle = math.acos(cosine);
    if (angle < 1e-8) return this;
    final normal = other + this * -cosine;
    final tangent = normal.dot(normal) < 1e-16
        ? GlobeProjection(this).east
        : normal.unit;
    return this * math.cos(angle * fraction) +
        tangent * math.sin(angle * fraction);
  }
}

/// Orthographic view of the hemisphere facing the aircraft. Coordinates are
/// in units of the globe radius and use the same basis for land and route.
class GlobeProjection {
  GlobeProjection(this.center) {
    final longitude = math.atan2(center.y, center.x);
    east = GlobePoint(-math.sin(longitude), math.cos(longitude), 0);
    north = GlobePoint(
      -center.z * east.y,
      center.z * east.x,
      center.x * east.y - center.y * east.x,
    );
  }

  final GlobePoint center;
  late final GlobePoint east;
  late final GlobePoint north;

  Offset? project(GlobePoint point) {
    if (center.dot(point) < 0) return null;
    return Offset(east.dot(point), -north.dot(point));
  }
}

class GlobeFrame {
  const GlobeFrame({
    required this.view,
    required this.planned,
    required this.travelled,
    required this.stops,
    required this.direction,
  });

  final GlobeProjection view;
  final Path planned;
  final Path travelled;
  final List<Offset?> stops;
  final Offset direction;
}

/// The real samples are retained. Longer gaps are joined along the surface
/// of the sphere, with short segments for a smooth silhouette at the horizon.
class GlobeFlight {
  GlobeFlight(TripPath path) {
    final points = path.points;
    _samples.add(GlobePoint.fromGeo(points.first));
    _distances.add(0);
    _stops.add(0);
    for (var i = 1; i < points.length; i++) {
      final start = _samples.last;
      final end = GlobePoint.fromGeo(points[i]);
      final angle = math.acos(start.dot(end).clamp(-1.0, 1.0));
      final steps = math.max(1, (angle / (math.pi / 90)).ceil());
      final previous = _distances.last;
      for (var step = 1; step <= steps; step++) {
        _samples.add(start.toward(end, step / steps));
        _distances.add(previous + angle * step / steps);
      }
      if (path.stopIndices.contains(i)) _stops.add(_samples.length - 1);
    }
  }

  final _samples = <GlobePoint>[];
  final _distances = <double>[];
  final _stops = <int>[];

  /// The full arc, including the part behind the camera during the flight.
  Iterable<GeoPoint> get geographicSamples => _samples.map(
    (point) => GeoPoint(
      math.asin(point.z.clamp(-1.0, 1.0)) * 180 / math.pi,
      math.atan2(point.y, point.x) * 180 / math.pi,
    ),
  );

  double stopProgress(int index) => index <= 0 || _distances.last == 0
      ? 0
      : _distances[_stops[index]] / _distances.last;

  GlobePoint _pointAt(double distance) {
    if (distance <= 0) return _samples.first;
    if (distance >= _distances.last) return _samples.last;
    var low = 0;
    var high = _distances.length - 1;
    while (high - low > 1) {
      final middle = (low + high) ~/ 2;
      if (_distances[middle] < distance) {
        low = middle;
      } else {
        high = middle;
      }
    }
    final fraction =
        (distance - _distances[low]) / (_distances[high] - _distances[low]);
    return _samples[low].toward(_samples[high], fraction);
  }

  GlobeFrame frameAt(double progress) {
    final distance = _distances.last * progress.clamp(0.0, 1.0);
    final view = GlobeProjection(_pointAt(distance));
    final planned = Path();
    final travelled = Path();
    var visible = false;
    for (var i = 0; i < _samples.length; i++) {
      final point = view.project(_samples[i]);
      if (point == null) {
        visible = false;
        continue;
      }
      if (visible) {
        planned.lineTo(point.dx, point.dy);
      } else {
        planned.moveTo(point.dx, point.dy);
      }
      if (_distances[i] <= distance) {
        if (visible) {
          travelled.lineTo(point.dx, point.dy);
        } else {
          travelled.moveTo(point.dx, point.dy);
        }
      } else if (visible && _distances[i - 1] < distance) {
        travelled.lineTo(0, 0);
      }
      visible = true;
    }
    final step = math.min(.03, _distances.last * .05);
    final before = view.project(_pointAt(distance - step)) ?? Offset.zero;
    final after = view.project(_pointAt(distance + step)) ?? Offset.zero;
    final direction = after - before;
    return GlobeFrame(
      view: view,
      planned: planned,
      travelled: travelled,
      stops: [for (final i in _stops) view.project(_samples[i])],
      direction: direction.distanceSquared == 0
          ? const Offset(1, 0)
          : direction / direction.distance,
    );
  }
}
