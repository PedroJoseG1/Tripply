import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/rendering.dart' show Matrix4;

import '../../trips/trip.dart';
import 'globe_flight.dart';
import 'world_map.dart';

/// Rasterize the local coastline once, then map it onto a sphere. The grid
/// follows geographic meridians, including at the poles and the date line.
class GlobeSurface {
  GlobeSurface(WorldMap map) {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(_width / 360, _height / 180)
      ..translate(180, 90);
    final white = Paint()..color = const Color(0xFFFFFFFF);
    canvas.drawPath(map.land, white);
    final grid = Paint()
      ..color = const Color(0x33FFFFFF)
      ..strokeWidth = .16;
    for (var lon = -180.0; lon < 180; lon += 30) {
      canvas.drawLine(Offset(lon, -90), Offset(lon, 90), grid);
    }
    for (var lat = -60.0; lat <= 60; lat += 30) {
      canvas.drawLine(Offset(-180, lat), Offset(180, lat), grid);
    }
    final picture = recorder.endRecording();
    _texture = picture.toImageSync(_width, _height);
    picture.dispose();
    _shader = ImageShader(
      _texture,
      TileMode.clamp,
      TileMode.clamp,
      Matrix4.identity().storage,
      filterQuality: FilterQuality.low,
    );
  }

  static const _width = 2048;
  static const _height = 1024;
  static const _columns = 120;
  static const _rows = 60;
  static const _stride = _columns + 1;
  static final _points = [
    for (var row = 0; row <= _rows; row++)
      for (var column = 0; column <= _columns; column++)
        GlobePoint.fromGeo(
          GeoPoint(90 - row * 180 / _rows, column * 360 / _columns - 180),
        ),
  ];
  static final _uv = Float32List.fromList([
    for (var row = 0; row <= _rows; row++)
      for (var column = 0; column <= _columns; column++) ...[
        column * _width / _columns,
        row * _height / _rows,
      ],
  ]);
  final _positions = Float32List(_points.length * 2);
  final _visible = Uint8List(_points.length);
  final _indices = Uint16List(_rows * _columns * 6);
  late final Image _texture;
  late final ImageShader _shader;

  void paint(
    Canvas canvas,
    GlobeProjection view,
    Offset center,
    double radius,
    Color land,
  ) {
    for (var i = 0; i < _points.length; i++) {
      final point = view.project(_points[i]);
      _visible[i] = point == null ? 0 : 1;
      if (point == null) continue;
      _positions[2 * i] = center.dx + radius * point.dx;
      _positions[2 * i + 1] = center.dy + radius * point.dy;
    }
    var count = 0;
    void triangle(int a, int b, int c) {
      if (_visible[a] == 0 || _visible[b] == 0 || _visible[c] == 0) return;
      _indices[count++] = a;
      _indices[count++] = b;
      _indices[count++] = c;
    }

    for (var row = 0; row < _rows; row++) {
      for (var column = 0; column < _columns; column++) {
        final a = row * _stride + column;
        triangle(a, a + 1, a + _stride);
        triangle(a + 1, a + _stride + 1, a + _stride);
      }
    }
    final mesh = Vertices.raw(
      VertexMode.triangles,
      _positions,
      textureCoordinates: _uv,
      indices: Uint16List.sublistView(_indices, 0, count),
    );
    canvas.drawVertices(
      mesh,
      BlendMode.srcOver,
      Paint()
        ..shader = _shader
        ..colorFilter = ColorFilter.mode(land, BlendMode.srcIn),
    );
    mesh.dispose();
  }

  void dispose() {
    _shader.dispose();
    _texture.dispose();
  }
}
