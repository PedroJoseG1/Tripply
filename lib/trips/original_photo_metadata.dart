import 'dart:io';

import 'package:flutter/services.dart';
import 'package:photo_manager/photo_manager.dart';

import 'trip.dart';

class OriginalPhotoMetadata {
  const OriginalPhotoMetadata({this.location, this.capturedAt});

  final GeoPoint? location;
  final DateTime? capturedAt;

  factory OriginalPhotoMetadata.fromNative(Map<dynamic, dynamic> data) {
    final latitude = data['latitude'];
    final longitude = data['longitude'];
    final point = latitude is num && longitude is num
        ? GeoPoint(latitude.toDouble(), longitude.toDouble())
        : null;
    final rawDate = data['capturedAt'];
    DateTime? date;
    if (rawDate is String) {
      final match = RegExp(
        r'^(\d{4}):(\d{2}):(\d{2}) (\d{2}):(\d{2}):(\d{2})$',
      ).firstMatch(rawDate);
      if (match != null) {
        final offset = data['offset'];
        final suffix =
            offset is String && RegExp(r'^[+-]\d{2}:\d{2}$').hasMatch(offset)
            ? offset
            : '';
        date = DateTime.tryParse(
          '${match[1]}-${match[2]}-${match[3]}T${match[4]}:${match[5]}:${match[6]}$suffix',
        )?.toLocal();
      }
    }
    return OriginalPhotoMetadata(
      location: point?.isValid == true ? point : null,
      capturedAt: date,
    );
  }
}

class OriginalPhotoMetadataReader {
  static const _channel = MethodChannel('tripply/photo_metadata');

  Future<bool?> requestLocationAccess() async {
    if (!Platform.isAndroid) return null;
    try {
      return await _channel.invokeMethod<bool>('requestLocationAccess');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<OriginalPhotoMetadata> read(AssetEntity asset) async {
    if (Platform.isAndroid) {
      try {
        final data = await _channel.invokeMapMethod<String, dynamic>(
          'readOriginalMetadata',
          {'id': asset.id},
        );
        if (data != null) {
          final original = OriginalPhotoMetadata.fromNative(data);
          if (original.location != null) return original;
          final indexedLocation = asset.latLng;
          final point = indexedLocation == null
              ? null
              : GeoPoint(indexedLocation.latitude, indexedLocation.longitude);
          return OriginalPhotoMetadata(
            location: point?.isValid == true ? point : null,
            capturedAt: original.capturedAt,
          );
        }
      } on PlatformException {
        // Fall back to the photo library's metadata when the native reader fails.
      } on MissingPluginException {
        // The native channel is registered on Android builds of Tripply.
      }
    }
    try {
      final location = asset.latLng ?? await asset.latlngAsync();
      final point = location == null
          ? null
          : GeoPoint(location.latitude, location.longitude);
      return OriginalPhotoMetadata(
        location: point?.isValid == true ? point : null,
      );
    } on PlatformException {
      return const OriginalPhotoMetadata();
    }
  }
}
