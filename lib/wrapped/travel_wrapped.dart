import '../trips/trip.dart';
import '../trips/trip_path.dart';
import '../l10n/tripply_strings.dart';

class TravelWrapped {
  TravelWrapped({
    required this.id,
    required this.year,
    required this.createdAt,
    required Iterable<Trip> trips,
    Map<String, TripPath> recordedPaths = const {},
    Map<String, List<TripPath>> routedLegs = const {},
    this.hasNetworkRoutes = false,
    Map<String, List<TripTransport>> legTransports = const {},
  }) : trips = List.unmodifiable(trips),
       recordedPaths = Map.unmodifiable(recordedPaths),
       routedLegs = Map.unmodifiable({
         for (final entry in routedLegs.entries)
           entry.key: List<TripPath>.unmodifiable(entry.value),
       }),
       legTransports = Map.unmodifiable({
         for (final entry in legTransports.entries)
           entry.key: List<TripTransport>.unmodifiable(entry.value),
       });

  final String id;
  final int year;
  final DateTime createdAt;
  final List<Trip> trips;
  final Map<String, TripPath> recordedPaths;

  /// Vehicle geometry is separate from the original stops used to match photos.
  final Map<String, List<TripPath>> routedLegs;
  final bool hasNetworkRoutes;

  /// Ordered choices for multi-leg trips, scoped to this Wrapped.
  final Map<String, List<TripTransport>> legTransports;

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
      throw ArgumentError(
        tr('El Wrapped necesita al menos un viaje confirmado.'),
      );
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
    if (routedLegs.isNotEmpty)
      'routedLegs': {
        for (final entry in routedLegs.entries)
          entry.key: [for (final leg in entry.value) leg.toJson()],
      },
    if (hasNetworkRoutes) 'hasNetworkRoutes': true,
    if (legTransports.isNotEmpty)
      'legTransports': {
        for (final entry in legTransports.entries)
          entry.key: [for (final mode in entry.value) mode.name],
      },
  };

  factory TravelWrapped.fromJson(Map<String, dynamic> json) => TravelWrapped(
    id: json['id'] as String,
    year: json['year'] as int,
    createdAt: DateTime.parse(json['createdAt'] as String),
    hasNetworkRoutes: json['hasNetworkRoutes'] == true,
    routedLegs: {
      for (final entry
          in (json['routedLegs'] as Map<String, dynamic>? ?? {}).entries)
        if (entry.value is List)
          entry.key: [
            for (final leg in entry.value as List)
              TripPath.fromJson(leg as Map<String, dynamic>),
          ],
    },
    legTransports: {
      for (final entry
          in (json['legTransports'] as Map<String, dynamic>? ?? {}).entries)
        if (entry.value is List)
          entry.key: [
            for (final name in entry.value as List)
              for (final mode in TripTransport.values)
                if (mode.name == name) mode,
          ],
    },
    recordedPaths: (json['recordedPaths'] as Map<String, dynamic>? ?? {}).map(
      (id, value) =>
          MapEntry(id, TripPath.fromJson(value as Map<String, dynamic>)),
    ),
    trips: (json['trips'] as List<dynamic>).map(
      (trip) => Trip.fromJson(trip as Map<String, dynamic>),
    ),
  );
}
