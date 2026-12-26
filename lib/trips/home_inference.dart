import 'dart:math' as math;

import '../timeline/timeline_history.dart';
import 'photo_metadata.dart';
import 'photo_source_classifier.dart';
import 'trip.dart';
import 'trip_route_cleaner.dart';

class HomeInferenceResult {
  const HomeInferenceResult({
    required this.point,
    required this.nightCount,
    required this.periodCount,
    required this.spanDays,
    required this.fromNightClusters,
  });

  final GeoPoint point;
  final int nightCount;
  final int periodCount;
  final int spanDays;
  final bool fromNightClusters;
}

const _homeClusterRadiusKm = 60.0;
const _maxNoHomeGapDays = 7;

class _NightPlace {
  const _NightPlace(this.location, this.night);

  final GeoPoint location;
  final DateTime night;
}

class _HomeCluster {
  _HomeCluster(this.anchor);

  final GeoPoint anchor;
  final List<GeoPoint> points = [];
  final Set<String> nights = {};
  final List<DateTime> nightDates = [];
  final Set<String> days = {};
  final List<DateTime> dayDates = [];

  void addPoint(GeoPoint point) {
    points.add(point);
  }

  GeoPoint get medoid {
    if (points.length == 1) return points.first;
    var best = points.first;
    var bestScore = double.infinity;
    for (final candidate in points) {
      var score = 0.0;
      for (final other in points) {
        score += candidate.distanceTo(other);
      }
      if (score < bestScore) {
        bestScore = score;
        best = candidate;
      }
    }
    return best;
  }
}

String _nightKey(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

DateTime _day(DateTime date) => DateTime(date.year, date.month, date.day);

DateTime? _nightDateFor(DateTime localTime) {
  final hour = localTime.hour;
  if (hour >= 20) return _day(localTime);
  if (hour < 8) return _day(localTime.subtract(const Duration(days: 1)));
  return null;
}

int _periodCount(List<DateTime> dates) {
  if (dates.isEmpty) return 0;
  final sorted = [...dates]..sort();
  var periods = 1;
  for (var i = 1; i < sorted.length; i++) {
    if (sorted[i].difference(sorted[i - 1]).inDays > _maxNoHomeGapDays) {
      periods++;
    }
  }
  return periods;
}

/// Infers home from where the user repeatedly spends nights, rather than from
/// raw photo volume. Falls back to repeated daytime days for galleries without
/// nighttime timestamps. Manual home in settings always takes precedence.
HomeInferenceResult? inferHome(
  Iterable<PhotoMetadata> photos, {
  double radiusKm = 50,
  Iterable<TimelineRecord> timelineRecords = const [],
}) {
  final usable =
      photos
          .where(
            (photo) =>
                photo.sourceKind == PhotoSourceKind.camera &&
                !photo.fromTimeline &&
                isPlausibleTripPoint(photo.location),
          )
          .toList()
        ..sort((a, b) => a.takenAt.compareTo(b.takenAt));
  if (usable.isEmpty && timelineRecords.isEmpty) return null;

  final nightPlaces = <_NightPlace>[];
  for (final photo in usable) {
    final night = _nightDateFor(photo.takenAt);
    if (night == null) continue;
    nightPlaces.add(_NightPlace(photo.location, night));
  }
  // Timeline visits during nights are an additional reliable signal.
  for (final record in timelineRecords) {
    if (!isPlausibleTripPoint(record.location)) continue;
    var cursor = _day(record.start).subtract(const Duration(days: 1));
    var inspected = 0;
    while (!cursor.isAfter(_day(record.end)) && inspected < 20) {
      final windowStart = cursor.add(const Duration(hours: 20));
      final windowEnd = cursor.add(const Duration(days: 1, hours: 8));
      if (record.start.isBefore(windowEnd) && record.end.isAfter(windowStart)) {
        nightPlaces.add(_NightPlace(record.location, cursor));
      }
      cursor = cursor.add(const Duration(days: 1));
      inspected++;
    }
  }

  final nightClusters = _clusterPlaces(
    nightPlaces,
    locationOf: (place) => place.location,
    dateOf: (place) => place.night,
  );
  final nightCandidates = <_HomeCandidate>[];
  for (final cluster in nightClusters) {
    final dates = [...cluster.nightDates]..sort();
    if (dates.isEmpty) continue;
    final spanDays = dates.last.difference(dates.first).inDays;
    final periods = _periodCount(dates);
    final count = cluster.nights.length;
    if (count < 3 || spanDays < 21) continue;
    if (periods < 2 && count < 6) continue;
    nightCandidates.add(
      _HomeCandidate(
        cluster: cluster,
        point: cluster.medoid,
        count: count,
        periods: periods,
        spanDays: spanDays,
        lastDate: dates.last,
        fromNights: true,
      ),
    );
  }
  if (nightCandidates.isNotEmpty) {
    nightCandidates.sort((a, b) {
      final byRecent = b.lastDate.compareTo(a.lastDate);
      if (byRecent != 0) return byRecent;
      return b.count.compareTo(a.count);
    });
    final best = nightCandidates.first;
    return HomeInferenceResult(
      point: best.point,
      nightCount: best.count,
      periodCount: best.periods,
      spanDays: best.spanDays,
      fromNightClusters: true,
    );
  }

  // Fallback for galleries where timestamps are always around midday.
  final dayPlaces = <_NightPlace>[];
  for (final photo in usable) {
    dayPlaces.add(_NightPlace(photo.location, _day(photo.takenAt)));
  }
  final dayClusters = _clusterPlaces(
    dayPlaces,
    locationOf: (place) => place.location,
    dateOf: (place) => place.night,
  );
  final candidates = <_HomeCandidate>[];
  for (final cluster in dayClusters) {
    final dates = [...cluster.dayDates]..sort();
    if (dates.isEmpty) continue;
    final spanDays = dates.last.difference(dates.first).inDays;
    final periods = _periodCount(dates);
    final count = cluster.days.length;
    if (count < 3 || spanDays < 30) continue;
    if (periods < 3 && count < 7) continue;
    candidates.add(
      _HomeCandidate(
        cluster: cluster,
        point: cluster.medoid,
        count: count,
        periods: periods,
        spanDays: spanDays,
        lastDate: dates.last,
        fromNights: false,
      ),
    );
  }
  if (candidates.isEmpty) return null;
  candidates.sort((a, b) {
    final byCount = b.count.compareTo(a.count);
    if (byCount != 0) return byCount;
    return b.lastDate.compareTo(a.lastDate);
  });
  final best = candidates.first;
  return HomeInferenceResult(
    point: best.point,
    nightCount: 0,
    periodCount: best.periods,
    spanDays: best.spanDays,
    fromNightClusters: false,
  );
}

class _HomeCandidate {
  const _HomeCandidate({
    required this.cluster,
    required this.point,
    required this.count,
    required this.periods,
    required this.spanDays,
    required this.lastDate,
    required this.fromNights,
  });

  final _HomeCluster cluster;
  final GeoPoint point;
  final int count;
  final int periods;
  final int spanDays;
  final DateTime lastDate;
  final bool fromNights;
}

List<_HomeCluster> _clusterPlaces<T>(
  List<T> places, {
  required GeoPoint Function(T) locationOf,
  required DateTime Function(T) dateOf,
}) {
  final clusters = <_HomeCluster>[];
  for (final place in places) {
    final point = locationOf(place);
    _HomeCluster? match;
    for (final cluster in clusters) {
      if (cluster.anchor.distanceTo(point) <= _homeClusterRadiusKm) {
        match = cluster;
        break;
      }
    }
    final cluster = match ?? _HomeCluster(point);
    if (match == null) clusters.add(cluster);
    cluster.addPoint(point);
    final date = dateOf(place);
    if (cluster.nights.add(_nightKey(date))) {
      cluster.nightDates.add(date);
    }
    if (cluster.days.add(_nightKey(date))) {
      cluster.dayDates.add(date);
    }
  }
  return clusters;
}

double homeDistanceKm(GeoPoint point, GeoPoint? home) =>
    home == null ? double.infinity : point.distanceTo(home);

bool isWithinHomeRadius(GeoPoint point, GeoPoint? home, double radiusKm) =>
    home != null && point.distanceTo(home) <= math.max(radiusKm, 0);
