import 'trip.dart';
import 'trip_route_cleaner.dart';

class PhotoMetadata {
  const PhotoMetadata({
    required this.id,
    required this.takenAt,
    required this.location,
    this.fromTimeline = false,
  });

  final String id;
  final DateTime takenAt;
  final GeoPoint location;
  final bool fromTimeline;

  ConfirmedPhoto asTimelinePhoto() => ConfirmedPhoto(
    id: id,
    date: takenAt,
    location: location,
    source: ConfirmedPhotoSource.timeline,
  );
}

DateTime _day(DateTime date) => DateTime.utc(date.year, date.month, date.day);

class TripDetector {
  const TripDetector();

  static const homeRadiusKm = 50.0;
  static const stopRadiusKm = 30.0;
  static const maxGapDays = 4;

  List<Trip> detect(Iterable<PhotoMetadata> photos) {
    final unique = <String, PhotoMetadata>{
      for (final photo in photos)
        if (isPlausibleTripPoint(photo.location)) photo.id: photo,
    };
    final sorted = unique.values.toList()
      ..sort((a, b) => a.takenAt.compareTo(b.takenAt));
    if (sorted.isEmpty) return [];

    final home = _inferHome(sorted);
    final trips = <Trip>[];
    final current = <PhotoMetadata>[];

    void finishTrip() {
      if (current.isEmpty) return;
      final trip = _buildTrip(current, home);
      if (trip != null) trips.add(trip);
      current.clear();
    }

    for (final photo in sorted) {
      if (home != null && home.distanceTo(photo.location) <= homeRadiusKm) {
        finishTrip();
        continue;
      }
      if (current.isNotEmpty) {
        final gap = _day(
          photo.takenAt,
        ).difference(_day(current.last.takenAt)).inDays;
        if (gap > maxGapDays) finishTrip();
      }
      current.add(photo);
    }
    finishTrip();
    return trips;
  }

  GeoPoint? _inferHome(List<PhotoMetadata> photos) {
    final clusters = <_LocationCluster>[];
    for (final photo in photos) {
      _LocationCluster? nearby;
      for (final cluster in clusters) {
        if (cluster.point.distanceTo(photo.location) <= homeRadiusKm) {
          nearby = cluster;
          break;
        }
      }
      if (nearby == null) {
        nearby = _LocationCluster(photo.location);
        clusters.add(nearby);
      }
      nearby.days.add(_day(photo.takenAt));
    }

    // A repeatedly photographed region over several weeks is a stronger
    // indication of home than many photographs taken during one holiday.
    final candidates = clusters.where((cluster) {
      final days = cluster.days.toList()..sort();
      if (days.length < 3 || days.last.difference(days.first).inDays < 30) {
        return false;
      }
      var separatedPeriods = 1;
      for (var index = 1; index < days.length; index++) {
        if (days[index].difference(days[index - 1]).inDays > maxGapDays) {
          separatedPeriods++;
        }
      }
      return separatedPeriods >= 3 || days.length >= 7;
    }).toList()..sort((a, b) => b.days.length.compareTo(a.days.length));

    if (candidates.isEmpty) return null;
    if (candidates.length > 1 &&
        candidates.first.days.length == candidates[1].days.length) {
      return null;
    }
    return candidates.first.point;
  }

  Trip? _buildTrip(List<PhotoMetadata> photos, GeoPoint? home) {
    final filtered = filterPlausiblePhotos(
      photos,
      locationOf: (photo) => photo.location,
      timeOf: (photo) => photo.takenAt,
      reference: home,
    );
    if (filtered.isEmpty) return null;
    final rawStops = <GeoPoint>[];
    for (final photo in filtered) {
      if (rawStops.isEmpty ||
          rawStops.last.distanceTo(photo.location) > stopRadiusKm) {
        rawStops.add(photo.location);
      }
    }
    final stops = cleanTripStops(rawStops, reference: home).stops;
    if (stops.isEmpty) return null;

    return Trip(
      id: 'gallery-${filtered.first.id}',
      destination: stops.first.label,
      startDate: filtered.first.takenAt,
      endDate: filtered.last.takenAt,
      source: TripSource.gallery,
      originPoint: home,
      stops: stops,
      photoIds: photos
          .where((photo) => !photo.fromTimeline)
          .map((photo) => photo.id)
          .toList(),
      confirmedPhotos: photos
          .where((photo) => photo.fromTimeline)
          .map((photo) => photo.asTimelinePhoto())
          .toList(),
    );
  }
}

class _LocationCluster {
  _LocationCluster(this.point);

  final GeoPoint point;
  final Set<DateTime> days = {};
}
