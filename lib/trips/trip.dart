import 'dart:math' as math;
import '../l10n/tripply_strings.dart';

enum TripSource { manual, gallery }

enum TripTransport { car, bus, train, plane, boat }

enum TripConfidence { high, medium, low }

extension TripConfidenceLabel on TripConfidence {
  String get label => switch (this) {
    TripConfidence.high => tr('Alta'),
    TripConfidence.medium => tr('Media'),
    TripConfidence.low => tr('Baja'),
  };
}

extension TripTransportLabel on TripTransport {
  String get label => switch (this) {
    TripTransport.car => tr('Coche'),
    TripTransport.bus => tr('Bus'),
    TripTransport.train => tr('Tren'),
    TripTransport.plane => tr('Avión'),
    TripTransport.boat => tr('Barco'),
  };
}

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
    this.itinerary = const [],
    this.photoIds = const [],
    this.photoPositions = const [],
    this.confirmedPhotos = const [],
    this.albumName,
    this.albumPhotoIds = const [],
    this.excludedPhotoIds = const [],
    this.coverPhotoId,
    this.transportOverride,
    this.isDayTrip = false,
    this.confidence,
    this.isTimelineDerived = false,
  });

  final String id;
  final String destination;
  final String origin;
  final DateTime startDate;
  final DateTime endDate;
  final TripSource source;
  final GeoPoint? originPoint;
  final List<GeoPoint> stops;

  /// Chronological visits when the main destination is ranked first in stops.
  final List<GeoPoint> itinerary;
  final List<String> photoIds;

  /// Capture metadata of included camera and album photos, independent of
  /// inferred locations that require the user's confirmation.
  final List<PhotoPosition> photoPositions;
  final List<ConfirmedPhoto> confirmedPhotos;
  final String? albumName;
  final List<String> albumPhotoIds;

  /// Photos from the trip sources that the user chose to hide.
  final List<String> excludedPhotoIds;

  /// User-selected trip cover (must be included in [allPhotoIds] to apply).
  final String? coverPhotoId;

  /// Manual transport choice; null lets the app classify automatically.
  final TripTransport? transportOverride;

  /// True for a same-day outing outside the home radius.
  final bool isDayTrip;

  /// Detection confidence. null for manually created trips.
  final TripConfidence? confidence;

  /// True when dates/stops were derived from imported Google Timeline.
  final bool isTimelineDerived;

  int get timelinePhotoCount => confirmedPhotos
      .where((photo) => photo.source == ConfirmedPhotoSource.timeline)
      .length;
  int get whatsappPhotoCount => confirmedPhotos
      .where((photo) => photo.source == ConfirmedPhotoSource.whatsapp)
      .length;

  bool occursInYear(int year) => startDate.year <= year && endDate.year >= year;

  /// All known photo ids from the trip sources, including excluded ones.
  List<String> get sourcePhotoIds {
    final seen = <String>{};
    final ids = <String>[];
    void add(String id) {
      if (seen.add(id)) ids.add(id);
    }

    for (final id in photoIds) {
      add(id);
    }
    for (final photo in confirmedPhotos) {
      add(photo.id);
    }
    for (final id in albumPhotoIds) {
      add(id);
    }
    return ids;
  }

  bool isPhotoIncluded(String id) => !excludedPhotoIds.contains(id);

  /// Included photo ids in source order (cover not reordered).
  List<String> get includedPhotoIds => [
    for (final id in sourcePhotoIds)
      if (isPhotoIncluded(id)) id,
  ];

  /// Cover chosen by the user or the first included photo as fallback.
  String? get effectiveCoverPhotoId {
    final included = includedPhotoIds;
    if (included.isEmpty) return null;
    final cover = coverPhotoId;
    if (cover != null && included.contains(cover)) return cover;
    return included.first;
  }

  /// Included photo ids with the effective cover first.
  Iterable<String> get allPhotoIds {
    final included = includedPhotoIds;
    if (included.isEmpty) return const [];
    final cover = effectiveCoverPhotoId;
    if (cover == null) return included;
    return [cover, ...included.where((id) => id != cover)];
  }

  Trip withDetails({
    String? destination,
    DateTime? startDate,
    DateTime? endDate,
    bool? isDayTrip,
    TripTransport? transportOverride,
    List<PhotoPosition>? photoPositions,
  }) => Trip(
    id: id,
    destination: destination ?? this.destination,
    origin: origin,
    startDate: startDate ?? this.startDate,
    endDate: endDate ?? this.endDate,
    source: source,
    originPoint: originPoint,
    stops: stops,
    itinerary: itinerary,
    photoIds: photoIds,
    photoPositions: photoPositions ?? this.photoPositions,
    confirmedPhotos: confirmedPhotos,
    albumName: albumName,
    albumPhotoIds: albumPhotoIds,
    excludedPhotoIds: excludedPhotoIds,
    coverPhotoId: coverPhotoId,
    transportOverride: transportOverride ?? this.transportOverride,
    isDayTrip: isDayTrip ?? this.isDayTrip,
    confidence: confidence,
    isTimelineDerived: isTimelineDerived,
  );
  Trip withDestination(String name) => Trip(
    id: id,
    destination: name,
    origin: origin,
    startDate: startDate,
    endDate: endDate,
    source: source,
    originPoint: originPoint,
    stops: stops,
    itinerary: itinerary,
    photoIds: photoIds,
    photoPositions: photoPositions,
    confirmedPhotos: confirmedPhotos,
    albumName: albumName,
    albumPhotoIds: albumPhotoIds,
    excludedPhotoIds: excludedPhotoIds,
    coverPhotoId: coverPhotoId,
    transportOverride: transportOverride,
    isDayTrip: isDayTrip,
    confidence: confidence,
    isTimelineDerived: isTimelineDerived,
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
    itinerary: updatedStops == null || identical(updatedStops, stops)
        ? itinerary
        : const [],
    photoIds: photoIds,
    photoPositions: photoPositions,
    confirmedPhotos: photos,
    albumName: albumName,
    albumPhotoIds: albumPhotoIds,
    excludedPhotoIds: excludedPhotoIds,
    coverPhotoId: coverPhotoId,
    transportOverride: transportOverride,
    isDayTrip: isDayTrip,
    confidence: confidence,
    isTimelineDerived: isTimelineDerived,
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
    itinerary: itinerary,
    photoIds: photoIds,
    photoPositions: photoPositions,
    confirmedPhotos: confirmedPhotos,
    albumName: name,
    albumPhotoIds: {...albumPhotoIds, ...ids}.toList(),
    excludedPhotoIds: excludedPhotoIds,
    coverPhotoId: coverPhotoId,
    transportOverride: transportOverride,
    isDayTrip: isDayTrip,
    confidence: confidence,
    isTimelineDerived: isTimelineDerived,
  );

  /// Returns a copy with the user-selected photos, excluded photos and cover.
  Trip withPhotoSelection({
    required List<String> photoIds,
    required List<String> excludedPhotoIds,
    String? coverPhotoId,
  }) {
    final sources = <String>{
      ...photoIds,
      ...confirmedPhotos.map((photo) => photo.id),
      ...albumPhotoIds,
    };
    final excluded = excludedPhotoIds
        .where(sources.contains)
        .toSet()
        .toList(growable: false);
    final cover =
        coverPhotoId != null &&
            sources.contains(coverPhotoId) &&
            !excluded.contains(coverPhotoId)
        ? coverPhotoId
        : null;
    return Trip(
      id: id,
      destination: destination,
      origin: origin,
      startDate: startDate,
      endDate: endDate,
      source: source,
      originPoint: originPoint,
      stops: stops,
      itinerary: itinerary,
      photoIds: List.unmodifiable(photoIds),
      photoPositions: photoPositions
          .where((photo) => sources.contains(photo.id))
          .toList(),
      confirmedPhotos: confirmedPhotos,
      albumName: albumName,
      albumPhotoIds: albumPhotoIds,
      excludedPhotoIds: List.unmodifiable(excluded),
      coverPhotoId: cover,
      transportOverride: transportOverride,
      isDayTrip: isDayTrip,
      confidence: confidence,
      isTimelineDerived: isTimelineDerived,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'destination': destination,
    'origin': origin,
    'startDate': startDate.toIso8601String(),
    'endDate': endDate.toIso8601String(),
    'source': source.name,
    'originPoint': originPoint?.toJson(),
    'stops': stops.map((point) => point.toJson()).toList(),
    if (itinerary.isNotEmpty)
      'itinerary': itinerary.map((point) => point.toJson()).toList(),
    'photoIds': photoIds,
    if (photoPositions.isNotEmpty)
      'photoPositions': photoPositions.map((photo) => photo.toJson()).toList(),
    'confirmedPhotos': confirmedPhotos.map((photo) => photo.toJson()).toList(),
    'albumName': albumName,
    'albumPhotoIds': albumPhotoIds,
    'excludedPhotoIds': excludedPhotoIds,
    'coverPhotoId': coverPhotoId,
    'transportOverride': transportOverride?.name,
    'isDayTrip': isDayTrip,
    'confidence': confidence?.name,
    'isTimelineDerived': isTimelineDerived,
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
    itinerary: (json['itinerary'] as List<dynamic>? ?? [])
        .map((point) => GeoPoint.fromJson(point as Map<String, dynamic>))
        .toList(),
    photoIds: List<String>.from(json['photoIds'] as List? ?? []),
    photoPositions: (json['photoPositions'] as List? ?? [])
        .map((photo) => PhotoPosition.fromJson(photo as Map<String, dynamic>))
        .toList(),
    confirmedPhotos: (json['confirmedPhotos'] as List? ?? [])
        .map((photo) => ConfirmedPhoto.fromJson(photo as Map<String, dynamic>))
        .toList(),
    albumName: json['albumName'] as String?,
    albumPhotoIds: List<String>.from(json['albumPhotoIds'] as List? ?? []),
    excludedPhotoIds: List<String>.from(
      json['excludedPhotoIds'] as List? ?? [],
    ),
    coverPhotoId: json['coverPhotoId'] as String?,
    transportOverride: _tripTransportFromName(
      json['transportOverride'] as String?,
    ),
    isDayTrip: json['isDayTrip'] == true,
    confidence: _tripConfidenceFromName(json['confidence'] as String?),
    isTimelineDerived: json['isTimelineDerived'] == true,
  );
}

class PhotoPosition {
  const PhotoPosition({
    required this.id,
    required this.date,
    required this.location,
  });

  final String id;
  final DateTime date;
  final GeoPoint location;

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date.toIso8601String(),
    'location': location.toJson(),
  };

  factory PhotoPosition.fromJson(Map<String, dynamic> json) => PhotoPosition(
    id: json['id'] as String,
    date: DateTime.parse(json['date'] as String),
    location: GeoPoint.fromJson(json['location'] as Map<String, dynamic>),
  );
}

class ConfirmedPhoto extends PhotoPosition {
  const ConfirmedPhoto({
    required super.id,
    required super.date,
    required super.location,
    this.source = ConfirmedPhotoSource.whatsapp,
  });

  final ConfirmedPhotoSource source;

  @override
  Map<String, dynamic> toJson() => {...super.toJson(), 'source': source.name};

  factory ConfirmedPhoto.fromJson(Map<String, dynamic> json) => ConfirmedPhoto(
    id: json['id'] as String,
    date: DateTime.parse(json['date'] as String),
    location: GeoPoint.fromJson(json['location'] as Map<String, dynamic>),
    source: json['source'] == null
        ? ConfirmedPhotoSource.whatsapp
        : ConfirmedPhotoSource.values.byName(json['source'] as String),
  );
}

TripTransport? _tripTransportFromName(String? value) {
  for (final transport in TripTransport.values) {
    if (transport.name == value) return transport;
  }
  return null;
}

TripConfidence? _tripConfidenceFromName(String? value) {
  for (final confidence in TripConfidence.values) {
    if (confidence.name == value) return confidence;
  }
  return null;
}
