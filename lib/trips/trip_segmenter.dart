import 'dart:math' as math;

import '../timeline/timeline_history.dart';
import 'photo_metadata.dart';
import 'trip.dart';
import 'trip_route_cleaner.dart';

const _fallbackMaxGapDays = 4;
const _awayMaxGapDays = 10;
const _timelineMaxGap = Duration(days: 3);

DateTime _day(DateTime date) => DateTime(date.year, date.month, date.day);

/// Keep the visit sequence independent of the ranking used for the title.
List<GeoPoint> _visitOrder(Iterable<GeoPoint> points, List<GeoPoint> stops) {
  if (stops.length < 2) return const [];
  final ordered = <GeoPoint>[];
  for (final point in points) {
    GeoPoint? nearest;
    var distance = routeClusterRadiusKm * 2;
    for (final stop in stops) {
      final km = point.distanceTo(stop);
      if (km < distance) {
        nearest = stop;
        distance = km;
      }
    }
    if (nearest != null && (ordered.isEmpty || ordered.last != nearest)) {
      ordered.add(nearest);
    }
  }
  return ordered;
}

class _DestCluster {
  _DestCluster(this.anchor);

  final GeoPoint anchor;
  final List<PhotoMetadata> members = [];

  GeoPoint get medoid {
    if (members.length == 1) return members.first.location;
    var best = members.first.location;
    var bestScore = double.infinity;
    for (final candidate in members) {
      var score = 0.0;
      for (final other in members) {
        score += candidate.location.distanceTo(other.location);
      }
      if (score < bestScore) {
        bestScore = score;
        best = candidate.location;
      }
    }
    return best;
  }
}

int _nightCount(List<PhotoMetadata> photos) {
  final nights = <String>{};
  for (final photo in photos) {
    final hour = photo.takenAt.hour;
    if (hour >= 20) {
      final d = _day(photo.takenAt);
      nights.add('${d.year}-${d.month}-${d.day}');
    } else if (hour < 8) {
      final d = _day(photo.takenAt.subtract(const Duration(days: 1)));
      nights.add('${d.year}-${d.month}-${d.day}');
    }
  }
  return nights.length;
}

Trip? _buildPhotoTrip(List<PhotoMetadata> group, {required GeoPoint? home}) {
  if (group.isEmpty) return null;
  // Cluster photos by area; choose main destination by photos/nights/days.
  final clusters = <_DestCluster>[];
  for (final photo in group) {
    _DestCluster? match;
    for (final cluster in clusters) {
      if (cluster.anchor.distanceTo(photo.location) <= routeClusterRadiusKm) {
        match = cluster;
        break;
      }
    }
    final cluster = match ?? _DestCluster(photo.location);
    if (match == null) clusters.add(cluster);
    cluster.members.add(photo);
  }
  final ranked = [...clusters]
    ..sort((a, b) {
      final aDays = a.members.map((p) => _day(p.takenAt)).toSet().length;
      final bDays = b.members.map((p) => _day(p.takenAt)).toSet().length;
      final aNights = _nightCount(a.members);
      final bNights = _nightCount(b.members);
      final aScore = aNights * 3 + aDays * 2 + a.members.length;
      final bScore = bNights * 3 + bDays * 2 + b.members.length;
      final byScore = bScore.compareTo(aScore);
      if (byScore != 0) return byScore;
      return b.members.length.compareTo(a.members.length);
    });
  final main = ranked.first;
  final stops = <GeoPoint>[main.medoid];
  for (final cluster in clusters) {
    if (identical(cluster, main)) continue;
    stops.add(cluster.medoid);
  }
  final days = group.map((p) => _day(p.takenAt)).toSet();
  final isDayTrip = days.length == 1;
  final nights = _nightCount(group);
  var confidenceScore = 0;
  if (home != null) confidenceScore += 2;
  if (!isDayTrip) confidenceScore += 2;
  if (nights >= 1) confidenceScore += 2;
  if (group.length >= 3) {
    confidenceScore += 2;
  } else if (group.length >= 2) {
    confidenceScore += 1;
  }
  if (isDayTrip && group.length >= 3 && home != null) confidenceScore += 2;
  if (home == null) confidenceScore = math.min(confidenceScore, 5);
  final confidence = confidenceScore >= 6
      ? TripConfidence.high
      : confidenceScore >= 3
      ? TripConfidence.medium
      : TripConfidence.low;
  final bounds = cleanTripStops(stops, reference: home).stops;
  if (bounds.isEmpty) return null;
  return Trip(
    id: 'gallery-${group.first.id}',
    destination: bounds.first.label,
    startDate: group.first.takenAt,
    endDate: group.last.takenAt,
    source: TripSource.gallery,
    originPoint: home,
    stops: bounds,
    itinerary: _visitOrder(group.map((photo) => photo.location), bounds),
    photoIds: [for (final photo in group) photo.id],
    photoPositions: [for (final photo in group) photo.position],
    isDayTrip: isDayTrip,
    confidence: confidence,
  );
}

/// Segments trusted camera photos into away stays, closing on return home
/// instead of only on days without photos. Day outings are marked as
/// escape/day trips.
List<Trip> segmentPhotoTrips(
  List<PhotoMetadata> photos, {
  GeoPoint? home,
  double homeRadiusKm = 50,
}) {
  final sorted =
      photos
          .where(
            (photo) =>
                photo.isTrustedCamera && isPlausibleTripPoint(photo.location),
          )
          .toList()
        ..sort((a, b) => a.takenAt.compareTo(b.takenAt));
  if (sorted.isEmpty) return [];

  final groups = <List<PhotoMetadata>>[];
  var current = <PhotoMetadata>[];
  void finish() {
    if (current.isNotEmpty) {
      groups.add(current);
      current = <PhotoMetadata>[];
    }
  }

  for (final photo in sorted) {
    if (home != null && photo.location.distanceTo(home) <= homeRadiusKm) {
      finish();
      continue;
    }
    if (current.isNotEmpty) {
      final gapDays = photo.takenAt.difference(current.last.takenAt).inDays;
      if (home != null) {
        if (gapDays > _awayMaxGapDays) finish();
      } else {
        final dayGap = _day(
          photo.takenAt,
        ).difference(_day(current.last.takenAt)).inDays;
        if (dayGap > _fallbackMaxGapDays) finish();
      }
    }
    current.add(photo);
  }
  finish();

  final trips = <Trip>[];
  for (final group in groups) {
    final trip = _buildPhotoTrip(group, home: home);
    if (trip != null) trips.add(trip);
  }
  return trips;
}

class _TimelineCluster {
  _TimelineCluster(this.anchor);

  final GeoPoint anchor;
  final List<TimelineRecord> records = [];
  Duration get duration => records.fold(
    Duration.zero,
    (sum, record) => sum + record.end.difference(record.start),
  );

  GeoPoint get medoid {
    final points = [for (final record in records) record.location];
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

/// Builds trips directly from imported Google Timeline stays, treated as a
/// source of truth for dates and places.
List<Trip> buildTimelineTrips(
  List<TimelineRecord>? records, {
  GeoPoint? home,
  double homeRadiusKm = 50,
}) {
  if (records == null || records.isEmpty || home == null) return const [];
  final visits = records.where((record) => record.isVisit).toList();
  final usable =
      (visits.isNotEmpty ? visits : records)
          .where((record) => isPlausibleTripPoint(record.location))
          .toList()
        ..sort((a, b) => a.start.compareTo(b.start));
  if (usable.isEmpty) return const [];

  final groups = <List<TimelineRecord>>[];
  var current = <TimelineRecord>[];
  void finish() {
    if (current.isNotEmpty) {
      groups.add([...current]);
      current = <TimelineRecord>[];
    }
  }

  for (final record in usable) {
    if (record.location.distanceTo(home) <= homeRadiusKm) {
      finish();
      continue;
    }
    if (current.isNotEmpty &&
        record.start.difference(current.last.end) > _timelineMaxGap) {
      finish();
    }
    current.add(record);
  }
  finish();

  final trips = <Trip>[];
  for (final group in groups) {
    final clusters = <_TimelineCluster>[];
    for (final record in group) {
      _TimelineCluster? match;
      for (final cluster in clusters) {
        if (cluster.anchor.distanceTo(record.location) <=
            routeClusterRadiusKm) {
          match = cluster;
          break;
        }
      }
      final cluster = match ?? _TimelineCluster(record.location);
      if (match == null) clusters.add(cluster);
      cluster.records.add(record);
    }
    final ranked = [...clusters]
      ..sort((a, b) {
        final byDuration = b.duration.compareTo(a.duration);
        if (byDuration != 0) return byDuration;
        return b.records.length.compareTo(a.records.length);
      });
    final main = ranked.first;
    final stops = <GeoPoint>[main.medoid];
    for (final cluster in clusters) {
      if (identical(cluster, main)) continue;
      stops.add(cluster.medoid);
    }
    final rawStops = cleanTripStops(stops, reference: home).stops;
    if (rawStops.isEmpty) continue;
    final start = group.first.start;
    final end = group.fold(
      group.first.end,
      (latest, record) => record.end.isAfter(latest) ? record.end : latest,
    );
    final isDayTrip = _day(start) == _day(end);
    trips.add(
      Trip(
        id: 'timeline-${start.millisecondsSinceEpoch}',
        destination: rawStops.first.label,
        startDate: start,
        endDate: end,
        source: TripSource.gallery,
        originPoint: home,
        stops: rawStops,
        itinerary: _visitOrder(
          group.map((record) => record.location),
          rawStops,
        ),
        isDayTrip: isDayTrip,
        confidence: isDayTrip ? TripConfidence.medium : TripConfidence.high,
        isTimelineDerived: true,
      ),
    );
  }
  return trips;
}

bool _datesOverlap(Trip a, Trip b) {
  final aStart = _day(a.startDate);
  final aEnd = _day(a.endDate);
  final bStart = _day(b.startDate).subtract(const Duration(days: 1));
  final bEnd = _day(b.endDate).add(const Duration(days: 1));
  return !aEnd.isBefore(bStart) && !aStart.isAfter(bEnd);
}

bool _locationsNear(Trip a, Trip b) {
  if (a.stops.isEmpty || b.stops.isEmpty) return true;
  for (final pa in a.stops) {
    for (final pb in b.stops) {
      if (pa.distanceTo(pb) <= 180) return true;
    }
  }
  return false;
}

/// Merges photo trips with Timeline trips using Timeline as source of truth
/// for dates/locations while keeping the photo ids of the photo trip.
List<Trip> mergePhotoAndTimelineTrips(
  List<Trip> photoTrips,
  List<Trip> timelineTrips,
) {
  final result = [...photoTrips];
  for (final timelineTrip in timelineTrips) {
    var matchedIndex = -1;
    for (var i = 0; i < result.length; i++) {
      if (_datesOverlap(result[i], timelineTrip) &&
          _locationsNear(result[i], timelineTrip)) {
        matchedIndex = i;
        break;
      }
    }
    if (matchedIndex < 0) {
      result.add(timelineTrip);
      continue;
    }
    final photoTrip = result[matchedIndex];
    final stops = timelineTrip.stops.isNotEmpty
        ? timelineTrip.stops
        : photoTrip.stops;
    result[matchedIndex] = Trip(
      id: photoTrip.id,
      destination: stops.isNotEmpty ? stops.first.label : photoTrip.destination,
      origin: photoTrip.origin,
      startDate: timelineTrip.startDate,
      endDate: timelineTrip.endDate,
      source: photoTrip.source,
      originPoint: photoTrip.originPoint ?? timelineTrip.originPoint,
      stops: stops,
      itinerary: timelineTrip.stops.isNotEmpty
          ? timelineTrip.itinerary
          : photoTrip.itinerary,
      photoIds: photoTrip.photoIds,
      photoPositions: photoTrip.photoPositions,
      confirmedPhotos: photoTrip.confirmedPhotos,
      albumName: photoTrip.albumName,
      albumPhotoIds: photoTrip.albumPhotoIds,
      excludedPhotoIds: photoTrip.excludedPhotoIds,
      coverPhotoId: photoTrip.coverPhotoId,
      transportOverride: photoTrip.transportOverride,
      isDayTrip: photoTrip.isDayTrip || timelineTrip.isDayTrip,
      confidence: photoTrip.confidence == TripConfidence.high
          ? TripConfidence.high
          : (timelineTrip.confidence ?? TripConfidence.medium),
      isTimelineDerived: true,
    );
  }
  result.sort((a, b) => a.startDate.compareTo(b.startDate));
  return result;
}
