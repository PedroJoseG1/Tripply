import '../trips/trip.dart';
import '../l10n/tripply_strings.dart';
import '../wrapped/travel_wrapped.dart';

Trip exampleFlight(int year) => Trip(
  id: 'example-roma',
  destination: tr('Roma'),
  origin: 'Barcelona',
  startDate: DateTime(year, 6, 5),
  endDate: DateTime(year, 6, 10),
  source: TripSource.manual,
  originPoint: const GeoPoint(41.3874, 2.1686),
  stops: const [GeoPoint(41.9028, 12.4964)],
  transportOverride: TripTransport.plane,
);

/// A small offline sample Wrapped used in onboarding before any permission is
/// granted. It is never saved to the user's stores.
TravelWrapped buildExampleWrapped({int? year}) {
  final sampleYear = year ?? DateTime.now().year;
  final trips = [
    Trip(
      id: 'example-lisboa',
      destination: tr('Lisboa'),
      origin: 'Madrid',
      startDate: DateTime(sampleYear, 3, 14),
      endDate: DateTime(sampleYear, 3, 17),
      source: TripSource.manual,
      originPoint: const GeoPoint(40.4168, -3.7038),
      stops: const [GeoPoint(38.7223, -9.1393)],
    ),
    exampleFlight(sampleYear),
    Trip(
      id: 'example-paris',
      destination: tr('París'),
      origin: 'Madrid',
      startDate: DateTime(sampleYear, 9, 19),
      endDate: DateTime(sampleYear, 9, 23),
      source: TripSource.manual,
      originPoint: const GeoPoint(40.4168, -3.7038),
      stops: const [GeoPoint(48.8566, 2.3522)],
    ),
  ];
  return TravelWrapped.create(
    year: sampleYear,
    confirmedTrips: trips,
    createdAt: DateTime(sampleYear, 12, 1),
  );
}
