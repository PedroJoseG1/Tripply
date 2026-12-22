import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:photo_manager/photo_manager.dart';

import 'place_resolver.dart';
import 'trip.dart';
import 'trip_detector.dart';
import 'whatsapp_correlation.dart';
import 'album_trip_detector.dart';

enum GalleryAccess { denied, limited, full }

class GalleryScan {
  const GalleryScan({
    required this.access,
    this.totalPhotos = 0,
    this.geotaggedPhotos = 0,
    this.trips = const [],
    this.whatsappPhotos = const [],
    this.geotaggedRecords = const [],
    this.oldestPhotoDate,
  });

  final GalleryAccess access;
  final int totalPhotos;
  final int geotaggedPhotos;
  final List<Trip> trips;
  final List<WhatsAppPhoto> whatsappPhotos;
  final List<PhotoMetadata> geotaggedRecords;
  final DateTime? oldestPhotoDate;
}

class GalleryService {
  static const _permission = PermissionRequestOption(
    androidPermission: AndroidPermission(
      type: RequestType.image,
      mediaLocation: true,
    ),
  );

  Future<GalleryScan> scan({
    required void Function(String message) onProgress,
  }) async {
    await PhotoManager.requestPermissionExtend(requestOption: _permission);
    final permission = await PhotoManager.getPermissionState(
      requestOption: _permission,
    );
    if (!permission.hasAccess) {
      return const GalleryScan(access: GalleryAccess.denied);
    }

    const pageSize = 100;
    final count = await PhotoManager.getAssetCount(type: RequestType.image);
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
        final metadata = await Future.wait(batch.map(_metadata));
        records.addAll(metadata.whereType<PhotoMetadata>());
        whatsappPhotos.addAll(metadata.whereType<WhatsAppPhoto>());
      }
      onProgress('Analizando fotos: ${seen.length} de $count');
    }

    onProgress('Revisando álbumes de la galería…');
    final albums = await _readAlbums(seen, onProgress);
    onProgress('Identificando viajes…');
    final detected = detectAlbumTrips(
      await compute(_detect, records),
      albums,
      records,
    );
    final trips = <Trip>[];
    final names = <String, String>{};
    final resolver = PlaceResolver();
    for (final trip in detected) {
      if (trip.stops.isEmpty) {
        trips.add(trip);
        continue;
      }
      final point = trip.stops.first;
      final name = names[point.label] ?? await resolver.nameFor(point);
      names[point.label] = name;
      trips.add(trip.withDestination(name));
    }

    return GalleryScan(
      access: permission.isLimited ? GalleryAccess.limited : GalleryAccess.full,
      totalPhotos: seen.length,
      geotaggedPhotos: records.length,
      trips: trips,
      whatsappPhotos: whatsappPhotos,
      geotaggedRecords: records,
      oldestPhotoDate: oldestPhotoDate,
    );
  }

  Future<void> openSettings() => PhotoManager.openSetting();

  Future<List<AlbumPhotos>> _readAlbums(
    Set<String> seen,
    void Function(String) onProgress,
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
      for (final path in paths) {
        if (path.isAll) continue;
        final query = albumPlaceQuery(path.name);
        if (query == null) continue;
        if (!verified.containsKey(query)) {
          verified[query] = await resolver.verifyAlbumPlace(path.name);
        }
        final place = verified[query];
        if (place == null) continue;
        try {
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
          onProgress('Revisando álbumes: ${result.length}');
        } on PlatformException {
          // An album may disappear or become inaccessible while reading it.
        }
      }
    } on PlatformException {
      // The GPS scan is still usable if the album listing is unavailable.
    }
    return result;
  }

  Future<Object?> _metadata(AssetEntity asset) async {
    final takenAt =
        asset.createDateSecond == null || asset.createDateSecond == 0
        ? null
        : asset.createDateTime;
    try {
      final latitudeLongitude = asset.latLng ?? await asset.latlngAsync();
      if (latitudeLongitude != null) {
        final point = GeoPoint(
          latitudeLongitude.latitude,
          latitudeLongitude.longitude,
        );
        if (point.isValid &&
            takenAt != null &&
            !takenAt.isAfter(DateTime.now())) {
          return PhotoMetadata(id: asset.id, takenAt: takenAt, location: point);
        }
        if (point.isValid) return null;
      }
    } on PlatformException {
      // A photo may have been removed or its original location redacted.
    }
    try {
      return WhatsAppPhoto.fromAsset(
        id: asset.id,
        name: asset.title ?? await asset.titleAsync,
        path: asset.relativePath,
        galleryDate: takenAt,
      );
    } on PlatformException {
      return null;
    }
  }
}

List<Trip> _detect(List<PhotoMetadata> photos) =>
    const TripDetector().detect(photos);
