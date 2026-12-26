import '../../trips/trip.dart';
import '../travel_wrapped.dart';

/// Final summary numbers shown at the end of the Wrapped video.
class WrappedStats {
  const WrappedStats({
    required this.kilometers,
    required this.trips,
    required this.destinations,
    required this.days,
  });

  final int kilometers;
  final int trips;
  final int destinations;
  final int days;

  factory WrappedStats.fromWrapped(TravelWrapped wrapped) {
    var kilometers = 0.0;
    final uniqueDestinations = <String>{};
    var days = 0;
    for (final trip in wrapped.trips) {
      final points = tripRoutePoints(trip);
      for (var index = 1; index < points.length; index++) {
        kilometers += points[index - 1].distanceTo(points[index]);
      }
      final destination = trip.destination.trim().toLowerCase();
      if (destination.isNotEmpty) uniqueDestinations.add(destination);
      final start = DateTime.utc(
        trip.startDate.year,
        trip.startDate.month,
        trip.startDate.day,
      );
      final end = DateTime.utc(
        trip.endDate.year,
        trip.endDate.month,
        trip.endDate.day,
      );
      final tripDays = end.difference(start).inDays + 1;
      days += tripDays < 1 ? 1 : tripDays;
    }
    return WrappedStats(
      kilometers: kilometers.round(),
      trips: wrapped.trips.length,
      destinations: uniqueDestinations.length,
      days: days,
    );
  }

  /// Formats an integer with Spanish thousand separators (`12.345`).
  static String formatNumber(int value) {
    final digits = value.abs().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
      buffer.write(digits[i]);
    }
    return value < 0 ? '-$buffer' : buffer.toString();
  }
}

/// Points used to draw and measure a trip route: origin (if known) + stops,
/// skipping invalid coordinates and duplicates closer than 1 km.
List<GeoPoint> tripRoutePoints(Trip trip) {
  final points = <GeoPoint>[];
  for (final point in [
    if (trip.originPoint != null) trip.originPoint!,
    ...trip.stops,
  ]) {
    if (point.isValid &&
        (points.isEmpty || points.last.distanceTo(point) >= 1)) {
      points.add(point);
    }
  }
  return points;
}
