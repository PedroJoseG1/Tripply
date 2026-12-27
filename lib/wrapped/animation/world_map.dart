import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/services.dart';

import '../../trips/trip.dart';
import 'journey_track.dart' show wrapLongitude;
import '../../l10n/tripply_strings.dart';

class WorldMap {
  WorldMap._(this.land, this.coast);

  final Path land;
  final Coastline coast;

  static Future<WorldMap> load() async => WorldMap.fromGeoJson(
    await rootBundle.loadString('assets/maps/land.geojson'),
  );

  factory WorldMap.fromGeoJson(String data) {
    final json = jsonDecode(data) as Map<String, dynamic>;
    final path = Path()..fillType = PathFillType.evenOdd;
    final coast = Coastline();
    void addPolygon(List<dynamic> rings) {
      for (final ring in rings.cast<List<dynamic>>()) {
        if (ring.isEmpty) continue;
        final points = ring.cast<List<dynamic>>();
        coast._addRing(points);
        path.moveTo(
          (points.first[0] as num).toDouble(),
          -(points.first[1] as num).toDouble(),
        );
        for (final point in points.skip(1)) {
          path.lineTo(
            (point[0] as num).toDouble(),
            -(point[1] as num).toDouble(),
          );
        }
        path.close();
      }
    }

    for (final feature in json['features'] as List<dynamic>) {
      final geometry = feature['geometry'] as Map<String, dynamic>;
      final coordinates = geometry['coordinates'] as List<dynamic>;
      if (geometry['type'] == 'Polygon') {
        addPolygon(coordinates);
      } else if (geometry['type'] == 'MultiPolygon') {
        for (final polygon in coordinates.cast<List<dynamic>>()) {
          addPolygon(polygon);
        }
      }
    }
    if (path.getBounds().isEmpty) {
      throw FormatException(tr('El mapa no contiene datos de tierra.'));
    }
    return WorldMap._(path, coast);
  }

  bool isLand(GeoPoint point) => coast.isLand(point);
}

typedef _Edge = ({double x, double y, double dx, double dy});

/// Index the same polygon edges used by the renderer. Latitude bands keep
/// the search local and avoid rasterizing or sampling across narrow straits.
class Coastline {
  final _bands = <int, List<_Edge>>{};

  int _band(double latitude) => (latitude * 4).floor();

  void _addRing(List<List<dynamic>> points) {
    var previous = points.last;
    for (final point in points) {
      final x = (previous[0] as num).toDouble();
      final y = (previous[1] as num).toDouble();
      final dx = (point[0] as num).toDouble() - x;
      final dy = (point[1] as num).toDouble() - y;
      previous = point;
      if (dx == 0 && dy == 0) continue;
      final first = _band(math.min(y, y + dy));
      final last = _band(math.max(y, y + dy));
      for (var band = first; band <= last; band++) {
        (_bands[band] ??= []).add((x: x, y: y, dx: dx, dy: dy));
      }
    }
  }

  bool isLand(GeoPoint point) {
    final lat = point.latitude;
    final lon = wrapLongitude(point.longitude);
    var inside = false;
    for (final edge in _bands[_band(lat)] ?? const <_Edge>[]) {
      if ((edge.y > lat) == (edge.y + edge.dy > lat)) continue;
      if (edge.x + (lat - edge.y) * edge.dx / edge.dy > lon) {
        inside = !inside;
      }
    }
    return inside;
  }

  /// Both endpoints must already be on the required surface. A segment
  /// crossing even a small island or inlet is unsafe, regardless of length.
  bool crossesShore(GeoPoint from, GeoPoint to) {
    final x = wrapLongitude(from.longitude);
    final y = from.latitude;
    final dx = wrapLongitude(to.longitude - from.longitude);
    final dy = to.latitude - y;
    final first = _band(math.min(y, to.latitude));
    final last = _band(math.max(y, to.latitude));
    final west = math.min(x, x + dx);
    final east = math.max(x, x + dx);
    for (var band = first; band <= last; band++) {
      for (final edge in _bands[band] ?? const <_Edge>[]) {
        // The map cuts polygons at the date line, which is not a coastline.
        if (edge.dx == 0 && edge.x.abs() == 180) continue;
        var ex = edge.x;
        if (east > 180 && ex < 0) ex += 360;
        if (west < -180 && ex > 0) ex -= 360;
        if (math.max(ex, ex + edge.dx) < west ||
            math.min(ex, ex + edge.dx) > east) {
          continue;
        }
        final cross = dx * edge.dy - dy * edge.dx;
        if (cross == 0) continue;
        final u = ((ex - x) * dy - (edge.y - y) * dx) / cross;
        if (u < 0 || u > 1) continue;
        final t = ((ex - x) * edge.dy - (edge.y - y) * edge.dx) / cross;
        if (t >= 0 && t <= 1) return true;
      }
    }
    return false;
  }
}
