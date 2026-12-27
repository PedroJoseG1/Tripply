import '../../trips/trip_route_cleaner.dart';
import '../travel_wrapped.dart';
import '../../l10n/tripply_strings.dart';

/// Final summary numbers shown at the end of the Wrapped video.
class WrappedStats {
  const WrappedStats({
    required this.kilometers,
    required this.trips,
    required this.destinations,
    required this.days,
  });

  final int kilometers;
  final int trips;
  final int destinations;
  final int days;

  /// Statistics built from the same cleaned routes used by the video.
  factory WrappedStats.fromWrapped(TravelWrapped wrapped) {
    final routes = buildTripRoutes(wrapped);
    var kilometers = 0.0;
    for (final route in routes) {
      kilometers += route.distanceKm;
    }
    final uniqueDestinations = <String>{};
    var days = 0;
    for (final trip in wrapped.trips) {
      final destination = trip.destination.trim().toLowerCase();
      if (destination.isNotEmpty) uniqueDestinations.add(destination);
      final start = DateTime.utc(
        trip.startDate.year,
        trip.startDate.month,
        trip.startDate.day,
      );
      final end = DateTime.utc(
        trip.endDate.year,
        trip.endDate.month,
        trip.endDate.day,
      );
      final tripDays = end.difference(start).inDays + 1;
      days += tripDays < 1 ? 1 : tripDays;
    }
    return WrappedStats(
      kilometers: kilometers.round(),
      trips: wrapped.trips.length,
      destinations: uniqueDestinations.length,
      days: days,
    );
  }

  /// Formats an integer for the selected language.
  static String formatNumber(int value) {
    final separator = switch (TripplyLanguages.current.languageCode) {
      'en' => ',',
      'fr' || 'pt' => '\u202f',
      _ => '.',
    };
    final digits = value.abs().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(separator);
      buffer.write(digits[i]);
    }
    return value < 0 ? '-$buffer' : buffer.toString();
  }
}

/// Extra shareable facts derived from the same cleaned routes as the video.
class WrappedFunFacts {
  const WrappedFunFacts({
    required this.longestTripLabel,
    required this.longestTripKm,
    required this.topMonth,
    required this.spainLaps,
    required this.totalPhotos,
    required this.photosByDestination,
  });

  static const spainPerimeterKm = 4000.0;
  static const monthNames = [
    'Enero',
    'Febrero',
    'Marzo',
    'Abril',
    'Mayo',
    'Junio',
    'Julio',
    'Agosto',
    'Septiembre',
    'Octubre',
    'Noviembre',
    'Diciembre',
  ];

  final String longestTripLabel;
  final int longestTripKm;

  /// 1-based month with the most trips. `null` only for an empty wrap.
  final int? topMonth;
  final double spainLaps;
  final int totalPhotos;
  final Map<String, int> photosByDestination;

  String get topMonthName =>
      topMonth == null ? tr('Sin viajes') : tr(monthNames[topMonth! - 1]);

  String get spainLapsLabel {
    final rounded = spainLaps >= 10
        ? spainLaps.toStringAsFixed(0)
        : spainLaps.toStringAsFixed(1);
    final value = TripplyLanguages.current.languageCode == 'en'
        ? rounded
        : rounded.replaceAll('.', ',');
    return tr('{0} vueltas a España', [value]);
  }

  String get photosLabel {
    final total = '$totalPhotos ${totalPhotos == 1 ? tr('foto') : tr('fotos')}';
    if (photosByDestination.isEmpty) return total;
    final parts = photosByDestination.entries
        .map((entry) => '${entry.key} ${entry.value}')
        .join(' · ');
    return '$total · $parts';
  }

  factory WrappedFunFacts.fromWrapped(TravelWrapped wrapped) {
    final routes = buildTripRoutes(wrapped);
    var longestLabel = tr('Sin viajes');
    var longestKm = 0.0;
    for (final route in routes) {
      if (route.distanceKm >= longestKm) {
        longestKm = route.distanceKm;
        longestLabel = route.destinationLabel;
      }
    }
    final monthCounts = <int, int>{};
    final monthDays = <int, int>{};
    final photosByDestination = <String, int>{};
    for (final trip in wrapped.trips) {
      final month = trip.startDate.month;
      monthCounts[month] = (monthCounts[month] ?? 0) + 1;
      final start = DateTime.utc(
        trip.startDate.year,
        trip.startDate.month,
        trip.startDate.day,
      );
      final end = DateTime.utc(
        trip.endDate.year,
        trip.endDate.month,
        trip.endDate.day,
      );
      final days = end.difference(start).inDays + 1;
      monthDays[month] = (monthDays[month] ?? 0) + (days < 1 ? 1 : days);
      final destination = trip.destination.trim().isEmpty
          ? tr('Destino')
          : trip.destination.trim();
      final photos = trip.includedPhotoIds.length;
      if (photos > 0) {
        photosByDestination[destination] =
            (photosByDestination[destination] ?? 0) + photos;
      }
    }
    int? topMonth;
    if (monthCounts.isNotEmpty) {
      final months = monthCounts.keys.toList()
        ..sort((a, b) {
          final byDays = (monthDays[b] ?? 0).compareTo(monthDays[a] ?? 0);
          return byDays != 0 ? byDays : a.compareTo(b);
        });
      topMonth = months.first;
    }
    var kilometers = 0.0;
    for (final route in routes) {
      kilometers += route.distanceKm;
    }
    final totalPhotos = wrapped.photoCount;
    return WrappedFunFacts(
      longestTripLabel: longestLabel,
      longestTripKm: longestKm.round(),
      topMonth: topMonth,
      spainLaps: kilometers / spainPerimeterKm,
      totalPhotos: totalPhotos,
      photosByDestination: Map.unmodifiable(photosByDestination),
    );
  }
}
