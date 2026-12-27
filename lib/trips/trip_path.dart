import 'trip.dart';

/// Ordered positions and the indices of actual stops within that track.
/// A point between two stops shapes the route without creating a new pin.
class TripPath {
  TripPath(Iterable<GeoPoint> points, Iterable<int> stopIndices)
    : points = List.unmodifiable(points),
      stopIndices = Set.unmodifiable(stopIndices);

  factory TripPath.stops(List<GeoPoint> stops) =>
      TripPath(stops, Iterable.generate(stops.length));

  final List<GeoPoint> points;
  final Set<int> stopIndices;

  late final List<GeoPoint> stops = List.unmodifiable(
    stopIndices.map((index) => points[index]),
  );

  /// Keep the recorded samples between two stops, including the endpoints.
  TripPath betweenStops(int start, int end) {
    final first = stopIndices.elementAt(start);
    final last = stopIndices.elementAt(end);
    return TripPath(
      points.sublist(first, last + 1),
      stopIndices.skip(start).take(end - start + 1).map((i) => i - first),
    );
  }

  late final double distanceKm = _distance();

  double _distance() {
    var total = 0.0;
    for (var i = 1; i < points.length; i++) {
      total += points[i - 1].distanceTo(points[i]);
    }
    return total;
  }

  Map<String, dynamic> toJson() => {
    'points': [
      for (final point in points) [point.latitude, point.longitude],
    ],
    'stops': stopIndices.toList(),
  };

  factory TripPath.fromJson(Map<String, dynamic> json) => TripPath(
    (json['points'] as List).map((value) {
      final row = value as List;
      return GeoPoint((row[0] as num).toDouble(), (row[1] as num).toDouble());
    }),
    (json['stops'] as List).cast<int>(),
  );
}
