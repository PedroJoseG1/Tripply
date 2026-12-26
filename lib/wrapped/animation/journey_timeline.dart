import 'dart:math' as math;

import '../../trips/trip.dart';
import '../travel_wrapped.dart';
import '../video/wrapped_stats.dart';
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

enum JourneyMomentKind { cover, route, destination, stats }

/// A timed segment of the Wrapped video.
class JourneyMoment {
  const JourneyMoment({
    required this.kind,
    required this.start,
    required this.duration,
    this.scene,
    this.trip,
    this.tripNumber = 0,
    this.photoIds = const [],
  });

  final JourneyMomentKind kind;
  final Duration start;
  final Duration duration;
  final JourneyScene? scene;
  final Trip? trip;
  final int tripNumber;

  /// Candidate photos for a destination moment (up to 4).
  final List<String> photoIds;

  Duration get end => start + duration;
}

class JourneyTimeline {
  JourneyTimeline({required this.wrapped, required WorldMap map}) {
    _moments = List.unmodifiable(_buildMoments(wrapped, map));
  }

  static const sceneDuration = Duration(seconds: 3);
  static const coverDuration = Duration(milliseconds: 2800);
  static const destinationIntroDuration = Duration(milliseconds: 400);
  static const destinationPhotoDuration = Duration(milliseconds: 1500);
  static const destinationFallbackDuration = Duration(milliseconds: 2400);
  static const statsDuration = Duration(milliseconds: 4800);
  static const maxPhotosPerDestination = 4;

  final TravelWrapped wrapped;
  late final List<JourneyMoment> _moments;

  List<JourneyMoment> get moments => _moments;

  /// Route scenes in chronological order (kept for transport tests and maps).
  late final List<JourneyScene> scenes = List.unmodifiable([
    for (final moment in moments)
      if (moment.kind == JourneyMomentKind.route) moment.scene!,
  ]);

  late final Duration duration = moments.isEmpty
      ? Duration.zero
      : moments.last.end;

  ({JourneyMoment moment, int index, double progress}) at(
    double normalizedTime,
  ) {
    final total = duration.inMicroseconds;
    if (moments.isEmpty || total <= 0) {
      throw StateError('El Wrapped no contiene viajes.');
    }
    final position = normalizedTime.clamp(0.0, 1.0) * total;
    var index = moments.length - 1;
    for (var i = 0; i < moments.length; i++) {
      final moment = moments[i];
      final end = (moment.start + moment.duration).inMicroseconds;
      if (position < end || i == moments.length - 1) {
        index = i;
        break;
      }
    }
    final moment = moments[index];
    final local = position - moment.start.inMicroseconds;
    final progress = moment.duration.inMicroseconds == 0
        ? 1.0
        : (local / moment.duration.inMicroseconds).clamp(0.0, 1.0);
    return (moment: moment, index: index, progress: progress);
  }

  static List<JourneyMoment> _buildMoments(
    TravelWrapped wrapped,
    WorldMap map,
  ) {
    final moments = <JourneyMoment>[];
    var cursor = Duration.zero;

    void add({
      required JourneyMomentKind kind,
      required Duration duration,
      JourneyScene? scene,
      Trip? trip,
      int tripNumber = 0,
      List<String> photoIds = const [],
    }) {
      moments.add(
        JourneyMoment(
          kind: kind,
          start: cursor,
          duration: duration,
          scene: scene,
          trip: trip,
          tripNumber: tripNumber,
          photoIds: photoIds,
        ),
      );
      cursor += duration;
    }

    add(kind: JourneyMomentKind.cover, duration: coverDuration);

    final trips = [...wrapped.trips]
      ..sort((a, b) {
        final byStart = a.startDate.compareTo(b.startDate);
        return byStart != 0 ? byStart : a.id.compareTo(b.id);
      });
    if (trips.isEmpty) throw ArgumentError('El Wrapped no contiene viajes.');

    for (var index = 0; index < trips.length; index++) {
      final trip = trips[index];
      final tripNumber = index + 1;
      final routeScenes = _routeScenesForTrip(trip, tripNumber, map);
      for (final scene in routeScenes) {
        add(
          kind: JourneyMomentKind.route,
          duration: sceneDuration,
          scene: scene,
          trip: trip,
          tripNumber: tripNumber,
        );
      }
      final photoIds = trip.allPhotoIds
          .take(maxPhotosPerDestination)
          .toList(growable: false);
      add(
        kind: JourneyMomentKind.destination,
        duration: photoIds.isEmpty
            ? destinationFallbackDuration
            : destinationIntroDuration +
                  destinationPhotoDuration * photoIds.length,
        trip: trip,
        tripNumber: tripNumber,
        photoIds: photoIds,
      );
    }

    add(kind: JourneyMomentKind.stats, duration: statsDuration);
    return moments;
  }

  static List<JourneyScene> _routeScenesForTrip(
    Trip trip,
    int tripNumber,
    WorldMap map,
  ) {
    final stops = trip.stops.where((point) => point.isValid).toList();
    if (stops.isEmpty) {
      return [JourneyScene(trip: trip, tripNumber: tripNumber)];
    }
    final points = tripRoutePoints(trip);
    if (points.length < 2) {
      return [
        JourneyScene(
          trip: trip,
          tripNumber: tripNumber,
          to: points.firstOrNull,
        ),
      ];
    }
    final scenes = <JourneyScene>[];
    for (var leg = 1; leg < points.length; leg++) {
      final from = points[leg - 1];
      final to = points[leg];
      scenes.add(
        JourneyScene(
          trip: trip,
          tripNumber: tripNumber,
          from: from,
          to: to,
          transport: classifyTransport(from, to, map),
        ),
      );
    }
    return scenes;
  }
}
