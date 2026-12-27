import 'dart:math' as math;

import '../../trips/trip.dart';
import '../../trips/trip_path.dart';
import '../../trips/trip_route_cleaner.dart';
import '../travel_wrapped.dart';
import '../stop_photos.dart';
import 'journey_track.dart';
import 'globe_flight.dart';
import 'world_map.dart';

export 'journey_track.dart' show wrapLongitude;

typedef Transport = TripTransport;

const planeDistanceThresholdKm = 1500.0;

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
  if (distance < 20) return Transport.car;
  if (distance >= planeDistanceThresholdKm) return Transport.plane;

  // Sample the straight corridor to see whether it actually crosses water.
  const samples = 32;
  var waterSamples = 0;
  for (var index = 1; index < samples; index++) {
    if (!map.isLand(interpolateLocation(from, to, index / samples))) {
      waterSamples++;
    }
  }
  final waterFraction = waterSamples / (samples - 1);
  if (waterFraction < .25) return Transport.car;
  if (_hasReasonableLandRoute(from, to, map, distance)) return Transport.car;
  return Transport.boat;
}

/// Coarse land connectivity check: returns true when a land-only detour is
/// plausible, avoiding marking ordinary coastal routes as boat trips.
bool _hasReasonableLandRoute(
  GeoPoint from,
  GeoPoint to,
  WorldMap map,
  double straightDistanceKm,
) {
  if ((to.longitude - from.longitude).abs() > 180) return false;
  const step = .5;
  const margin = 3.0;
  final minLat = math.max(-80.0, math.min(from.latitude, to.latitude) - margin);
  final maxLat = math.min(80.0, math.max(from.latitude, to.latitude) + margin);
  final minLon = math.min(from.longitude, to.longitude) - margin;
  final maxLon = math.max(from.longitude, to.longitude) + margin;
  final rows = ((maxLat - minLat) / step).ceil() + 1;
  final cols = ((maxLon - minLon) / step).ceil() + 1;
  if (rows <= 0 || cols <= 0 || rows * cols > 5000) return false;

  final land = List<bool>.filled(rows * cols, false);
  for (var row = 0; row < rows; row++) {
    for (var col = 0; col < cols; col++) {
      land[row * cols + col] = map.isLand(
        GeoPoint(minLat + row * step, minLon + col * step),
      );
    }
  }

  int? nearestLand(int row, int col) {
    int? best;
    var bestScore = double.infinity;
    for (var dr = -2; dr <= 2; dr++) {
      for (var dc = -2; dc <= 2; dc++) {
        final r = row + dr;
        final c = col + dc;
        if (r < 0 || c < 0 || r >= rows || c >= cols) continue;
        if (!land[r * cols + c]) continue;
        final score = dr * dr + dc * dc * 1.0;
        if (score < bestScore) {
          bestScore = score;
          best = r * cols + c;
        }
      }
    }
    return best;
  }

  final startRow = ((from.latitude - minLat) / step).round().clamp(0, rows - 1);
  final startCol = ((from.longitude - minLon) / step).round().clamp(
    0,
    cols - 1,
  );
  final endRow = ((to.latitude - minLat) / step).round().clamp(0, rows - 1);
  final endCol = ((to.longitude - minLon) / step).round().clamp(0, cols - 1);
  final start = nearestLand(startRow, startCol);
  final end = nearestLand(endRow, endCol);
  if (start == null || end == null) return false;
  if (start == end) return true;

  final distances = List<int>.filled(rows * cols, -1);
  final queue = <int>[start];
  distances[start] = 0;
  var head = 0;
  while (head < queue.length) {
    final current = queue[head++];
    if (current == end) break;
    final row = current ~/ cols;
    final col = current % cols;
    for (final (dr, dc) in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
      final nr = row + dr;
      final nc = col + dc;
      if (nr < 0 || nc < 0 || nr >= rows || nc >= cols) continue;
      final next = nr * cols + nc;
      if (!land[next] || distances[next] != -1) continue;
      distances[next] = distances[current] + 1;
      queue.add(next);
    }
  }
  final steps = distances[end];
  if (steps < 0) return false;
  final approximateKm = steps * step * 95.0;
  return approximateKm <= straightDistanceKm * 2.8 + 180;
}

class JourneyScene {
  JourneyScene({
    required this.trip,
    required this.tripNumber,
    required this.path,
    this.from,
    this.to,
    this.transport,
    this.originLabel = '',
    this.destinationLabel = '',
    this.arrivalLabel = '',
    this.discardedStops = const [],
    this.visitedDestinations = const [],
  });

  final Trip trip;
  final int tripNumber;
  final TripPath path;
  late final track = JourneyTrack(path, transport);
  late final GlobeFlight? flight =
      transport == Transport.plane && path.points.length > 1
      ? GlobeFlight(path)
      : null;
  final GeoPoint? from;
  final GeoPoint? to;
  final Transport? transport;
  final String originLabel;
  final String destinationLabel;
  final String arrivalLabel;
  final List<GeoPoint> discardedStops;

  /// Destinations visited up to this trip (used by the year heat map).
  final List<GeoPoint> visitedDestinations;

  double get distanceKm => path.distanceKm;

  bool get needsReview => discardedStops.isNotEmpty;
  bool get hasRoute => from != null && to != null;

  double stopProgress(int index) =>
      flight?.stopProgress(index) ?? track.stopProgress(index);

  String stopLabel(int? index) {
    if (index == null) return 'Recuerdos del viaje';
    if (index < 0 || path.stopIndices.length <= 1) return destinationLabel;
    if (index == path.stopIndices.length - 1) return arrivalLabel;
    final point = path.points[path.stopIndices.elementAt(index)];
    if (trip.stops.isNotEmpty && trip.stops.first.distanceTo(point) < .05) {
      return destinationLabel;
    }
    return index == 0 ? 'Primera parada' : 'Parada $index';
  }
}

enum JourneyMomentKind { cover, timeline, route, destination, stats }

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
    this.stopIndex,
  });

  final JourneyMomentKind kind;
  final Duration start;
  final Duration duration;
  final JourneyScene? scene;
  final Trip? trip;
  final int tripNumber;

  /// Candidate photos for a destination moment (up to 4, cover first).
  final List<String> photoIds;

  /// Target stop of a route leg or the location of the photo sequence.
  final int? stopIndex;

  double get arrivalProgress =>
      stopIndex == null || stopIndex! < 0 ? 1 : scene!.stopProgress(stopIndex!);

  double routeProgress(double progress) {
    final stop = stopIndex;
    if (stop == null || stop <= 0) return progress;
    final start = scene!.stopProgress(stop - 1);
    return start + (arrivalProgress - start) * progress;
  }

  Duration get end => start + duration;
}

class _MomentDraft {
  _MomentDraft({
    required this.kind,
    required this.duration,
    this.scene,
    this.trip,
    this.tripNumber = 0,
    this.photoIds = const [],
    this.stopIndex,
  });

  final JourneyMomentKind kind;
  Duration duration;
  final JourneyScene? scene;
  final Trip? trip;
  final int tripNumber;
  final List<String> photoIds;
  final int? stopIndex;
}

class JourneyTimeline {
  JourneyTimeline({required this.wrapped, required WorldMap map}) {
    _moments = List.unmodifiable(_buildMoments(wrapped, map));
  }

  static const coverDuration = Duration(seconds: 2);
  static const timelineDuration = Duration(milliseconds: 2200);
  static const sceneDuration = Duration(milliseconds: 2200);
  static const destinationPhotoDuration = Duration(milliseconds: 2250);
  static const destinationFallbackDuration = Duration(milliseconds: 2600);
  static const statsDuration = Duration(milliseconds: 5500);
  static const maxPhotosPerDestination = 4;
  static const maxTotalDuration = Duration(seconds: 40);

  final TravelWrapped wrapped;
  late final List<JourneyMoment> _moments;

  List<JourneyMoment> get moments => _moments;

  /// The same scene is reused by every leg of the trip.
  late final List<JourneyScene> scenes = List.unmodifiable(
    moments
        .where((moment) => moment.kind == JourneyMomentKind.route)
        .map((moment) => moment.scene!)
        .toSet(),
  );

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
    final routes = buildTripRoutes(wrapped);
    if (routes.isEmpty) throw ArgumentError('El Wrapped no contiene viajes.');
    final photoLimit = photoLimitFor(routes.length);

    final drafts = <_MomentDraft>[
      _MomentDraft(kind: JourneyMomentKind.cover, duration: coverDuration),
      _MomentDraft(
        kind: JourneyMomentKind.timeline,
        duration: timelineDuration,
      ),
    ];
    final visited = <GeoPoint>[];

    for (var index = 0; index < routes.length; index++) {
      final route = routes[index];
      final trip = route.trip;
      for (final i in route.path.stopIndices) {
        if (i > 0 || !route.hasOrigin) visited.add(route.path.points[i]);
      }
      var transport = trip.transportOverride;
      if (transport == null &&
          route.origin != null &&
          route.destination != null) {
        // Legacy trips lack an explicit choice. Classify their first leg.
        final nextStop = route.path.stopIndices.firstWhere(
          (index) => index > 0,
        );
        transport = classifyTransport(
          route.origin!,
          route.path.points[nextStop],
          map,
        );
      }
      final scene = JourneyScene(
        trip: trip,
        tripNumber: index + 1,
        path: route.path,
        from: route.origin,
        to: route.destination,
        transport: transport,
        originLabel: route.originLabel,
        destinationLabel: route.destinationLabel,
        arrivalLabel: route.arrivalLabel,
        discardedStops: route.discardedStops,
        visitedDestinations: List.unmodifiable(visited),
      );
      final groups = photosByStop(trip, route.path);
      final last = route.path.stopIndices.length - 1;
      void addPhotos(int? stop) {
        final ids = (groups[stop] ?? const <String>[])
            .take(photoLimit)
            .toList();
        if (ids.isEmpty &&
            (stop != last || groups.values.any((ids) => ids.isNotEmpty))) {
          return;
        }
        drafts.add(
          _MomentDraft(
            kind: JourneyMomentKind.destination,
            duration: ids.isEmpty
                ? destinationFallbackDuration
                : destinationPhotoDuration * ids.length,
            scene: scene,
            trip: trip,
            tripNumber: index + 1,
            stopIndex: stop,
            photoIds: ids,
          ),
        );
      }

      if (last > 0 && groups.containsKey(0)) addPhotos(0);
      for (var stop = last > 0 ? 1 : last; stop <= last; stop++) {
        drafts.add(
          _MomentDraft(
            kind: JourneyMomentKind.route,
            duration: sceneDuration,
            scene: scene,
            trip: trip,
            tripNumber: index + 1,
            stopIndex: stop,
          ),
        );
        addPhotos(stop);
      }
      if (groups.containsKey(null)) addPhotos(null);
    }

    drafts.add(
      _MomentDraft(kind: JourneyMomentKind.stats, duration: statsDuration),
    );
    _fitDurations(drafts);

    final moments = <JourneyMoment>[];
    var cursor = Duration.zero;
    for (final draft in drafts) {
      moments.add(
        JourneyMoment(
          kind: draft.kind,
          start: cursor,
          duration: draft.duration,
          scene: draft.scene,
          trip: draft.trip,
          tripNumber: draft.tripNumber,
          photoIds: draft.photoIds,
          stopIndex: draft.stopIndex,
        ),
      );
      cursor += draft.duration;
    }
    return moments;
  }

  /// Keeps the Wrapped within [maxTotalDuration] by shortening scenes
  /// proportionally while respecting per-scene minimum durations.
  static void _fitDurations(List<_MomentDraft> drafts) {
    final maxUs = maxTotalDuration.inMicroseconds;
    int totalUs() =>
        drafts.fold(0, (sum, draft) => sum + draft.duration.inMicroseconds);

    int floorUs(JourneyMomentKind kind) => switch (kind) {
      JourneyMomentKind.cover => const Duration(
        milliseconds: 1200,
      ).inMicroseconds,
      JourneyMomentKind.timeline => const Duration(
        milliseconds: 1000,
      ).inMicroseconds,
      JourneyMomentKind.route => const Duration(
        milliseconds: 900,
      ).inMicroseconds,
      JourneyMomentKind.destination => const Duration(
        milliseconds: 1200,
      ).inMicroseconds,
      JourneyMomentKind.stats => const Duration(
        milliseconds: 2200,
      ).inMicroseconds,
    };

    var total = totalUs();
    var guard = 0;
    while (total > maxUs && guard++ < 10) {
      final reducible = drafts
          .where((draft) => draft.duration.inMicroseconds > floorUs(draft.kind))
          .toList(growable: false);
      if (reducible.isEmpty) break;
      final excess = total - maxUs;
      final capacity = reducible.fold<int>(
        0,
        (sum, draft) =>
            sum + (draft.duration.inMicroseconds - floorUs(draft.kind)),
      );
      if (capacity <= 0) break;
      final fraction = math.min(1.0, excess / capacity);
      for (final draft in reducible) {
        final current = draft.duration.inMicroseconds;
        final floor = floorUs(draft.kind);
        final reduction = ((current - floor) * fraction).round();
        final next = math.max(floor, current - reduction);
        draft.duration = Duration(microseconds: next);
      }
      total = totalUs();
    }
  }
}
