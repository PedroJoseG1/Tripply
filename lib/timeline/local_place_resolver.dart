import 'dart:convert';

import 'package:flutter/services.dart';

import '../trips/trip.dart';
import '../l10n/tripply_strings.dart';

class LocalPlaceResolver {
  LocalPlaceResolver._(this._places);
  final List<_Place> _places;

  static Future<LocalPlaceResolver> load() async {
    final data =
        jsonDecode(await rootBundle.loadString('assets/maps/places.json'))
            as List;
    return LocalPlaceResolver._(
      data
          .map(
            (row) => _Place(
              row[0] as String,
              row[1] as String? ?? '',
              GeoPoint((row[2] as num).toDouble(), (row[3] as num).toDouble()),
            ),
          )
          .toList(),
    );
  }

  String nameFor(GeoPoint point) {
    _Place? nearest;
    var distance = 80.0;
    for (final place in _places) {
      final km = point.distanceTo(place.location);
      if (km < distance) {
        distance = km;
        nearest = place;
      }
    }
    if (nearest == null) return point.label;
    final city = distance > 12
        ? tr('Cerca de {0}', [nearest.name])
        : nearest.name;
    return nearest.country.isEmpty ? city : '$city, ${nearest.country}';
  }
}

class _Place {
  const _Place(this.name, this.country, this.location);
  final String name;
  final String country;
  final GeoPoint location;
}
