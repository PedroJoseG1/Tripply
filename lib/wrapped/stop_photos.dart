import '../trips/trip.dart';
import '../trips/trip_path.dart';
import '../trips/trip_route_cleaner.dart';

/// Keys are stop ordinals, not indices into the GPS samples. Unlocated photos
/// from a multi-stop trip have their own unlabeled group.
Map<int?, List<String>> photosByStop(Trip trip, TripPath path) {
  final ids = trip.allPhotoIds.toList();
  final stops = [for (final i in path.stopIndices) path.points[i]];
  final firstIsVisit =
      stops.isNotEmpty &&
      trip.stops.any((point) => point.distanceTo(stops.first) < .05);
  if (stops.length <= 1 || (stops.length == 2 && !firstIsVisit)) {
    return {stops.length - 1: ids};
  }

  final positions = <String, PhotoPosition>{
    for (final photo in trip.photoPositions) photo.id: photo,
    for (final photo in trip.confirmedPhotos) photo.id: photo,
  };
  final dated = [
    for (final id in ids)
      if (positions[id] != null) positions[id]!,
  ]..sort((a, b) => a.date.compareTo(b.date));
  final assigned = <String, int>{};
  final first = firstIsVisit ? 0 : 1;
  var lastStop = first;
  for (final photo in dated) {
    if (!isPlausibleTripPoint(photo.location)) continue;
    var closest = routeClusterRadiusKm;
    int? match;
    for (var i = first; i < stops.length; i++) {
      final distance = photo.location.distanceTo(stops[i]);
      if (distance > routeClusterRadiusKm) continue;
      // When the same place is visited twice, use capture order to decide
      // which visit the photo belongs to.
      if (match == null ||
          distance < closest ||
          (distance == closest && match < lastStop && i >= lastStop)) {
        closest = distance;
        match = i;
      }
    }
    if (match != null) {
      assigned[photo.id] = match;
      lastStop = match;
    }
  }
  final groups = <int?, List<String>>{};
  for (final id in ids) {
    groups.putIfAbsent(assigned[id], () => []).add(id);
  }
  return groups;
}

const maxPhotosPerStop = 6;
const photoDuration = Duration(milliseconds: 1500);
const minimumPhotoDuration = Duration(milliseconds: 750);
const maxWrappedDuration = Duration(seconds: 60);

int photoLimitFor(int tripCount) => tripCount <= 2
    ? maxPhotosPerStop
    : tripCount <= 3
    ? 5
    : tripCount <= 6
    ? 4
    : 3;
