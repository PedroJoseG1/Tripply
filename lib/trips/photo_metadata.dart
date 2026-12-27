import 'photo_source_classifier.dart';
import 'trip.dart';

class PhotoMetadata {
  const PhotoMetadata({
    required this.id,
    required this.takenAt,
    required this.location,
    this.fromTimeline = false,
    this.sourceKind = PhotoSourceKind.camera,
    this.albumNames = const [],
  });

  final String id;
  final DateTime takenAt;
  final GeoPoint location;
  final bool fromTimeline;
  final PhotoSourceKind sourceKind;
  final List<String> albumNames;

  /// Only direct camera photos are trusted for stops and automatic trips.
  bool get isTrustedCamera =>
      sourceKind == PhotoSourceKind.camera && !fromTimeline;

  PhotoPosition get position =>
      PhotoPosition(id: id, date: takenAt, location: location);

  ConfirmedPhoto asTimelinePhoto() => ConfirmedPhoto(
    id: id,
    date: takenAt,
    location: location,
    source: ConfirmedPhotoSource.timeline,
  );
}
