import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/trips/trip.dart';
import 'package:tripply/trips/trip_detector.dart';
import 'package:tripply/trips/whatsapp_correlation.dart';

void main() {
  const paris = GeoPoint(48.85, 2.35);
  const london = GeoPoint(51.5, -0.12);
  final trip = Trip(
    id: 'a',
    destination: 'París',
    startDate: DateTime(2025, 5, 1, 15),
    endDate: DateTime(2025, 5, 3, 10),
    source: TripSource.gallery,
    stops: const [paris, london],
    photoIds: const ['gps'],
  );
  final photo = WhatsAppPhoto.fromAsset(
    id: 'wa',
    name: 'IMG-20250503-WA0001.jpg',
    path: null,
    galleryDate: DateTime(2025, 6, 1),
  )!;

  test(
    'WhatsApp filename date is preferred and matches the whole calendar day',
    () {
      expect(photo.date, DateTime(2025, 5, 3));
      expect(photosForTrip(trip, [trip], [photo]), [photo]);
      expect(
        WhatsAppPhoto.fromAsset(
          id: 'normal',
          name: 'IMG_20250503.jpg',
          path: null,
          galleryDate: photo.date,
        ),
        isNull,
      );
    },
  );

  test('Ambiguous dates and previously confirmed photos are not suggested', () {
    final other = Trip(
      id: 'b',
      destination: 'Londres',
      startDate: trip.startDate,
      endDate: trip.endDate,
      source: TripSource.gallery,
      stops: const [london],
    );
    expect(photosForTrip(trip, [trip, other], [photo]), isEmpty);
    final confirmed = trip.withConfirmedPhotos([
      ConfirmedPhoto(id: photo.id, date: photo.date, location: paris),
    ]);
    expect(photosForTrip(confirmed, [confirmed], [photo]), isEmpty);
    final restored = Trip.fromJson(confirmed.toJson());
    expect(restored.confirmedPhotos.single.location.label, paris.label);
    expect(restored.allPhotoIds, ['gps', 'wa']);
  });

  test('Same-day GPS photos narrow the location choices', () {
    expect(
      suggestedLocations(trip, photo, [
        PhotoMetadata(
          id: 'gps',
          takenAt: DateTime(2025, 5, 3, 9),
          location: london,
        ),
      ]),
      [london],
    );
    expect(suggestedLocations(trip, photo, []), [paris, london]);
  });
}
