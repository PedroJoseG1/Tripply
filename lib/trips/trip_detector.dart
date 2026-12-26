import 'detection_settings.dart';
import 'photo_metadata.dart';
import 'trip.dart';
import 'trip_detection_engine.dart';

export 'photo_metadata.dart';

class TripDetector {
  const TripDetector();

  static const homeRadiusKm = 50.0;
  static const stopRadiusKm = 30.0;
  static const maxGapDays = 4;

  List<Trip> detect(Iterable<PhotoMetadata> photos) => detectTrips(
    photos: photos.toList(growable: false),
    settings: const DetectionSettings(homeRadiusKm: homeRadiusKm),
  ).trips;
}
