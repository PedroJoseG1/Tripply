import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:photo_manager/photo_manager.dart';

import 'album_trip_detector.dart';
import 'detection_settings.dart';
import 'original_photo_metadata.dart';
import 'photo_metadata.dart';
import 'photo_source_classifier.dart';
import 'place_resolver.dart';
import 'trip.dart';
import 'trip_detection_engine.dart';
import 'whatsapp_correlation.dart';
import '../timeline/timeline_history.dart';
import '../timeline/local_place_resolver.dart';
import '../l10n/tripply_strings.dart';

enum GalleryAccess { denied, limited, full }

/// Older trips and photos added by hand can lack saved GPS metadata. Read
/// only the selected assets, without requesting additional permissions.
Future<List<PhotoPosition>> recoverPhotoPositions(Iterable<String> ids) async {
  final reader = OriginalPhotoMetadataReader();
  final pending = ids.toList();
  final positions = <PhotoPosition>[];
  for (var offset = 0; offset < pending.length; offset += 8) {
    final batch = pending.skip(offset).take(8);
    final results = await Future.wait(
      batch.map((id) async {
        try {
          final asset = await AssetEntity.fromId(id);
          if (asset == null) return null;
          final title = asset.title ?? await asset.titleAsync;
          if (classifyPhotoSource(
                title: title,
                relativePath: asset.relativePath,
              ) !=
              PhotoSourceKind.camera) {
            return null;
          }
          final metadata = await reader.read(asset);
          final location = metadata.location;
          if (location == null || !location.isValid) return null;
          return PhotoPosition(
            id: id,
            date: metadata.capturedAt ?? asset.createDateTime,
            location: location,
          );
        } catch (_) {
          // The user may have deleted the photo or revoked access to it.
          return null;
        }
      }),
    );
    positions.addAll(results.whereType<PhotoPosition>());
  }
  return positions;
}

class GalleryScanCancelled implements Exception {
  const GalleryScanCancelled();
}

class GalleryProgress {
  const GalleryProgress(this.message, this.value);

  final String message;
  final double value;
}

class GalleryScan {
  const GalleryScan({
    required this.access,
    this.totalPhotos = 0,
    this.geotaggedPhotos = 0,
    this.trips = const [],
    this.whatsappPhotos = const [],
    this.geotaggedRecords = const [],
    this.oldestPhotoDate,
    this.hasMediaLocationAccess,
    this.timelineMatches = const [],
    this.homePoint,
    this.homeLabel,
    this.homeInferred = false,
    this.ignoredPhotoCount = 0,
  });

  final GalleryAccess access;
  final int totalPhotos;
  final int geotaggedPhotos;
  final List<Trip> trips;
  final List<WhatsAppPhoto> whatsappPhotos;
  final List<PhotoMetadata> geotaggedRecords;
  final DateTime? oldestPhotoDate;
  final bool? hasMediaLocationAccess;
  final List<PhotoMetadata> timelineMatches;
  final GeoPoint? homePoint;
  final String? homeLabel;
  final bool homeInferred;
  final int ignoredPhotoCount;
}

class GalleryService {
  GalleryService({DetectionSettingsStore? settingsStore})
    : _settingsStore = settingsStore ?? DetectionSettingsStore();

  static const _permission = PermissionRequestOption(
    androidPermission: AndroidPermission(
      type: RequestType.image,
      mediaLocation: false,
    ),
  );

  final DetectionSettingsStore _settingsStore;
  DetectionSettings? _settingsOverride;
  bool _cancelRequested = false;

  void configureDetection(DetectionSettings settings) {
    _settingsOverride = settings;
  }

  void cancelScan() {
    _cancelRequested = true;
  }

  Future<GalleryScan> scan({
    required ValueChanged<GalleryProgress> onProgress,
    TimelineHistory? timeline,
  }) async {
    _cancelRequested = false;
    final settings = _settingsOverride ?? await _settingsStore.load();
    void checkCancelled() {
      if (_cancelRequested) throw const GalleryScanCancelled();
    }

    await PhotoManager.requestPermissionExtend(requestOption: _permission);
    checkCancelled();
    final permission = await PhotoManager.getPermissionState(
      requestOption: _permission,
    );
    if (!permission.hasAccess) {
      return const GalleryScan(access: GalleryAccess.denied);
    }

    final metadataReader = OriginalPhotoMetadataReader();
    onProgress(
      GalleryProgress(tr('Comprobando permiso de ubicación de las fotos.'), 0),
    );
    final hasMediaLocationAccess = await metadataReader.requestLocationAccess();
    checkCancelled();
    if (hasMediaLocationAccess == null &&
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android) {
      await PhotoManager.requestPermissionExtend(
        requestOption: const PermissionRequestOption(
          androidPermission: AndroidPermission(
            type: RequestType.image,
            mediaLocation: true,
          ),
        ),
      );
    }

    const pageSize = 100;
    final count = await PhotoManager.getAssetCount(type: RequestType.image);
    onProgress(
      GalleryProgress(
        tr('Analizando fotos: 0 de {0}', [count]),
        count == 0 ? .8 : 0,
      ),
    );
    final records = <PhotoMetadata>[];
    final whatsappPhotos = <WhatsAppPhoto>[];
    final seen = <String>{};
    DateTime? oldestPhotoDate;
    for (var start = 0; start < count; start += pageSize) {
      checkCancelled();
      final end = (start + pageSize).clamp(0, count);
      final assets = await PhotoManager.getAssetListRange(
        start: start,
        end: end,
        type: RequestType.image,
      );
      for (final asset in assets) {
        if (asset.createDateSecond == null || asset.createDateSecond == 0) {
          continue;
        }
        final date = asset.createDateTime;
        if (!date.isAfter(DateTime.now()) &&
            (oldestPhotoDate == null || date.isBefore(oldestPhotoDate))) {
          oldestPhotoDate = date;
        }
      }
      // Read small batches of metadata without loading image bytes.
      for (var offset = 0; offset < assets.length; offset += 8) {
        checkCancelled();
        final batch = assets
            .skip(offset)
            .take(8)
            .where((asset) => seen.add(asset.id));
        final metadata = await Future.wait(
          batch.map(
            (asset) => _metadata(
              asset,
              metadataReader,
              hasMediaLocationAccess != false,
              timeline,
            ),
          ),
        );
        records.addAll(metadata.whereType<PhotoMetadata>());
        whatsappPhotos.addAll(metadata.whereType<WhatsAppPhoto>());
        onProgress(
          GalleryProgress(
            tr('Analizando fotos: {0} de {1}', [seen.length, count]),
            .8 * (seen.length / count).clamp(0.0, 1.0),
          ),
        );
      }
    }

    for (final record in records) {
      if (oldestPhotoDate == null || record.takenAt.isBefore(oldestPhotoDate)) {
        oldestPhotoDate = record.takenAt;
      }
    }

    checkCancelled();
    onProgress(GalleryProgress(tr('Revisando álbumes de la galería.'), .8));
    final albums = await _readAlbums(seen, onProgress);
    checkCancelled();
    onProgress(GalleryProgress(tr('Filtrando y agrupando viajes.'), .9));
    final detection = await compute(
      detectTripsInBackground,
      TripDetectionInput(
        photos: records,
        settings: settings,
        timelineRecords: timeline?.records ?? const [],
      ),
    );
    checkCancelled();
    onProgress(GalleryProgress(tr('Identificando viajes.'), .94));
    final albumTrips = detectAlbumTrips(
      detection.trips,
      albums,
      records,
    ).where((trip) => !settings.isRejected(trip)).toList();

    final trips = <Trip>[];
    final names = <String, String>{};
    final resolver = PlaceResolver();
    LocalPlaceResolver? localPlaces;
    if (albumTrips.any(
      (trip) => trip.timelinePhotoCount > 0 || trip.isTimelineDerived,
    )) {
      try {
        localPlaces = await LocalPlaceResolver.load();
      } catch (_) {
        /* Coordinates remain available. */
      }
    }
    onProgress(
      GalleryProgress(
        tr('Resolviendo destinos: 0 de {0}', [albumTrips.length]),
        .95,
      ),
    );
    for (final trip in albumTrips) {
      checkCancelled();
      if (trip.stops.isEmpty) {
        trips.add(trip);
      } else {
        final point = trip.stops.first;
        final key =
            '${trip.timelinePhotoCount > 0 || trip.isTimelineDerived}:${point.label}';
        final name =
            names[key] ??
            (trip.timelinePhotoCount > 0 || trip.isTimelineDerived
                ? localPlaces?.nameFor(point) ?? point.label
                : await resolver.nameFor(point));
        names[key] = name;
        trips.add(trip.withDestination(name));
      }
      onProgress(
        GalleryProgress(
          tr('Resolviendo destinos: {0} de {1}', [
            trips.length,
            albumTrips.length,
          ]),
          .95 + .04 * trips.length / albumTrips.length,
        ),
      );
    }
    String? homeLabel = settings.hasManualHome ? settings.homeLabel : null;
    if (detection.homePoint != null &&
        (homeLabel == null || homeLabel.isEmpty)) {
      homeLabel =
          localPlaces?.nameFor(detection.homePoint!) ??
          await resolver.nameFor(detection.homePoint!);
    }
    checkCancelled();
    onProgress(GalleryProgress(tr('Análisis completado'), 1));

    return GalleryScan(
      access: permission.isLimited ? GalleryAccess.limited : GalleryAccess.full,
      totalPhotos: seen.length,
      geotaggedPhotos: records.where((record) => !record.fromTimeline).length,
      trips: trips,
      whatsappPhotos: whatsappPhotos,
      geotaggedRecords: records,
      oldestPhotoDate: oldestPhotoDate,
      hasMediaLocationAccess: hasMediaLocationAccess,
      timelineMatches: records.where((record) => record.fromTimeline).toList(),
      homePoint: detection.homePoint,
      homeLabel: homeLabel,
      homeInferred: detection.homeInferred,
      ignoredPhotoCount: detection.ignoredPhotos.length,
    );
  }

  Future<void> openSettings() => PhotoManager.openSetting();

  Future<List<AlbumPhotos>> _readAlbums(
    Set<String> seen,
    ValueChanged<GalleryProgress> onProgress,
  ) async {
    final result = <AlbumPhotos>[];
    final resolver = PlaceResolver();
    final verified = <String, String?>{};
    try {
      final paths = await PhotoManager.getAssetPathList(
        type: RequestType.image,
        hasAll: false,
        pathFilterOption: const PMPathFilter(
          darwin: PMDarwinPathFilter(type: [PMDarwinAssetCollectionType.album]),
        ),
      );
      final candidates = paths
          .where((path) => !path.isAll && albumPlaceQuery(path.name) != null)
          .toList();
      for (var index = 0; index < candidates.length; index++) {
        if (_cancelRequested) throw const GalleryScanCancelled();
        final path = candidates[index];
        try {
          final query = albumPlaceQuery(path.name)!;
          if (!verified.containsKey(query)) {
            verified[query] = await resolver.verifyAlbumPlace(path.name);
          }
          final place = verified[query];
          if (place == null) continue;
          final count = await path.assetCountAsync;
          final dates = <String, DateTime>{};
          for (var start = 0; start < count; start += 100) {
            if (_cancelRequested) throw const GalleryScanCancelled();
            final assets = await path.getAssetListPaged(
              page: start ~/ 100,
              size: 100,
            );
            for (final asset in assets) {
              if (!seen.contains(asset.id) ||
                  asset.createDateSecond == null ||
                  asset.createDateSecond == 0) {
                continue;
              }
              final date = asset.createDateTime;
              if (!date.isAfter(DateTime.now())) dates[asset.id] = date;
            }
          }
          result.add(
            AlbumPhotos(
              id: path.id,
              name: path.name,
              dates: dates,
              verifiedPlace: place,
            ),
          );
        } on PlatformException {
          // An album may disappear or become inaccessible while reading it.
        } finally {
          onProgress(
            GalleryProgress(
              tr('Revisando álbumes: {0} de {1}', [
                index + 1,
                candidates.length,
              ]),
              .8 + .12 * (index + 1) / candidates.length,
            ),
          );
        }
      }
    } on PlatformException {
      // The GPS scan is still usable if the album listing is unavailable.
    }
    return result;
  }

  Future<Object?> _metadata(
    AssetEntity asset,
    OriginalPhotoMetadataReader reader,
    bool allowLocation,
    TimelineHistory? timeline,
  ) async {
    final galleryDate =
        asset.createDateSecond == null || asset.createDateSecond == 0
        ? null
        : asset.createDateTime;
    String? title;
    try {
      title = asset.title ?? await asset.titleAsync;
    } on PlatformException {
      title = asset.title;
    }
    final relativePath = asset.relativePath;
    final sourceKind = classifyPhotoSource(
      title: title,
      relativePath: relativePath,
    );
    var takenAt = galleryDate;
    DateTime? originalDate;
    GeoPoint? point;
    if (sourceKind == PhotoSourceKind.camera && allowLocation) {
      final metadata = await reader.read(asset);
      originalDate = metadata.capturedAt;
      takenAt = originalDate != null && !originalDate.isAfter(DateTime.now())
          ? originalDate
          : galleryDate;
      point = metadata.location;
    }
    if (sourceKind == PhotoSourceKind.camera &&
        point != null &&
        point.isValid &&
        takenAt != null &&
        !takenAt.isAfter(DateTime.now())) {
      return PhotoMetadata(
        id: asset.id,
        takenAt: takenAt,
        location: point,
        sourceKind: PhotoSourceKind.camera,
      );
    }

    // Screenshots, downloads and received images never provide trusted GPS.
    WhatsAppPhoto? whatsapp;
    try {
      whatsapp = WhatsAppPhoto.fromAsset(
        id: asset.id,
        name: title ?? await asset.titleAsync,
        path: relativePath,
        galleryDate: takenAt,
      );
    } on PlatformException {
      // The timeline can still be matched using the available capture date.
    }
    if (whatsapp != null) return whatsapp;

    // A camera photo without GPS can be proposed using Timeline dates/places,
    // but detection ignores fromTimeline photos as stop creators.
    if (sourceKind == PhotoSourceKind.camera && timeline != null) {
      final date = takenAt;
      if (date != null && !date.isAfter(DateTime.now())) {
        final location = timeline.locationAt(date);
        if (location != null) {
          return PhotoMetadata(
            id: asset.id,
            takenAt: date,
            location: location,
            fromTimeline: true,
            sourceKind: PhotoSourceKind.camera,
          );
        }
      }
    }
    return null;
  }
}
