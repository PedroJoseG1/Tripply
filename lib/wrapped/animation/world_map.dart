import 'dart:convert';
import 'dart:ui';

import 'package:flutter/services.dart';

import '../../trips/trip.dart';

class WorldMap {
  WorldMap._(this.land);

  final Path land;

  static Future<WorldMap> load() async => WorldMap.fromGeoJson(
    await rootBundle.loadString('assets/maps/land.geojson'),
  );

  factory WorldMap.fromGeoJson(String data) {
    final json = jsonDecode(data) as Map<String, dynamic>;
    final path = Path()..fillType = PathFillType.evenOdd;
    void addPolygon(List<dynamic> rings) {
      for (final ring in rings.cast<List<dynamic>>()) {
        if (ring.isEmpty) continue;
        final points = ring.cast<List<dynamic>>();
        path.moveTo(
          (points.first[0] as num).toDouble(),
          -(points.first[1] as num).toDouble(),
        );
        for (final point in points.skip(1)) {
          path.lineTo(
            (point[0] as num).toDouble(),
            -(point[1] as num).toDouble(),
          );
        }
        path.close();
      }
    }

    for (final feature in json['features'] as List<dynamic>) {
      final geometry = feature['geometry'] as Map<String, dynamic>;
      final coordinates = geometry['coordinates'] as List<dynamic>;
      if (geometry['type'] == 'Polygon') {
        addPolygon(coordinates);
      } else if (geometry['type'] == 'MultiPolygon') {
        for (final polygon in coordinates.cast<List<dynamic>>()) {
          addPolygon(polygon);
        }
      }
    }
    if (path.getBounds().isEmpty) {
      throw const FormatException('El mapa no contiene datos de tierra.');
    }
    return WorldMap._(path);
  }

  bool isLand(GeoPoint point) =>
      land.contains(Offset(point.longitude, -point.latitude));
}
