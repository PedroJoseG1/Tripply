import 'dart:math' as math;

import '../../trips/trip.dart';
import '../../trips/trip_path.dart';
import '../../trips/trip_route_cleaner.dart';
import '../travel_wrapped.dart';
import '../stop_photos.dart';
import '../video/wrapped_clip.dart';
import 'journey_track.dart';
import 'globe_flight.dart';
import 'local_transport_planner.dart';
import 'terrain_router.dart';
import 'world_map.dart';
import '../../l10n/tripply_strings.dart';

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

/// Map geometry for a continuous run with one transport. A change of vehicle
/// can also change the projection (for example, from a road to a globe).
class JourneyMap {
  JourneyMap({
    required this.scene,
    required this.path,
    required this.transport,
    this.firstStop = 0,
  });

  final JourneyScene scene;
  final TripPath path;
  final Transport? transport;
  final int firstStop;
  bool get unavailable => path.points.isEmpty && scene.hasRoute;
  late final track = JourneyTrack(path, transport);
  late final GlobeFlight? flight =
      transport == Transport.plane && path.points.length > 1
      ? GlobeFlight(path)
      : null;

  String stopLabel(int index) => scene.stopLabel(firstStop + index);
  double stopProgress(int index) =>
      flight?.stopProgress(index) ?? track.stopProgress(index);
}

class JourneyScene {
  JourneyScene({
    required this.route,
    required this.tripNumber,
    required this.transport,
    required this.visitedDestinations,
    required this.legs,
    required this.legTransports,
  });

  final TripRoute route;
  final int tripNumber;
  final Transport? transport;
  final List<Transport> legTransports;
  final List<TripPath> legs;
  final List<GeoPoint> visitedDestinations;

  Trip get trip => route.trip;
  TripPath get path => route.path;
  GeoPoint? get from => route.origin;
  GeoPoint? get to => route.destination;
  String get originLabel => route.originLabel;
  String get destinationLabel => route.destinationLabel;
  String get arrivalLabel => route.arrivalLabel;
  List<GeoPoint> get discardedStops => route.discardedStops;
  double get distanceKm => legs.isEmpty
      ? route.distanceKm
      : legs.fold(0, (total, leg) => total + leg.distanceKm);
  bool get needsReview => route.needsReview;
  bool get hasRoute => from != null && to != null;

  // Consecutive legs with the same vehicle share their trail and camera.
  late final List<JourneyMap> _maps = _buildMaps();

  List<JourneyMap> _buildMaps() {
    if (legs.isEmpty) {
      return [JourneyMap(scene: this, path: path, transport: transport)];
    }
    final maps = <JourneyMap>[];
    var start = 0;
    while (start < legs.length) {
      final mode = legTransports[start];
      final points = legs[start].points.toList();
      final stops = [0, points.length - 1];
      var end = start + 1;
      while (end < legs.length &&
          legTransports[end] == mode &&
          points.isNotEmpty &&
          legs[end].points.isNotEmpty &&
          points.last.distanceTo(legs[end].points.first) < .00001) {
        points.addAll(legs[end].points.skip(1));
        stops.add(points.length - 1);
        end++;
      }
      final view = JourneyMap(
        scene: this,
        path: end == start + 1 ? legs[start] : TripPath(points, stops),
        transport: mode,
        firstStop: start,
      );
      maps.addAll(List.filled(end - start, view));
      start = end;
    }
    return maps;
  }

  JourneyMap mapForStop(int? stop) {
    if (stop == null) return _maps.last;
    return _maps[math.max(0, stop - 1)];
  }

  String stopLabel(int? index) =>
      index == null ? tr('Recuerdos del viaje') : route.stopLabel(index);
}

enum JourneyMomentKind { cover, timeline, route, destination, clip, stats }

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
    this.clip,
    this.stopIndex,
  });

  final JourneyMomentKind kind;
  final Duration start;
  final Duration duration;
  final JourneyScene? scene;
  final Trip? trip;
  final int tripNumber;

  /// Candidate photos for a destination moment, cover first.
  final List<String> photoIds;
  final WrappedClip? clip;

  /// Target stop of a route leg or the location of the photo sequence.
  final int? stopIndex;

  JourneyMap get view => scene!.mapForStop(stopIndex);
  Transport? get transport => scene == null ? null : view.transport;

  double get arrivalProgress => stopIndex == null || stopIndex! < 0
      ? 1
      : view.stopProgress(stopIndex! - view.firstStop);

  double routeProgress(double progress) {
    final stop = stopIndex;
    if (stop == null || stop <= 0) return progress;
    final start = view.stopProgress(stop - 1 - view.firstStop);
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
    this.clip,
    this.stopIndex,
  });

  final JourneyMomentKind kind;
  Duration duration;
  final JourneyScene? scene;
  final Trip? trip;
  final int tripNumber;
  final List<String> photoIds;
  final WrappedClip? clip;
  final int? stopIndex;
}

class JourneyTimeline {
  JourneyTimeline({
    required this.wrapped,
    required WorldMap map,
    this.clips = const {},
  }) {
    _moments = List.unmodifiable(_buildMoments(wrapped, map, clips));
  }

  /// Older Wrappeds stored approximate geometry. Rebuild only for playback,
  /// keeping the original trips and their photo coordinates intact.
  static Future<JourneyTimeline> prepare({
    required TravelWrapped wrapped,
    required WorldMap map,
    Map<String, WrappedClip> clips = const {},
  }) async {
    if (wrapped.hasNetworkRoutes) {
      return JourneyTimeline(wrapped: wrapped, map: map, clips: clips);
    }
    final requests = <String, (TripPath, List<Transport>)>{};
    for (final route in buildTripRoutes(wrapped)) {
      if (route.path.stops.length < 2) continue;
      requests[route.trip.id] = (route.path, _modes(wrapped, route, map));
    }
    if (requests.isEmpty) {
      return JourneyTimeline(wrapped: wrapped, map: map, clips: clips);
    }
    final legs = await planLocalRoutes(requests, map: map);
    return JourneyTimeline(
      clips: clips,
      wrapped: TravelWrapped(
        id: wrapped.id,
        year: wrapped.year,
        createdAt: wrapped.createdAt,
        trips: wrapped.trips,
        recordedPaths: wrapped.recordedPaths,
        legTransports: wrapped.legTransports,
        routedLegs: legs,
        hasNetworkRoutes: true,
      ),
      map: map,
    );
  }

  static List<Transport> _modes(
    TravelWrapped wrapped,
    TripRoute route,
    WorldMap map,
  ) {
    final selected = wrapped.legTransports[route.trip.id];
    final stops = route.path.stops;
    if (selected != null && selected.length == stops.length - 1) {
      return selected;
    }
    return [
      for (var i = 1; i < stops.length; i++)
        route.trip.transportOverride ??
            classifyTransport(stops[i - 1], stops[i], map),
    ];
  }

  static const coverDuration = Duration(seconds: 2);
  static const timelineDuration = Duration(milliseconds: 2200);
  static const sceneDuration = Duration(milliseconds: 2200);
  static const destinationPhotoDuration = photoDuration;
  static const destinationFallbackDuration = Duration(milliseconds: 2600);
  static const statsDuration = Duration(milliseconds: 5500);
  static const maxPhotosPerDestination = maxPhotosPerStop;
  static const maxTotalDuration = maxWrappedDuration;

  final TravelWrapped wrapped;
  final Map<String, WrappedClip> clips;
  // Stable across launches and independent of the order clips were selected.
  late final int? clipRevision = clips.isEmpty
      ? null
      : wrapped.trips.fold<int>(
          0,
          (key, trip) =>
              (key * 31 + (clips[trip.id]?.revision ?? 0)) & 0x7fffffffffffffff,
        );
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
      throw StateError(tr('El Wrapped no contiene viajes.'));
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
    Map<String, WrappedClip> clips,
  ) {
    final routes = buildTripRoutes(wrapped);
    if (routes.isEmpty) {
      throw ArgumentError(tr('El Wrapped no contiene viajes.'));
    }
    final photoLimit = photoLimitFor(routes.length);

    final drafts = <_MomentDraft>[
      _MomentDraft(kind: JourneyMomentKind.cover, duration: coverDuration),
      _MomentDraft(
        kind: JourneyMomentKind.timeline,
        duration: timelineDuration,
      ),
    ];
    final visited = <GeoPoint>[];
    final router = TerrainRouter(map.coast);

    for (var index = 0; index < routes.length; index++) {
      final route = routes[index];
      final trip = route.trip;
      for (final i in route.path.stopIndices) {
        if (i > 0 || !route.hasOrigin) visited.add(route.path.points[i]);
      }
      final modes = _modes(wrapped, route, map);
      // Older Wrappeds have no saved geometry. Never draw an unsafe shortcut.
      final saved = route.routedLegs;
      final legs = saved != null && saved.length == modes.length
          ? saved
          : router.plan(route.path, modes);
      final scene = JourneyScene(
        route: route,
        tripNumber: index + 1,
        transport: modes.firstOrNull ?? trip.transportOverride,
        legTransports: modes,
        legs: legs,
        visitedDestinations: List.unmodifiable(visited),
      );
      final groups = photosByStop(trip, route.path);
      final clip = clips[trip.id];
      final last = route.path.stopIndices.length - 1;
      void addPhotos(int? stop) {
        final ids = (groups[stop] ?? const <String>[])
            .take(photoLimit)
            .toList();
        if (ids.isEmpty &&
            (clip != null ||
                stop != last ||
                groups.values.any((ids) => ids.isNotEmpty))) {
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
      if (clip != null) {
        drafts.add(
          _MomentDraft(
            kind: JourneyMomentKind.clip,
            duration: clip.duration,
            scene: scene,
            trip: trip,
            tripNumber: index + 1,
            stopIndex: last,
            clip: clip,
          ),
        );
      }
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
          clip: draft.clip,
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

    int floorUs(_MomentDraft draft) => switch (draft.kind) {
      JourneyMomentKind.clip => draft.duration.inMicroseconds,
      JourneyMomentKind.cover => const Duration(
        milliseconds: 1200,
      ).inMicroseconds,
      JourneyMomentKind.timeline => const Duration(
        milliseconds: 1000,
      ).inMicroseconds,
      JourneyMomentKind.route => const Duration(
        milliseconds: 900,
      ).inMicroseconds,
      JourneyMomentKind.destination =>
        draft.photoIds.isEmpty
            ? const Duration(milliseconds: 1200).inMicroseconds
            : minimumPhotoDuration.inMicroseconds * draft.photoIds.length,
      JourneyMomentKind.stats => const Duration(
        milliseconds: 2200,
      ).inMicroseconds,
    };

    var total = totalUs();
    var guard = 0;
    while (total > maxUs && guard++ < 10) {
      final reducible = drafts
          .where((draft) => draft.duration.inMicroseconds > floorUs(draft))
          .toList(growable: false);
      if (reducible.isEmpty) break;
      final excess = total - maxUs;
      final capacity = reducible.fold<int>(
        0,
        (sum, draft) => sum + (draft.duration.inMicroseconds - floorUs(draft)),
      );
      if (capacity <= 0) break;
      final fraction = math.min(1.0, excess / capacity);
      for (final draft in reducible) {
        final current = draft.duration.inMicroseconds;
        final floor = floorUs(draft);
        final reduction = ((current - floor) * fraction).round();
        final next = math.max(floor, current - reduction);
        draft.duration = Duration(microseconds: next);
      }
      total = totalUs();
    }
  }
}
