import '../trips/trip.dart';
import '../trips/trip_path.dart';

class TravelWrapped {
  TravelWrapped({
    required this.id,
    required this.year,
    required this.createdAt,
    required Iterable<Trip> trips,
    Map<String, TripPath> recordedPaths = const {},
  }) : trips = List.unmodifiable(trips),
       recordedPaths = Map.unmodifiable(recordedPaths);

  final String id;
  final int year;
  final DateTime createdAt;
  final List<Trip> trips;
  final Map<String, TripPath> recordedPaths;

  int get photoCount => trips.expand((trip) => trip.allPhotoIds).toSet().length;

  factory TravelWrapped.create({
    required int year,
    required Iterable<Trip> confirmedTrips,
    DateTime? createdAt,
  }) {
    final date = createdAt ?? DateTime.now();
    final trips =
        confirmedTrips
            .where((trip) => trip.occursInYear(year))
            .map((trip) => Trip.fromJson(trip.toJson()))
            .toList()
          ..sort((first, second) {
            final byStart = first.startDate.compareTo(second.startDate);
            return byStart != 0 ? byStart : first.id.compareTo(second.id);
          });
    if (trips.isEmpty) {
      throw ArgumentError('El Wrapped necesita al menos un viaje confirmado.');
    }
    return TravelWrapped(
      id: 'wrapped-${date.microsecondsSinceEpoch}',
      year: year,
      createdAt: date,
      trips: trips,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'year': year,
    'createdAt': createdAt.toIso8601String(),
    'trips': trips.map((trip) => trip.toJson()).toList(),
    if (recordedPaths.isNotEmpty)
      'recordedPaths': recordedPaths.map(
        (id, path) => MapEntry(id, path.toJson()),
      ),
  };

  factory TravelWrapped.fromJson(Map<String, dynamic> json) => TravelWrapped(
    id: json['id'] as String,
    year: json['year'] as int,
    createdAt: DateTime.parse(json['createdAt'] as String),
    recordedPaths: (json['recordedPaths'] as Map<String, dynamic>? ?? {}).map(
      (id, value) =>
          MapEntry(id, TripPath.fromJson(value as Map<String, dynamic>)),
    ),
    trips: (json['trips'] as List<dynamic>).map(
      (trip) => Trip.fromJson(trip as Map<String, dynamic>),
    ),
  );
}
