import '../wrapped/travel_wrapped.dart';
import 'trip.dart';
import 'trip_path.dart';
import '../l10n/tripply_strings.dart';

const routeClusterRadiusKm = 40.0;
const routeIsolatedJumpKm = 1500.0;
const routeMaxPlausibleSpeedKmh = 1300.0;

/// Rejects invalid coordinates, especially the common 0,0 GPS placeholder.
bool isPlausibleTripPoint(GeoPoint point) {
  if (!point.isValid) return false;
  if (point.latitude.abs() < 0.2 && point.longitude.abs() < 0.2) return false;
  return true;
}

class _PointCluster<T> {
  _PointCluster(this.anchor);

  final GeoPoint anchor;
  final List<T> members = [];
}

/// Groups items into spatial clusters and drops isolated singleton clusters
/// when a coherent group of nearby/confirmed points exists.
///
/// When every cluster is an isolated single point, [reference] (usually the
/// home or previous destination) decides which one is credible; without a
/// reference the earliest cluster is kept.
List<_PointCluster<T>> _coherentClusters<T>(
  List<T> sorted,
  GeoPoint Function(T) locationOf, {
  GeoPoint? reference,
}) {
  final clusters = <_PointCluster<T>>[];
  for (final item in sorted) {
    final point = locationOf(item);
    _PointCluster<T>? match;
    for (final cluster in clusters) {
      if (cluster.anchor.distanceTo(point) <= routeClusterRadiusKm) {
        match = cluster;
        break;
      }
    }
    if (match == null) {
      match = _PointCluster<T>(point);
      clusters.add(match);
    }
    match.members.add(item);
  }
  if (clusters.length <= 1) return clusters;

  // Connected components of clusters that are not implausibly far apart.
  final group = List<int>.generate(clusters.length, (index) => index);
  int find(int index) {
    var current = index;
    while (group[current] != current) {
      group[current] = group[group[current]];
      current = group[current];
    }
    return current;
  }

  void union(int a, int b) {
    final rootA = find(a);
    final rootB = find(b);
    if (rootA != rootB) group[rootB] = rootA;
  }

  for (var i = 0; i < clusters.length; i++) {
    for (var j = i + 1; j < clusters.length; j++) {
      if (clusters[i].anchor.distanceTo(clusters[j].anchor) <=
          routeIsolatedJumpKm) {
        union(i, j);
      }
    }
  }

  final componentSizes = <int, int>{};
  final componentMembers = <int, int>{};
  for (var index = 0; index < clusters.length; index++) {
    final root = find(index);
    componentSizes[root] = (componentSizes[root] ?? 0) + 1;
    componentMembers[root] =
        (componentMembers[root] ?? 0) + clusters[index].members.length;
  }

  final hasCoherentGroup = componentSizes.values.any((size) => size >= 2);
  if (hasCoherentGroup) {
    // Drop components made of a single cluster with a single member: one
    // isolated photo/stop far from the rest is a GPS outlier.
    final droppedRoots = <int>{
      for (final entry in componentSizes.entries)
        if (entry.value == 1 && (componentMembers[entry.key] ?? 0) == 1)
          entry.key,
    };
    return [
      for (var index = 0; index < clusters.length; index++)
        if (!droppedRoots.contains(find(index))) clusters[index],
    ];
  }

  // Every cluster is a lone point far from the others. Keep the one closest
  // to the reference, or the earliest one when there is no reference.
  var keep = 0;
  if (reference != null) {
    var bestKm = double.infinity;
    for (var index = 0; index < clusters.length; index++) {
      final distance = clusters[index].anchor.distanceTo(reference);
      if (distance < bestKm) {
        bestKm = distance;
        keep = index;
      }
    }
  }
  return [clusters[keep]];
}

/// Removes isolated/misplaced photos that would create impossible jumps.
///
/// Photos with GPS 0,0 are dropped. A single photo far away from a coherent
/// group (or implying an impossible speed from its time neighbours) is
/// treated as a GPS outlier and removed from the stop route. Legitimate trips
/// with several photos at a remote destination are preserved.
List<T> filterPlausiblePhotos<T>(
  Iterable<T> photos, {
  required GeoPoint Function(T) locationOf,
  required DateTime Function(T) timeOf,
  GeoPoint? reference,
}) {
  final valid = photos
      .where((photo) => isPlausibleTripPoint(locationOf(photo)))
      .toList(growable: false);
  if (valid.length <= 1) return valid.toList(growable: false);
  final sorted = valid.toList()..sort((a, b) => timeOf(a).compareTo(timeOf(b)));

  final clusters = _coherentClusters(sorted, locationOf, reference: reference);
  if (clusters.length <= 1) return sorted;
  final kept = <T>{for (final cluster in clusters) ...cluster.members};

  // Speed check against the immediate temporally valid neighbours.
  final dropped = <T>{};
  for (final photo in kept) {
    if (clusters.any(
      (cluster) =>
          cluster.members.length > 1 && cluster.members.contains(photo),
    )) {
      continue;
    }
    final point = locationOf(photo);
    final position = sorted.indexOf(photo);
    final neighbours = <T>[
      if (position > 0) sorted[position - 1],
      if (position + 1 < sorted.length) sorted[position + 1],
    ];
    for (final neighbour in neighbours) {
      final neighbourPoint = locationOf(neighbour);
      final distance = point.distanceTo(neighbourPoint);
      if (distance <= routeClusterRadiusKm) continue;
      final seconds = timeOf(
        photo,
      ).difference(timeOf(neighbour)).inSeconds.abs();
      if (seconds == 0) {
        dropped.add(photo);
        break;
      }
      final speed = distance / (seconds / 3600.0);
      if (speed > routeMaxPlausibleSpeedKmh) {
        dropped.add(photo);
        break;
      }
    }
  }
  if (dropped.isEmpty) return sorted.where(kept.contains).toList();
  kept.removeAll(dropped);
  return sorted.where(kept.contains).toList();
}

class CleanedTripStops {
  const CleanedTripStops({required this.stops, required this.discarded});

  /// Cluster representatives in visit order, without loops or far outliers.
  final List<GeoPoint> stops;

  /// Points ignored because they were invalid, repeated or isolated outliers.
  final List<GeoPoint> discarded;
}

GeoPoint _medoid(List<GeoPoint> members) {
  if (members.length == 1) return members.first;
  var best = members.first;
  var bestScore = double.infinity;
  for (final candidate in members) {
    var score = 0.0;
    for (final other in members) {
      score += candidate.distanceTo(other);
    }
    if (score < bestScore) {
      bestScore = score;
      best = candidate;
    }
  }
  return best;
}

/// Clusters nearby stops, removes duplicates/round trips and drops isolated
/// far outliers so one trip produces a single coherent destination route.
CleanedTripStops cleanTripStops(
  Iterable<GeoPoint> rawStops, {
  GeoPoint? reference,
}) {
  final discarded = <GeoPoint>[];
  final valid = <GeoPoint>[];
  for (final point in rawStops) {
    if (isPlausibleTripPoint(point)) {
      valid.add(point);
    } else {
      discarded.add(point);
    }
  }
  if (valid.isEmpty) {
    return CleanedTripStops(stops: const [], discarded: discarded);
  }

  final clusters = _coherentClusters<GeoPoint>(
    valid,
    (point) => point,
    reference: reference,
  );
  final kept = <GeoPoint>{for (final cluster in clusters) ...cluster.members};
  for (final point in valid) {
    if (!kept.contains(point)) discarded.add(point);
  }

  return CleanedTripStops(
    stops: List.unmodifiable(
      clusters.map((cluster) => _medoid(cluster.members)),
    ),
    discarded: List.unmodifiable(discarded),
  );
}

/// One itinerary shared by the animation, statistics and passport stamps.
class TripRoute {
  const TripRoute({
    required this.trip,
    required this.origin,
    required this.originLabel,
    required this.destination,
    required this.destinationLabel,
    required this.discardedStops,
    required this.path,
    this.routedLegs,
  });

  final Trip trip;
  final GeoPoint? origin;
  final String originLabel;
  final GeoPoint? destination;
  final String destinationLabel;
  final List<GeoPoint> discardedStops;
  final TripPath path;
  final List<TripPath>? routedLegs;

  bool get hasOrigin => origin != null;
  int get legCount => path.stops.length > 1 ? path.stops.length - 1 : 1;

  double get distanceKm =>
      routedLegs?.fold<double>(0, (sum, leg) => sum + leg.distanceKm) ??
      path.distanceKm;

  String get arrivalLabel =>
      destination != null &&
          trip.stops.isNotEmpty &&
          trip.stops.first.distanceTo(destination!) > .05
      ? tr('Última parada')
      : destinationLabel;

  bool get needsReview => discardedStops.isNotEmpty;

  String stopLabel(int index) {
    if (index < 0 || path.stops.length <= 1) return destinationLabel;
    if (index == 0) return originLabel;
    if (index == path.stops.length - 1) return arrivalLabel;
    final point = path.stops[index];
    if (trip.stops.isNotEmpty && trip.stops.first.distanceTo(point) < .05) {
      return destinationLabel;
    }
    return tr('Parada {0}', [index]);
  }
}

/// Builds coherent routes for all trips in chronological order.
List<TripRoute> buildTripRoutes(TravelWrapped wrapped) {
  final trips = [...wrapped.trips]
    ..sort((a, b) {
      final byStart = a.startDate.compareTo(b.startDate);
      return byStart != 0 ? byStart : a.id.compareTo(b.id);
    });
  final routes = <TripRoute>[];
  GeoPoint? previousDestination;
  var previousDestinationLabel = '';

  for (final trip in trips) {
    final rawOrigin = trip.originPoint;
    final validOrigin = rawOrigin != null && isPlausibleTripPoint(rawOrigin)
        ? rawOrigin
        : null;
    final cleaned = cleanTripStops(
      trip.stops,
      reference: validOrigin ?? previousDestination,
    );
    final ordered = <GeoPoint>[];
    for (final point in trip.itinerary.isEmpty ? trip.stops : trip.itinerary) {
      if (!isPlausibleTripPoint(point) || cleaned.discarded.contains(point)) {
        continue;
      }
      if (ordered.isEmpty || ordered.last.distanceTo(point) > .05) {
        ordered.add(point);
      }
    }
    final first = ordered.isEmpty ? null : ordered.first;
    final destination = ordered.isEmpty ? null : ordered.last;
    GeoPoint? origin;
    var originLabel = '';
    if (first != null &&
        validOrigin != null &&
        validOrigin.distanceTo(first) >= 1) {
      origin = validOrigin;
      final explicitName = trip.origin.trim();
      originLabel = explicitName.isNotEmpty ? explicitName : tr('Casa');
    } else if (validOrigin == null &&
        first != null &&
        previousDestination != null &&
        previousDestination.distanceTo(first) >= 1) {
      origin = previousDestination;
      originLabel = previousDestinationLabel;
    } else if (ordered.length > 1) {
      origin = ordered.removeAt(0);
      originLabel = tr('Primera parada');
    }

    final destinationName = trip.destination.trim().isNotEmpty
        ? trip.destination.trim()
        : tr('Destino');
    final path =
        wrapped.recordedPaths[trip.id] ?? TripPath.stops([?origin, ...ordered]);
    final route = TripRoute(
      trip: trip,
      origin: origin,
      originLabel: origin == null ? '' : originLabel,
      destination: destination,
      destinationLabel: destinationName,
      discardedStops: cleaned.discarded,
      path: path,
      routedLegs: wrapped.routedLegs[trip.id],
    );
    routes.add(route);
    if (destination != null) {
      previousDestination = destination;
      previousDestinationLabel = route.arrivalLabel;
    }
  }
  return routes;
}
