import 'trip.dart';
import 'trip_detector.dart';
import 'trip_route_cleaner.dart';

class AlbumPhotos {
  const AlbumPhotos({
    required this.id,
    required this.name,
    required this.dates,
    this.verifiedPlace,
  });

  final String id;
  final String name;
  final Map<String, DateTime> dates;
  final String? verifiedPlace;
}

bool isTravelAlbumCandidate(String name) {
  final normalized = name.trim().toLowerCase();
  const generic = {
    'camera',
    'cámara',
    'camara',
    'dcim',
    'pictures',
    'images',
    'photos',
    'fotos',
    'recents',
    'recientes',
    'all photos',
    'todas las fotos',
    'downloads',
    'download',
    'descargas',
    'screenshots',
    'capturas de pantalla',
    'favorites',
    'favoritos',
    'whatsapp images',
    'whatsapp',
    'instagram',
    'twitter',
    'x',
    'camscanner',
    'cam scanner',
    'snapchat',
    'tiktok',
    'reddit',
    'pinterest',
    'documents',
    'documentos',
    'scans',
    'telegram',
    'facebook',
    'messenger',
    'bluetooth',
    'videos',
    'videos de whatsapp',
    'whatsapp video',
    'edited',
    'editadas',
    'selfies',
    'portraits',
    'panoramas',
    'live photos',
    'bursts',
    'ráfagas',
    'hidden',
    'ocultas',
    'recently deleted',
    'eliminados recientemente',
  };
  return normalized.isNotEmpty && !generic.contains(normalized);
}

/// Extracts a location label from a named album, leaving decorations such as
/// "Viaje a" or a four-digit year out of the geocoding request.
String? albumPlaceQuery(String name) {
  if (!isTravelAlbumCandidate(name)) return null;
  var query = name.trim().replaceAll(RegExp(r'\b(?:19|20)\d{2}\b'), ' ');
  query = query.replaceAll(
    RegExp(
      r'^(?:viaje|vacaciones|escapada|trip|holidays?|vacation)\b\s*(?:(?:a|al|en|to|in)\b\s*)?',
      caseSensitive: false,
    ),
    '',
  );
  query = query.replaceAll(
    RegExp(
      r'\b(?:viaje|vacaciones|escapada|trip|holidays?|vacation)\s*$',
      caseSensitive: false,
    ),
    '',
  );
  query = query
      .replaceAll(RegExp(r'^[\s_\-–—,]+|[\s_\-–—,]+$'), '')
      .replaceAll(RegExp(r'\s+'), ' ');
  final words = _fold(query).split(' ');
  const appNames = {
    'twitter',
    'camscanner',
    'instagram',
    'whatsapp',
    'telegram',
    'facebook',
    'snapchat',
    'tiktok',
    'reddit',
    'pinterest',
    'scanner',
  };
  if (query.isEmpty ||
      !isTravelAlbumCandidate(query) ||
      words.any(appNames.contains)) {
    return null;
  }
  return query;
}

String _fold(String value) {
  var normalized = value.toLowerCase();
  const accents = {
    'a': 'áàäâãåā',
    'e': 'éèëêē',
    'i': 'íìïîī',
    'o': 'óòöôõøō',
    'u': 'úùüûū',
    'n': 'ñń',
    'c': 'çćč',
    's': 'śš',
    'z': 'źżž',
    'l': 'ł',
  };
  for (final entry in accents.entries) {
    normalized = normalized.replaceAll(RegExp('[${entry.value}]'), entry.key);
  }
  return normalized
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
      .trim();
}

bool matchesCityOrCountry(String query, {String? city, String? country}) {
  final name = _fold(query);
  final locality = _fold(city ?? '');
  final nation = _fold(country ?? '');
  if (name.isEmpty) return false;
  return name == locality ||
      name == nation ||
      (locality.isNotEmpty && nation.isNotEmpty && name == '$locality $nation');
}

List<Trip> detectAlbumTrips(
  List<Trip> detected,
  List<AlbumPhotos> albums,
  List<PhotoMetadata> records,
) {
  final results = [...detected];
  final gps = {for (final record in records) record.id: record};
  for (final album in albums) {
    if (album.verifiedPlace == null ||
        !isTravelAlbumCandidate(album.name) ||
        album.dates.isEmpty) {
      continue;
    }
    final dates = album.dates.values.toList()..sort();
    if (dates.last.difference(dates.first).inDays > 45) continue;
    final ids = album.dates.keys.toSet();
    final matches = results
        .where((trip) => trip.allPhotoIds.any(ids.contains))
        .toList();
    if (matches.length == 1) {
      final trip = matches.single;
      results[results.indexOf(trip)] = trip.withAlbum(album.name, ids);
      continue;
    }
    if (matches.isNotEmpty) continue;
    final located = ids.map((id) => gps[id]).whereType<PhotoMetadata>().toList()
      ..sort((a, b) => a.takenAt.compareTo(b.takenAt));
    final filtered = filterPlausiblePhotos(
      located,
      locationOf: (record) => record.location,
      timeOf: (record) => record.takenAt,
    );
    final rawStops = <GeoPoint>[];
    for (final record in filtered) {
      if (rawStops.isEmpty ||
          rawStops.last.distanceTo(record.location) >
              TripDetector.stopRadiusKm) {
        rawStops.add(record.location);
      }
    }
    final cleaned = cleanTripStops(rawStops);
    final stops = cleaned.stops;
    results.add(
      Trip(
        id: 'album-${album.id}',
        destination: album.verifiedPlace!,
        startDate: dates.first,
        endDate: dates.last,
        source: TripSource.gallery,
        stops: stops,
        itinerary: rawStops
            .where((point) => !cleaned.discarded.contains(point))
            .toList(),
        photoIds: located
            .where((record) => !record.fromTimeline)
            .map((record) => record.id)
            .toList(),
        photoPositions: [
          for (final record in filtered)
            if (record.isTrustedCamera) record.position,
        ],
        confirmedPhotos: located
            .where((record) => record.fromTimeline)
            .map((record) => record.asTimelinePhoto())
            .toList(),
        albumName: album.name,
        albumPhotoIds: ids.toList(),
        confidence: TripConfidence.medium,
      ),
    );
  }
  return results;
}
