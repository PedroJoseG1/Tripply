import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:photo_manager/photo_manager.dart';

import 'place_resolver.dart';
import 'trip.dart';
import 'trip_detector.dart';
import 'whatsapp_correlation.dart';
import 'album_trip_detector.dart';
import 'original_photo_metadata.dart';
import '../timeline/timeline_history.dart';
import '../timeline/local_place_resolver.dart';

enum GalleryAccess { denied, limited, full }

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
}

class GalleryService {
  static const _permission = PermissionRequestOption(
    androidPermission: AndroidPermission(
      type: RequestType.image,
      mediaLocation: false,
    ),
  );

  Future<GalleryScan> scan({
    required ValueChanged<GalleryProgress> onProgress,
    TimelineHistory? timeline,
  }) async {
    await PhotoManager.requestPermissionExtend(requestOption: _permission);
    final permission = await PhotoManager.getPermissionState(
      requestOption: _permission,
    );
    if (!permission.hasAccess) {
      return const GalleryScan(access: GalleryAccess.denied);
    }

    final metadataReader = OriginalPhotoMetadataReader();
    onProgress(
      const GalleryProgress(
        'Comprobando permiso de ubicación de las fotos…',
        0,
      ),
    );
    final hasMediaLocationAccess = await metadataReader.requestLocationAccess();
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
      GalleryProgress('Analizando fotos: 0 de $count', count == 0 ? .8 : 0),
    );
    final records = <PhotoMetadata>[];
    final whatsappPhotos = <WhatsAppPhoto>[];
    final seen = <String>{};
    DateTime? oldestPhotoDate;
    for (var start = 0; start < count; start += pageSize) {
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
      // Read small batches of EXIF locations without loading image bytes or
      // requesting thousands of native operations at once.
      for (var offset = 0; offset < assets.length; offset += 8) {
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
            'Analizando fotos: ${seen.length} de $count',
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

    onProgress(const GalleryProgress('Revisando álbumes de la galería…', .8));
    final albums = await _readAlbums(seen, onProgress);
    onProgress(const GalleryProgress('Identificando viajes…', .92));
    final detected = detectAlbumTrips(
      await compute(_detect, records),
      albums,
      records,
    );
    final trips = <Trip>[];
    final names = <String, String>{};
    final resolver = PlaceResolver();
    LocalPlaceResolver? localPlaces;
    if (detected.any((trip) => trip.timelinePhotoCount > 0)) {
      try {
        localPlaces = await LocalPlaceResolver.load();
      } catch (_) {
        /* Coordinates remain available. */
      }
    }
    onProgress(
      GalleryProgress('Resolviendo destinos: 0 de ${detected.length}', .94),
    );
    for (final trip in detected) {
      if (trip.stops.isEmpty) {
        trips.add(trip);
      } else {
        final point = trip.stops.first;
        final key = '${trip.timelinePhotoCount > 0}:${point.label}';
        final name =
            names[key] ??
            (trip.timelinePhotoCount > 0
                ? localPlaces?.nameFor(point) ?? point.label
                : await resolver.nameFor(point));
        names[key] = name;
        trips.add(trip.withDestination(name));
      }
      onProgress(
        GalleryProgress(
          'Resolviendo destinos: ${trips.length} de ${detected.length}',
          .94 + .06 * trips.length / detected.length,
        ),
      );
    }
    onProgress(const GalleryProgress('Análisis completado', 1));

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
              'Revisando álbumes: ${index + 1} de ${candidates.length}',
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
    var takenAt = galleryDate;
    DateTime? originalDate;
    if (allowLocation) {
      final metadata = await reader.read(asset);
      originalDate = metadata.capturedAt;
      takenAt = originalDate != null && !originalDate.isAfter(DateTime.now())
          ? originalDate
          : galleryDate;
      final point = metadata.location;
      if (point != null) {
        if (takenAt != null && !takenAt.isAfter(DateTime.now())) {
          return PhotoMetadata(id: asset.id, takenAt: takenAt, location: point);
        }
        return null;
      }
    }
    WhatsAppPhoto? whatsapp;
    try {
      whatsapp = WhatsAppPhoto.fromAsset(
        id: asset.id,
        name: asset.title ?? await asset.titleAsync,
        path: asset.relativePath,
        galleryDate: takenAt,
      );
    } on PlatformException {
      // The timeline can still be matched using the available capture date.
    }
    if (timeline != null) {
      final date = whatsapp != null && originalDate == null
          ? whatsapp.date
          : takenAt;
      if (date != null && !date.isAfter(DateTime.now())) {
        final location = whatsapp != null && originalDate == null
            ? timeline.locationOnDay(date)
            : timeline.locationAt(date);
        if (location != null) {
          return PhotoMetadata(
            id: asset.id,
            takenAt: date,
            location: location,
            fromTimeline: true,
          );
        }
      }
    }
    return whatsapp;
  }
}

List<Trip> _detect(List<PhotoMetadata> photos) =>
    const TripDetector().detect(photos);
