import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/trips/original_photo_metadata.dart';

void main() {
  test('Original camera GPS and capture date are decoded together', () {
    final metadata = OriginalPhotoMetadata.fromNative({
      'latitude': 40.4168,
      'longitude': -3.7038,
      'capturedAt': '2025:08:15 14:31:25',
      'offset': '+02:00',
    });
    expect(metadata.location?.latitude, 40.4168);
    expect(metadata.location?.longitude, -3.7038);
    expect(metadata.capturedAt?.toUtc(), DateTime.utc(2025, 8, 15, 12, 31, 25));
  });

  test('Missing or invalid GPS does not become an artificial location', () {
    expect(OriginalPhotoMetadata.fromNative({}).location, isNull);
    expect(
      OriginalPhotoMetadata.fromNative({
        'latitude': 91,
        'longitude': 1,
      }).location,
      isNull,
    );
    expect(
      OriginalPhotoMetadata.fromNative({'capturedAt': 'unknown'}).capturedAt,
      isNull,
    );
    expect(
      OriginalPhotoMetadata.fromNative({
        'latitude': 0,
        'longitude': 0,
      }).location?.latitude,
      0,
    );
  });
}
