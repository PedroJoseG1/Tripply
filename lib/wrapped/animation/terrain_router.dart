import 'dart:collection';
import 'dart:math' as math;

import '../../trips/trip.dart';
import '../../trips/trip_path.dart';
import 'journey_track.dart' show wrapLongitude;
import 'world_map.dart';

/// Routes on the bundled land polygons, preserving compatible GPS samples.
/// A null result means the selected vehicle has no usable corridor.
class TerrainRouter {
  const TerrainRouter(this.coast);

  final Coastline coast;

  List<TripPath> plan(TripPath path, List<TripTransport> modes) => [
    for (var i = 0; i < path.stops.length - 1; i++)
      route(path.betweenStops(i, i + 1), modes[i]) ?? TripPath.stops([]),
  ];

  TripPath? route(TripPath leg, TripTransport mode) {
    if (mode == TripTransport.plane || leg.points.length < 2) return leg;
    final land = mode != TripTransport.boat;
    final start = _endpoint(leg.points.first, land);
    final end = _endpoint(leg.points.last, land);
    if (start == null || end == null) return null;

    final result = [start];
    for (var i = 1; i < leg.points.length; i++) {
      final point = i == leg.points.length - 1 ? end : leg.points[i];
      if (coast.isLand(point) != land) continue;
      final previous = result.last;
      if (!coast.crossesShore(previous, point)) {
        result.add(point);
        continue;
      }
      final detour = _detour(previous, point, land);
      if (detour == null) return null;
      result.addAll(detour.skip(1));
    }
    if (result.length == 2 && result.first.distanceTo(result.last) < .001) {
      return null;
    }
    return TripPath(result, [0, result.length - 1]);
  }

  // A city centre is often inland even when the journey starts at its port.
  // Keep the original stop for its photos and move only the vehicle's pin.
  GeoPoint? _endpoint(GeoPoint point, bool land) {
    if (coast.isLand(point) == land) return point;
    final scale = _longitudeScale(point.latitude);
    final limit = land ? 3 : 30;
    for (var km = 1; km <= limit; km++) {
      for (var i = 0; i < 32; i++) {
        final angle = 2 * math.pi * i / 32;
        final candidate = GeoPoint(
          point.latitude + km * math.cos(angle) / 111,
          wrapLongitude(point.longitude + km * math.sin(angle) / (111 * scale)),
        );
        if (candidate.isValid && coast.isLand(candidate) == land) {
          return candidate;
        }
      }
    }
    return null;
  }

  double _longitudeScale(double latitude) =>
      math.max(.05, math.cos(latitude * math.pi / 180));

  // A* on a local grid. Every edge, including diagonals and the final
  // connection, is tested against the coast before it can enter the path.
  List<GeoPoint>? _detour(GeoPoint start, GeoPoint end, bool land) {
    final distance = start.distanceTo(end);
    final step = (distance / 100).clamp(1.0, 40.0);
    final scale = _longitudeScale((start.latitude + end.latitude) / 2);
    final maxDistance = distance * 3 + 120;
    final queue = SplayTreeSet<_Node>((a, b) {
      final order = a.score.compareTo(b.score);
      if (order != 0) return order;
      final row = a.row.compareTo(b.row);
      return row != 0 ? row : a.column.compareTo(b.column);
    });
    final origin = _Node(0, 0, start, 0, distance, null);
    final best = {(0, 0): origin};
    queue.add(origin);
    while (queue.isNotEmpty && best.length < 45000) {
      final current = queue.first;
      queue.remove(current);
      if (current.point.distanceTo(end) <= step * 2 &&
          !coast.crossesShore(current.point, end)) {
        final reversed = [end];
        for (_Node? node = current; node != null; node = node.parent) {
          reversed.add(node.point);
        }
        return _simplify(reversed.reversed.toList());
      }
      for (final (dr, dc) in const [
        (-1, -1),
        (-1, 0),
        (-1, 1),
        (0, -1),
        (0, 1),
        (1, -1),
        (1, 0),
        (1, 1),
      ]) {
        final row = current.row + dr;
        final column = current.column + dc;
        final point = GeoPoint(
          start.latitude + row * step / 111,
          wrapLongitude(start.longitude + column * step / (111 * scale)),
        );
        if (!point.isValid) continue;
        final cost = current.cost + current.point.distanceTo(point);
        final previous = best[(row, column)];
        if (previous != null && previous.cost <= cost) continue;
        final score = cost + point.distanceTo(end);
        if (score > maxDistance ||
            coast.isLand(point) != land ||
            coast.crossesShore(current.point, point)) {
          continue;
        }
        final next = _Node(row, column, point, cost, score, current);
        if (previous != null) queue.remove(previous);
        best[(row, column)] = next;
        queue.add(next);
      }
    }
    return null;
  }

  /// Remove grid corners only when the replacement segment stays clear.
  List<GeoPoint> _simplify(List<GeoPoint> points) {
    final result = [points.first];
    var start = 0;
    while (start < points.length - 1) {
      var end = start + 1;
      while (end + 1 < points.length &&
          !coast.crossesShore(points[start], points[end + 1])) {
        end++;
      }
      result.add(points[end]);
      start = end;
    }
    return result;
  }
}

class _Node {
  const _Node(
    this.row,
    this.column,
    this.point,
    this.cost,
    this.score,
    this.parent,
  );

  final int row;
  final int column;
  final GeoPoint point;
  final double cost;
  final double score;
  final _Node? parent;
}
