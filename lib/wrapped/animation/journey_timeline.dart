import 'dart:math' as math;

import '../../trips/trip.dart';
import '../travel_wrapped.dart';
import 'world_map.dart';

enum Transport { car, plane, boat }

extension TransportLabel on Transport {
  String get label => switch (this) {
    Transport.car => 'Coche',
    Transport.plane => 'Avión',
    Transport.boat => 'Barco',
  };
}

double wrapLongitude(double longitude) => (longitude + 180) % 360 - 180;

/// Approximate geographical path along the shorter longitude direction.
GeoPoint interpolateLocation(GeoPoint from, GeoPoint to, double progress) =>
    GeoPoint(
      from.latitude + (to.latitude - from.latitude) * progress,
      wrapLongitude(
        from.longitude +
            wrapLongitude(to.longitude - from.longitude) * progress,
      ),
    );

Transport classifyTransport(GeoPoint from, GeoPoint to, WorldMap map) {
  final distance = from.distanceTo(to);
  if (distance >= 1000) return Transport.plane;
  if (distance < 20) return Transport.car;

  // Sample the approximate path to identify meaningful sea crossings. A
  // short crossing between coastal points is more likely a boat than a car.
  const samples = 24;
  var longestWaterRun = 0;
  var currentRun = 0;
  for (var index = 1; index < samples; index++) {
    if (map.isLand(interpolateLocation(from, to, index / samples))) {
      currentRun = 0;
    } else {
      currentRun++;
      longestWaterRun = math.max(longestWaterRun, currentRun);
    }
  }
  final waterKm = distance * longestWaterRun / samples;
  return waterKm >= 20 && longestWaterRun / samples >= .25
      ? Transport.boat
      : Transport.car;
}

class JourneyScene {
  const JourneyScene({
    required this.trip,
    required this.tripNumber,
    this.from,
    this.to,
    this.transport,
  });

  final Trip trip;
  final int tripNumber;
  final GeoPoint? from;
  final GeoPoint? to;
  final Transport? transport;

  double get distanceKm =>
      from == null || to == null ? 0 : from!.distanceTo(to!);
}

class JourneyTimeline {
  JourneyTimeline({required this.wrapped, required WorldMap map})
    : scenes = _buildScenes(wrapped, map);

  static const sceneDuration = Duration(seconds: 3);
  final TravelWrapped wrapped;
  final List<JourneyScene> scenes;

  Duration get duration => sceneDuration * scenes.length;

  ({JourneyScene scene, double progress}) at(double normalizedTime) {
    final position = normalizedTime.clamp(0.0, 1.0) * scenes.length;
    final index = position.floor().clamp(0, scenes.length - 1);
    return (scene: scenes[index], progress: (position - index).clamp(0.0, 1.0));
  }

  static List<JourneyScene> _buildScenes(TravelWrapped wrapped, WorldMap map) {
    final scenes = <JourneyScene>[];
    final trips = [...wrapped.trips]
      ..sort((a, b) => a.startDate.compareTo(b.startDate));
    for (var index = 0; index < trips.length; index++) {
      final trip = trips[index];
      final stops = trip.stops.where((point) => point.isValid).toList();
      if (stops.isEmpty) {
        scenes.add(JourneyScene(trip: trip, tripNumber: index + 1));
        continue;
      }
      final points = <GeoPoint>[];
      for (final point in [
        if (trip.originPoint != null) trip.originPoint!,
        ...stops,
      ]) {
        if (point.isValid &&
            (points.isEmpty || points.last.distanceTo(point) >= 1)) {
          points.add(point);
        }
      }
      if (points.length < 2) {
        scenes.add(
          JourneyScene(
            trip: trip,
            tripNumber: index + 1,
            to: points.firstOrNull,
          ),
        );
        continue;
      }
      for (var leg = 1; leg < points.length; leg++) {
        final from = points[leg - 1];
        final to = points[leg];
        scenes.add(
          JourneyScene(
            trip: trip,
            tripNumber: index + 1,
            from: from,
            to: to,
            transport: classifyTransport(from, to, map),
          ),
        );
      }
    }
    if (scenes.isEmpty) throw ArgumentError('El Wrapped no contiene viajes.');
    return List.unmodifiable(scenes);
  }
}
