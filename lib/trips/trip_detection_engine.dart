import '../timeline/timeline_history.dart';
import 'detection_settings.dart';
import 'home_inference.dart';
import 'photo_metadata.dart';
import 'photo_source_classifier.dart';
import 'trip.dart';
import 'trip_route_cleaner.dart';
import 'trip_segmenter.dart';

const double _impossibleSpeedKmh = 1300;

class TripDetectionInput {
  const TripDetectionInput({
    required this.photos,
    this.settings = const DetectionSettings(),
    this.timelineRecords = const [],
  });

  final List<PhotoMetadata> photos;
  final DetectionSettings settings;
  final List<TimelineRecord> timelineRecords;
}

class TripDetectionOutput {
  const TripDetectionOutput({
    required this.trips,
    required this.homePoint,
    required this.homeInferred,
    required this.usablePhotos,
    required this.ignoredPhotos,
    required this.discardedDuplicatePhotos,
  });

  final List<Trip> trips;
  final GeoPoint? homePoint;
  final bool homeInferred;
  final List<PhotoMetadata> usablePhotos;
  final List<PhotoMetadata> ignoredPhotos;
  final int discardedDuplicatePhotos;
}

TripDetectionOutput detectTripsFromInput(TripDetectionInput input) {
  final settings = input.settings;
  final ignored = <PhotoMetadata>[];
  final seenIds = <String>{};
  var duplicates = 0;
  final trusted = <PhotoMetadata>[];
  for (final photo in input.photos) {
    if (!isPlausibleTripPoint(photo.location) ||
        photo.sourceKind != PhotoSourceKind.camera ||
        photo.fromTimeline) {
      ignored.add(photo);
      continue;
    }
    if (!seenIds.add(photo.id)) {
      duplicates++;
      continue;
    }
    trusted.add(photo);
  }

  // First pass without a reference removes invalid/isolated outliers safely.
  final basic = filterPlausiblePhotos(
    trusted,
    locationOf: (photo) => photo.location,
    timeOf: (photo) => photo.takenAt,
  );
  final basicSet = basic.toSet();
  for (final photo in trusted) {
    if (!basicSet.contains(photo)) ignored.add(photo);
  }

  HomeInferenceResult? inferred;
  if (settings.hasManualHome) {
    inferred = HomeInferenceResult(
      point: settings.homePoint!,
      nightCount: 0,
      periodCount: 0,
      spanDays: 0,
      fromNightClusters: false,
    );
  } else {
    inferred = inferHome(
      basic,
      radiusKm: settings.homeRadiusKm,
      timelineRecords: input.timelineRecords,
    );
  }
  final home = inferred?.point;
  final homeInferred = !settings.hasManualHome && home != null;

  final filteredWithHome = home == null
      ? basic
      : filterPlausiblePhotos(
          basic,
          locationOf: (photo) => photo.location,
          timeOf: (photo) => photo.takenAt,
          reference: home,
        );
  final filteredSet = filteredWithHome.toSet();
  for (final photo in basic) {
    if (!filteredSet.contains(photo)) ignored.add(photo);
  }
  final usable = _dropImpossibleSpeedJumps(filteredWithHome, ignored);

  final photoTrips = segmentPhotoTrips(
    usable,
    home: home,
    homeRadiusKm: settings.homeRadiusKm,
  );
  final timelineTrips = buildTimelineTrips(
    input.timelineRecords,
    home: home,
    homeRadiusKm: settings.homeRadiusKm,
  );
  var trips = mergePhotoAndTimelineTrips(photoTrips, timelineTrips);
  trips = trips.where((trip) => !settings.isRejected(trip)).toList();
  trips.sort((a, b) => a.startDate.compareTo(b.startDate));

  return TripDetectionOutput(
    trips: trips,
    homePoint: home,
    homeInferred: homeInferred,
    usablePhotos: usable,
    ignoredPhotos: ignored,
    discardedDuplicatePhotos: duplicates,
  );
}

List<PhotoMetadata> _dropImpossibleSpeedJumps(
  List<PhotoMetadata> photos,
  List<PhotoMetadata> ignored,
) {
  final sorted = [...photos]..sort((a, b) => a.takenAt.compareTo(b.takenAt));
  final kept = <PhotoMetadata>[];
  int support(PhotoMetadata anchor) => sorted
      .where((other) => other.location.distanceTo(anchor.location) <= 120)
      .length;
  for (final photo in sorted) {
    if (kept.isNotEmpty) {
      final previous = kept.last;
      final distance = previous.location.distanceTo(photo.location);
      final hours =
          photo.takenAt.difference(previous.takenAt).inSeconds.abs() / 3600.0;
      if (distance > 120 &&
          (hours == 0 || distance / hours > _impossibleSpeedKmh)) {
        final previousSupport = support(previous);
        final currentSupport = support(photo);
        if (currentSupport < previousSupport) {
          ignored.add(photo);
          continue;
        }
        if (previousSupport < currentSupport) {
          ignored.add(previous);
          kept.removeLast();
        } else {
          // Equal support: trust the earlier photo and drop the suspicious jump.
          ignored.add(photo);
          continue;
        }
      }
    }
    kept.add(photo);
  }
  return kept;
}

TripDetectionOutput detectTrips({
  required List<PhotoMetadata> photos,
  DetectionSettings settings = const DetectionSettings(),
  List<TimelineRecord> timelineRecords = const [],
}) => detectTripsFromInput(
  TripDetectionInput(
    photos: photos,
    settings: settings,
    timelineRecords: timelineRecords,
  ),
);

TripDetectionOutput detectTripsInBackground(TripDetectionInput input) =>
    detectTripsFromInput(input);
