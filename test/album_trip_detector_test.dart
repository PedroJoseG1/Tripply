import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/trips/album_trip_detector.dart';
import 'package:tripply/trips/trip.dart';

void main() {
  final date = DateTime(2025, 6, 8);

  test('A custom travel album can suggest a trip without GPS', () {
    final suggestions = detectAlbumTrips([], [
      AlbumPhotos(
        id: 'paris',
        name: 'París 2025',
        verifiedPlace: 'París',
        dates: {'1': date, '2': date.add(const Duration(days: 3))},
      ),
    ], []);
    final trip = suggestions.single;
    expect(trip.destination, 'París');
    expect(trip.albumPhotoIds, ['1', '2']);
    expect(trip.stops, isEmpty);
    expect(Trip.fromJson(trip.toJson()).albumName, 'París 2025');
  });

  test('An album sharing GPS photos enriches the existing trip', () {
    final trip = Trip(
      id: 'gps',
      destination: 'París',
      startDate: date,
      endDate: date,
      source: TripSource.gallery,
      photoIds: const ['1'],
      stops: const [GeoPoint(48.85, 2.35)],
    );
    final suggestions = detectAlbumTrips(
      [trip],
      [
        AlbumPhotos(
          id: 'paris',
          name: 'París',
          verifiedPlace: 'París',
          dates: {'1': date, '2': date},
        ),
        AlbumPhotos(id: 'camera', name: 'Camera', dates: {'3': date}),
      ],
      [],
    );
    expect(suggestions, hasLength(1));
    expect(suggestions.single.allPhotoIds, ['1', '2']);
    expect(suggestions.single.photoIds, ['1']);
  });

  test('Only confirmed geographical names can generate album suggestions', () {
    final suggestions = detectAlbumTrips([], [
      AlbumPhotos(id: 'tw', name: 'Twitter', dates: {'1': date}),
      AlbumPhotos(id: 'cs', name: 'CamScanner', dates: {'2': date}),
      AlbumPhotos(id: 'family', name: 'Familia 2025', dates: {'3': date}),
      AlbumPhotos(
        id: 'italy',
        name: 'Viaje a Italia 2025',
        verifiedPlace: 'Italia',
        dates: {'4': date},
      ),
    ], []);
    expect(suggestions.single.destination, 'Italia');
    expect(albumPlaceQuery('Twitter'), isNull);
    expect(albumPlaceQuery('CamScanner 2025'), isNull);
    expect(albumPlaceQuery('Viaje a París 2025'), 'París');
    expect(
      matchesCityOrCountry('Paris', city: 'París', country: 'Francia'),
      isTrue,
    );
    expect(matchesCityOrCountry('Italia', country: 'Italia'), isTrue);
    expect(
      matchesCityOrCountry('Madrid, España', city: 'Madrid', country: 'España'),
      isTrue,
    );
    expect(
      matchesCityOrCountry('CamScanner', city: 'Madrid', country: 'España'),
      isFalse,
    );
  });
}
