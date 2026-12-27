import '../trips/trip.dart';
import '../trips/trip_detector.dart';

DateTime _day(DateTime date) => DateTime(date.year, date.month, date.day);

List<ConfirmedPhoto> timelinePhotosForTrip(
  Trip trip,
  List<Trip> trips,
  List<PhotoMetadata> matches,
) {
  final used = trips
      .expand(
        (item) => [
          ...item.photoIds,
          ...item.confirmedPhotos.map((photo) => photo.id),
          if (item.id != trip.id) ...item.albumPhotoIds,
        ],
      )
      .toSet();
  bool fits(Trip item, PhotoMetadata photo) {
    final date = _day(photo.takenAt);
    return !date.isBefore(_day(item.startDate)) &&
        !date.isAfter(_day(item.endDate)) &&
        (item.stops.isEmpty ||
            item.stops.any(
              (point) =>
                  point.distanceTo(photo.location) <= TripDetector.homeRadiusKm,
            ));
  }

  return matches
      .where(
        (photo) =>
            photo.fromTimeline &&
            !used.contains(photo.id) &&
            fits(trip, photo) &&
            trips.where((item) => fits(item, photo)).length == 1,
      )
      .map((photo) => photo.asTimelinePhoto())
      .toList()
    ..sort((a, b) => a.date.compareTo(b.date));
}

/// A rejected estimate must not influence the route or dates of a new trip.
Trip? reviseTimelineSuggestion(
  Trip trip,
  List<ConfirmedPhoto> selected,
  List<PhotoMetadata> records,
) {
  final selectedIds = selected.map((photo) => photo.id).toSet();
  final rejectedIds = trip.confirmedPhotos
      .where(
        (photo) =>
            photo.source == ConfirmedPhotoSource.timeline &&
            !selectedIds.contains(photo.id),
      )
      .map((photo) => photo.id)
      .toSet();
  if (rejectedIds.isEmpty) return trip;
  final kept = [
    ...trip.confirmedPhotos.where(
      (photo) => photo.source != ConfirmedPhotoSource.timeline,
    ),
    ...selected,
  ];
  final directIds = trip.photoIds.toSet();
  final located = [
    ...records.where(
      (photo) => directIds.contains(photo.id) && !photo.fromTimeline,
    ),
    ...selected.map(
      (photo) => PhotoMetadata(
        id: photo.id,
        takenAt: photo.date,
        location: photo.location,
        fromTimeline: true,
      ),
    ),
  ]..sort((a, b) => a.takenAt.compareTo(b.takenAt));
  final albumIds = trip.albumPhotoIds
      .where((id) => !rejectedIds.contains(id))
      .toList();
  if (located.isEmpty && albumIds.isEmpty) return null;
  final stops = <GeoPoint>[];
  for (final photo in located) {
    if (stops.isEmpty ||
        stops.last.distanceTo(photo.location) > TripDetector.stopRadiusKm) {
      stops.add(photo.location);
    }
  }
  final destination = stops.isEmpty && trip.albumName != null
      ? trip.albumName!
      : stops.isNotEmpty &&
            trip.stops.isNotEmpty &&
            stops.first.distanceTo(trip.stops.first) > TripDetector.stopRadiusKm
      ? stops.first.label
      : trip.destination;
  return Trip(
    id: trip.id,
    destination: destination,
    origin: trip.origin,
    startDate: located.isEmpty ? trip.startDate : located.first.takenAt,
    endDate: located.isEmpty ? trip.endDate : located.last.takenAt,
    source: trip.source,
    originPoint: trip.originPoint,
    stops: stops,
    photoIds: trip.photoIds,
    photoPositions: [
      for (final photo in located)
        if (photo.isTrustedCamera) photo.position,
    ],
    confirmedPhotos: kept,
    albumName: trip.albumName,
    albumPhotoIds: albumIds,
  );
}
