import 'dart:math' as math;

enum TripSource { manual, gallery }

enum ConfirmedPhotoSource { whatsapp, timeline }

class GeoPoint {
  const GeoPoint(this.latitude, this.longitude);

  final double latitude;
  final double longitude;

  bool get isValid =>
      latitude.isFinite &&
      longitude.isFinite &&
      latitude.abs() <= 90 &&
      longitude.abs() <= 180;

  double distanceTo(GeoPoint other) {
    const radians = math.pi / 180;
    final latitudeDelta = (other.latitude - latitude) * radians;
    final longitudeDelta = (other.longitude - longitude) * radians;
    final a =
        math.pow(math.sin(latitudeDelta / 2), 2) +
        math.cos(latitude * radians) *
            math.cos(other.latitude * radians) *
            math.pow(math.sin(longitudeDelta / 2), 2);
    return 6371 * 2 * math.asin(math.sqrt(a.clamp(0, 1)));
  }

  String get label =>
      '${latitude.toStringAsFixed(3)}, ${longitude.toStringAsFixed(3)}';

  Map<String, double> toJson() => {
    'latitude': latitude,
    'longitude': longitude,
  };

  factory GeoPoint.fromJson(Map<String, dynamic> json) => GeoPoint(
    (json['latitude'] as num).toDouble(),
    (json['longitude'] as num).toDouble(),
  );
}

class Trip {
  const Trip({
    required this.id,
    required this.destination,
    required this.startDate,
    required this.endDate,
    required this.source,
    this.origin = '',
    this.originPoint,
    this.stops = const [],
    this.photoIds = const [],
    this.confirmedPhotos = const [],
    this.albumName,
    this.albumPhotoIds = const [],
  });

  final String id;
  final String destination;
  final String origin;
  final DateTime startDate;
  final DateTime endDate;
  final TripSource source;
  final GeoPoint? originPoint;
  final List<GeoPoint> stops;
  final List<String> photoIds;
  final List<ConfirmedPhoto> confirmedPhotos;
  final String? albumName;
  final List<String> albumPhotoIds;

  int get timelinePhotoCount => confirmedPhotos
      .where((photo) => photo.source == ConfirmedPhotoSource.timeline)
      .length;
  int get whatsappPhotoCount => confirmedPhotos
      .where((photo) => photo.source == ConfirmedPhotoSource.whatsapp)
      .length;

  bool occursInYear(int year) => startDate.year <= year && endDate.year >= year;

  Iterable<String> get allPhotoIds => {
    ...photoIds,
    ...confirmedPhotos.map((photo) => photo.id),
    ...albumPhotoIds,
  }.toList();

  Trip withDestination(String name) => Trip(
    id: id,
    destination: name,
    origin: origin,
    startDate: startDate,
    endDate: endDate,
    source: source,
    originPoint: originPoint,
    stops: stops,
    photoIds: photoIds,
    confirmedPhotos: confirmedPhotos,
    albumName: albumName,
    albumPhotoIds: albumPhotoIds,
  );

  Trip withConfirmedPhotos(
    List<ConfirmedPhoto> photos, {
    List<GeoPoint>? updatedStops,
  }) => Trip(
    id: id,
    destination: destination,
    origin: origin,
    startDate: startDate,
    endDate: endDate,
    source: source,
    originPoint: originPoint,
    stops: updatedStops ?? stops,
    photoIds: photoIds,
    confirmedPhotos: photos,
    albumName: albumName,
    albumPhotoIds: albumPhotoIds,
  );

  Trip withAlbum(String name, Iterable<String> ids) => Trip(
    id: id,
    destination: destination,
    origin: origin,
    startDate: startDate,
    endDate: endDate,
    source: source,
    originPoint: originPoint,
    stops: stops,
    photoIds: photoIds,
    confirmedPhotos: confirmedPhotos,
    albumName: name,
    albumPhotoIds: {...albumPhotoIds, ...ids}.toList(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'destination': destination,
    'origin': origin,
    'startDate': startDate.toIso8601String(),
    'endDate': endDate.toIso8601String(),
    'source': source.name,
    'originPoint': originPoint?.toJson(),
    'stops': stops.map((point) => point.toJson()).toList(),
    'photoIds': photoIds,
    'confirmedPhotos': confirmedPhotos.map((photo) => photo.toJson()).toList(),
    'albumName': albumName,
    'albumPhotoIds': albumPhotoIds,
  };

  factory Trip.fromJson(Map<String, dynamic> json) => Trip(
    id: json['id'] as String,
    destination: json['destination'] as String,
    origin: json['origin'] as String? ?? '',
    startDate: DateTime.parse(json['startDate'] as String),
    endDate: DateTime.parse(json['endDate'] as String),
    source: TripSource.values.byName(json['source'] as String),
    originPoint: json['originPoint'] == null
        ? null
        : GeoPoint.fromJson(json['originPoint'] as Map<String, dynamic>),
    stops: (json['stops'] as List<dynamic>? ?? [])
        .map((point) => GeoPoint.fromJson(point as Map<String, dynamic>))
        .toList(),
    photoIds: List<String>.from(json['photoIds'] as List? ?? []),
    confirmedPhotos: (json['confirmedPhotos'] as List? ?? [])
        .map((photo) => ConfirmedPhoto.fromJson(photo as Map<String, dynamic>))
        .toList(),
    albumName: json['albumName'] as String?,
    albumPhotoIds: List<String>.from(json['albumPhotoIds'] as List? ?? []),
  );
}

class ConfirmedPhoto {
  const ConfirmedPhoto({
    required this.id,
    required this.date,
    required this.location,
    this.source = ConfirmedPhotoSource.whatsapp,
  });

  final String id;
  final DateTime date;
  final GeoPoint location;
  final ConfirmedPhotoSource source;

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date.toIso8601String(),
    'location': location.toJson(),
    'source': source.name,
  };

  factory ConfirmedPhoto.fromJson(Map<String, dynamic> json) => ConfirmedPhoto(
    id: json['id'] as String,
    date: DateTime.parse(json['date'] as String),
    location: GeoPoint.fromJson(json['location'] as Map<String, dynamic>),
    source: json['source'] == null
        ? ConfirmedPhotoSource.whatsapp
        : ConfirmedPhotoSource.values.byName(json['source'] as String),
  );
}
