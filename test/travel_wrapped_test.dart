import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/trips/trip.dart';
import 'package:tripply/wrapped/travel_wrapped.dart';

Trip trip(
  String id,
  DateTime start,
  DateTime end, {
  List<String> photos = const [],
}) => Trip(
  id: id,
  destination: id,
  startDate: start,
  endDate: end,
  source: TripSource.gallery,
  photoIds: photos,
);

void main() {
  test(
    'A Wrapped contains confirmed trips in chronological order for its year',
    () {
      final past = trip('past', DateTime(2024), DateTime(2024, 2));
      final first = trip(
        'first',
        DateTime(2024, 12, 31),
        DateTime(2025, 1, 2),
        photos: ['a'],
      );
      final last = trip(
        'last',
        DateTime(2025, 10),
        DateTime(2025, 10, 4),
        photos: ['a', 'b'],
      );
      final wrapped = TravelWrapped.create(
        year: 2025,
        confirmedTrips: [last, past, first],
      );
      expect(wrapped.trips.map((trip) => trip.id), ['first', 'last']);
      expect(wrapped.photoCount, 2);
    },
  );

  test('A saved Wrapped retains its trips independently of later edits', () {
    final photos = ['a'];
    final source = trip(
      'original',
      DateTime(2025, 2),
      DateTime(2025, 2, 2),
      photos: photos,
    );
    final wrapped = TravelWrapped.create(year: 2025, confirmedTrips: [source]);
    photos.add('b');
    final restored = TravelWrapped.fromJson(wrapped.toJson());
    expect(restored.id, wrapped.id);
    expect(restored.year, 2025);
    expect(restored.trips.single.destination, 'original');
    expect(restored.trips.single.photoIds, ['a']);
    expect(restored.createdAt, wrapped.createdAt);
  });

  test(
    'A Wrapped requires at least one confirmed trip in the selected year',
    () {
      expect(
        () => TravelWrapped.create(
          year: 2025,
          confirmedTrips: [trip('past', DateTime(2024), DateTime(2024, 2))],
        ),
        throwsArgumentError,
      );
    },
  );
}
