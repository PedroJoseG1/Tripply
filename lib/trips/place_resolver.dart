import 'package:flutter/widgets.dart';
import 'package:geocoding/geocoding.dart';

import '../l10n/tripply_strings.dart';
import 'trip.dart';
import 'album_trip_detector.dart';

class PlaceResolver {
  static const _timeout = Duration(seconds: 4);

  Future<String?> verifyAlbumPlace(String albumName) async {
    final query = albumPlaceQuery(albumName);
    if (query == null) return null;
    for (final locale in {
      TripplyLanguages.current,
      const Locale('es'),
      const Locale('en'),
    }) {
      try {
        final places = await Geocoding(
          locale: locale,
        ).placemarkFromAddress(query).timeout(_timeout);
        for (final place in places) {
          if (matchesCityOrCountry(
            query,
            city: place.locality,
            country: place.country,
          )) {
            return query;
          }
        }
      } catch (_) {
        // A failed lookup does not establish that the album names a place.
      }
    }
    return null;
  }

  Future<String> nameFor(GeoPoint point) async {
    try {
      final places = await Geocoding(locale: TripplyLanguages.current)
          .placemarkFromCoordinates(point.latitude, point.longitude)
          .timeout(_timeout);
      if (places.isNotEmpty) {
        final place = places.first;
        final city =
            [
              place.locality,
              place.subAdministrativeArea,
              place.administrativeArea,
            ].whereType<String>().firstWhere(
              (value) => value.trim().isNotEmpty,
              orElse: () => '',
            );
        final name = {
          city,
          place.country ?? '',
        }.where((value) => value.trim().isNotEmpty).join(', ');
        if (name.isNotEmpty) return name;
      }
    } catch (_) {
      // The OS geocoder may be offline or may not have a name for this point.
    }
    return point.label;
  }

  Future<GeoPoint?> coordinatesFor(String name) async {
    if (name.trim().isEmpty) return null;
    try {
      final locations = await Geocoding(
        locale: TripplyLanguages.current,
      ).locationFromAddress(name).timeout(_timeout);
      if (locations.isNotEmpty) {
        final point = GeoPoint(
          locations.first.latitude,
          locations.first.longitude,
        );
        if (point.isValid) return point;
      }
    } catch (_) {
      // The text entered by the user can still be saved without coordinates.
    }
    return null;
  }
}
