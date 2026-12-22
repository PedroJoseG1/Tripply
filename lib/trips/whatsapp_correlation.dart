import 'trip.dart';
import 'trip_detector.dart';

class WhatsAppPhoto {
  const WhatsAppPhoto({
    required this.id,
    required this.name,
    required this.date,
  });

  final String id;
  final String name;
  final DateTime date;

  static WhatsAppPhoto? fromAsset({
    required String id,
    required String name,
    required String? path,
    required DateTime? galleryDate,
  }) {
    final androidName = RegExp(
      r'^IMG-(\d{4})(\d{2})(\d{2})-WA\d+',
      caseSensitive: false,
    ).firstMatch(name);
    final iosName = RegExp(
      r'^WhatsApp Image (\d{4})-(\d{2})-(\d{2})',
      caseSensitive: false,
    ).firstMatch(name);
    final match = androidName ?? iosName;
    if (match == null && !(path ?? '').toLowerCase().contains('whatsapp')) {
      return null;
    }
    DateTime? date;
    if (match != null) {
      final year = int.parse(match[1]!);
      final month = int.parse(match[2]!);
      final day = int.parse(match[3]!);
      final parsed = DateTime(year, month, day);
      if (parsed.year == year && parsed.month == month && parsed.day == day) {
        date = parsed;
      }
    }
    date ??= galleryDate;
    if (date == null || date.isAfter(DateTime.now())) return null;
    return WhatsAppPhoto(id: id, name: name, date: date);
  }
}

DateTime _day(DateTime date) => DateTime(date.year, date.month, date.day);

List<WhatsAppPhoto> photosForTrip(
  Trip trip,
  List<Trip> trips,
  List<WhatsAppPhoto> photos,
) {
  if (trip.source != TripSource.gallery || trip.stops.isEmpty) return [];
  final used = trips
      .expand(
        (item) => [
          ...item.photoIds,
          ...item.confirmedPhotos.map((photo) => photo.id),
        ],
      )
      .toSet();
  bool matches(Trip item, DateTime date) =>
      item.source == TripSource.gallery &&
      item.stops.isNotEmpty &&
      !date.isBefore(_day(item.startDate)) &&
      !date.isAfter(_day(item.endDate));
  return photos.where((photo) {
    if (used.contains(photo.id)) return false;
    final albumMatches = trips
        .where(
          (item) =>
              item.albumPhotoIds.contains(photo.id) && item.stops.isNotEmpty,
        )
        .toList();
    if (albumMatches.isNotEmpty) {
      return albumMatches.length == 1 && albumMatches.single.id == trip.id;
    }
    final date = _day(photo.date);
    return matches(trip, date) &&
        trips.where((item) => matches(item, date)).length == 1;
  }).toList()..sort((a, b) => a.date.compareTo(b.date));
}

List<GeoPoint> suggestedLocations(
  Trip trip,
  WhatsAppPhoto photo,
  List<PhotoMetadata> records,
) {
  final ids = trip.photoIds.toSet();
  final sameDay = records.where(
    (item) => ids.contains(item.id) && _day(item.takenAt) == _day(photo.date),
  );
  final locations = <GeoPoint>[];
  for (final record in sameDay) {
    if (!locations.any(
      (point) => point.distanceTo(record.location) <= TripDetector.stopRadiusKm,
    )) {
      locations.add(record.location);
    }
  }
  return locations.isEmpty ? trip.stops : locations;
}
