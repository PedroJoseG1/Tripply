import '../trips/trip.dart';

class TravelWrapped {
  TravelWrapped({
    required this.id,
    required this.year,
    required this.createdAt,
    required Iterable<Trip> trips,
  }) : trips = List.unmodifiable(trips);

  final String id;
  final int year;
  final DateTime createdAt;
  final List<Trip> trips;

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
  };

  factory TravelWrapped.fromJson(Map<String, dynamic> json) => TravelWrapped(
    id: json['id'] as String,
    year: json['year'] as int,
    createdAt: DateTime.parse(json['createdAt'] as String),
    trips: (json['trips'] as List<dynamic>).map(
      (trip) => Trip.fromJson(trip as Map<String, dynamic>),
    ),
  );
}
