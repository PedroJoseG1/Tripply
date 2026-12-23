import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../trips/photo_thumbnail.dart';
import '../../trips/trip.dart';
import 'journey_timeline.dart';
import 'world_map.dart';

class JourneyRenderer {
  JourneyRenderer({
    required this.timeline,
    required this.map,
    required this.photos,
  });

  static const width = 720;
  static const height = 1280;
  static const size = Size(720, 1280);
  static const _mapArea = Rect.fromLTWH(28, 232, 664, 732);
  static const _background = Color(0xFF102C32);
  static const _accent = Color(0xFFF9C76B);
  static const _ocean = Color(0xFF194852);
  static const _land = Color(0xFF75A99C);

  final JourneyTimeline timeline;
  final WorldMap map;
  final Map<String, ui.Image> photos;
  final Map<JourneyScene, _SceneMap> _maps = {};

  _SceneMap _projection(JourneyScene scene) =>
      _maps.putIfAbsent(scene, () => _SceneMap(scene, _mapArea));

  Future<ui.Image> prepareMapBackground(JourneyScene scene) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..translate(-_mapArea.left, -_mapArea.top);
    _drawMapBackground(canvas, _projection(scene));
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(
        _mapArea.width.toInt(),
        _mapArea.height.toInt(),
      );
    } finally {
      picture.dispose();
    }
  }

  void paint(
    Canvas canvas,
    Size target,
    double time, {
    ui.Image? mapBackground,
  }) {
    canvas.save();
    canvas.scale(target.width / width, target.height / height);
    canvas.drawRect(Offset.zero & size, Paint()..color = _background);
    final frame = timeline.at(time);
    final scene = frame.scene;
    final mapScene = _projection(scene);

    _text(
      canvas,
      'TRIPPLY WRAPPED ${timeline.wrapped.year}',
      const Offset(34, 30),
      650,
      fontSize: 24,
      color: _accent,
      weight: FontWeight.w700,
    );
    _text(
      canvas,
      scene.trip.destination,
      const Offset(34, 74),
      652,
      fontSize: 48,
      maxLines: 2,
      weight: FontWeight.w800,
    );
    _text(
      canvas,
      'Viaje ${scene.tripNumber} de ${timeline.wrapped.trips.length}',
      const Offset(36, 190),
      648,
      fontSize: 24,
      color: const Color(0xFFB7D2D1),
    );

    _drawMap(canvas, mapScene, scene, frame.progress, mapBackground);
    _drawFooter(canvas, scene);
    canvas.restore();
  }

  void _drawMap(
    Canvas canvas,
    _SceneMap projection,
    JourneyScene scene,
    double progress,
    ui.Image? mapBackground,
  ) {
    canvas.save();
    final outline = RRect.fromRectAndRadius(
      _mapArea,
      const Radius.circular(30),
    );
    canvas.clipRRect(outline);
    if (mapBackground == null) {
      _drawMapBackground(canvas, projection);
    } else {
      canvas.drawImage(mapBackground, _mapArea.topLeft, Paint());
    }

    _drawRoute(canvas, projection, scene, progress);
    canvas.restore();
    _text(
      canvas,
      'Natural Earth',
      const Offset(44, 930),
      200,
      fontSize: 15,
      color: const Color(0xFFDCEAE5),
    );
  }

  void _drawMapBackground(Canvas canvas, _SceneMap projection) {
    canvas.drawRect(_mapArea, Paint()..color = _ocean);
    canvas.save();
    canvas.translate(
      _mapArea.center.dx - projection.longitude * projection.scale,
      _mapArea.center.dy + projection.latitude * projection.scale,
    );
    canvas.scale(projection.scale);
    final grid = Paint()
      ..color = Colors.white.withValues(alpha: .08)
      ..strokeWidth = 1 / projection.scale;
    for (var longitude = -540; longitude <= 540; longitude += 15) {
      canvas.drawLine(
        Offset(longitude.toDouble(), -90),
        Offset(longitude.toDouble(), 90),
        grid,
      );
    }
    for (var latitude = -90; latitude <= 90; latitude += 15) {
      canvas.drawLine(
        Offset(-540, latitude.toDouble()),
        Offset(540, latitude.toDouble()),
        grid,
      );
    }
    final fill = Paint()..color = _land;
    final shore = Paint()
      ..color = const Color(0xFF95BEB1)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15 / projection.scale;
    for (final shift in [-360.0, 0.0, 360.0]) {
      canvas.save();
      canvas.translate(shift, 0);
      canvas.drawPath(map.land, fill);
      canvas.drawPath(map.land, shore);
      canvas.restore();
    }
    canvas.restore();
  }

  void _drawRoute(
    Canvas canvas,
    _SceneMap projection,
    JourneyScene scene,
    double progress,
  ) {
    if (scene.from != null && scene.to != null && projection.metric != null) {
      final metric = projection.metric!;
      canvas.drawPath(
        projection.route!,
        Paint()
          ..color = Colors.white.withValues(alpha: .35)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round,
      );
      final movement = Curves.easeInOutCubic.transform(
        (progress / .82).clamp(0.0, 1.0),
      );
      final distance = metric.length * movement;
      canvas.drawPath(
        metric.extractPath(0, distance),
        Paint()
          ..color = _accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8
          ..strokeCap = StrokeCap.round,
      );
      _pin(canvas, projection.project(scene.from!), 10, Colors.white);
      _pin(canvas, projection.project(scene.to!), 10, _accent);
      final position =
          metric.getTangentForOffset(distance)?.position ??
          projection.project(scene.from!);
      _transportMarker(canvas, position, scene.transport!);
    } else if (scene.to != null) {
      _pin(canvas, projection.project(scene.to!), 22, _accent);
    } else {
      final panel = RRect.fromRectAndRadius(
        Rect.fromCenter(center: _mapArea.center, width: 400, height: 110),
        const Radius.circular(20),
      );
      canvas.drawRRect(
        panel,
        Paint()..color = _background.withValues(alpha: .9),
      );
      _text(
        canvas,
        'Ubicación sin coordenadas',
        Offset(_mapArea.center.dx - 178, _mapArea.center.dy - 30),
        356,
        fontSize: 30,
        align: TextAlign.center,
        maxLines: 2,
      );
    }
  }

  void _drawFooter(Canvas canvas, JourneyScene scene) {
    final photo = photos[scene.trip.id];
    var titleX = 36.0;
    if (photo != null) {
      const photoArea = Rect.fromLTWH(28, 996, 222, 222);
      canvas.save();
      canvas.clipRRect(
        RRect.fromRectAndRadius(photoArea, const Radius.circular(22)),
      );
      final source = Rect.fromLTWH(
        0,
        0,
        photo.width.toDouble(),
        photo.height.toDouble(),
      );
      final fitted = applyBoxFit(BoxFit.cover, source.size, photoArea.size);
      canvas.drawImageRect(
        photo,
        Alignment.center.inscribe(fitted.source, source),
        photoArea,
        Paint()..filterQuality = FilterQuality.medium,
      );
      canvas.restore();
      titleX = 274;
    }
    final heading =
        scene.transport?.label ??
        (scene.to == null ? 'Recuerdo del viaje' : 'Destino');
    _text(
      canvas,
      heading,
      Offset(titleX, 1002),
      686 - titleX,
      color: _accent,
      fontSize: 34,
      weight: FontWeight.bold,
    );
    final route = scene.transport != null
        ? '${scene.distanceKm.round()} km · recorrido estimado'
        : 'Lugar visitado';
    _text(
      canvas,
      route,
      Offset(titleX, 1054),
      686 - titleX,
      fontSize: 24,
      maxLines: 2,
    );
    final start = _formatDate(scene.trip.startDate);
    final end = _formatDate(scene.trip.endDate);
    _text(
      canvas,
      start == end ? start : '$start – $end',
      Offset(titleX, 1130),
      686 - titleX,
      fontSize: 22,
      color: const Color(0xFFB7D2D1),
      maxLines: 2,
    );
  }

  String _formatDate(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

  void _pin(Canvas canvas, Offset center, double radius, Color color) {
    canvas.drawCircle(center, radius + 3, Paint()..color = _background);
    canvas.drawCircle(center, radius, Paint()..color = color);
  }

  void _transportMarker(Canvas canvas, Offset center, Transport transport) {
    final icon = switch (transport) {
      Transport.car => Icons.directions_car_filled,
      Transport.plane => Icons.flight,
      Transport.boat => Icons.directions_boat_filled,
    };
    canvas.drawCircle(
      center.translate(0, 3),
      31,
      Paint()..color = Colors.black38,
    );
    canvas.drawCircle(center, 30, Paint()..color = _accent);
    final painter = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: 37,
          color: _background,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      center - Offset(painter.width / 2, painter.height / 2),
    );
    painter.dispose();
  }

  void _text(
    Canvas canvas,
    String text,
    Offset offset,
    double maxWidth, {
    required double fontSize,
    Color color = Colors.white,
    FontWeight weight = FontWeight.w500,
    int maxLines = 1,
    TextAlign align = TextAlign.left,
  }) {
    final painter =
        TextPainter(
          text: TextSpan(
            text: text,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: weight,
              color: color,
              height: 1.12,
            ),
          ),
          textDirection: TextDirection.ltr,
          textAlign: align,
          maxLines: maxLines,
          ellipsis: '…',
        )..layout(
          minWidth: align == TextAlign.center ? maxWidth : 0,
          maxWidth: maxWidth,
        );
    painter.paint(canvas, offset);
    painter.dispose();
  }

  void dispose() {
    for (final photo in photos.values) {
      photo.dispose();
    }
    photos.clear();
  }
}

class _SceneMap {
  _SceneMap(JourneyScene scene, this.area) {
    final to = scene.to;
    if (to == null) {
      longitude = 0;
      latitude = 0;
      scale = math.min(area.width / 360, area.height / 180);
      return;
    }
    final from = scene.from ?? to;
    final delta = wrapLongitude(to.longitude - from.longitude);
    longitude = wrapLongitude(from.longitude + delta / 2);
    latitude = (from.latitude + to.latitude) / 2;
    scale = math.min(
      (area.width - 132) / math.max(delta.abs(), 8),
      (area.height - 132) / math.max((to.latitude - from.latitude).abs(), 8),
    );
    if (scene.from != null) {
      final start = project(from);
      final end = project(to);
      route = Path()..moveTo(start.dx, start.dy);
      if (scene.transport == Transport.plane) {
        final midpoint = Offset.lerp(start, end, .5)!;
        final lift = math.min((end - start).distance * .22, 100.0);
        route!.quadraticBezierTo(
          midpoint.dx,
          midpoint.dy - lift,
          end.dx,
          end.dy,
        );
      } else {
        route!.lineTo(end.dx, end.dy);
      }
      metric = route!.computeMetrics().firstOrNull;
    }
  }

  final Rect area;
  late final double longitude;
  late final double latitude;
  late final double scale;
  Path? route;
  ui.PathMetric? metric;

  Offset project(GeoPoint point) =>
      area.center +
      Offset(
        wrapLongitude(point.longitude - longitude) * scale,
        (latitude - point.latitude) * scale,
      );
}

Future<Map<String, ui.Image>> loadJourneyPhotos(
  JourneyTimeline timeline,
) async {
  final images = <String, ui.Image>{};
  for (final trip in timeline.wrapped.trips) {
    for (final id in trip.allPhotoIds.take(3)) {
      try {
        final bytes = await loadPhotoThumbnail(id, 360);
        if (bytes == null || bytes.isEmpty) continue;
        final codec = await ui.instantiateImageCodec(bytes);
        try {
          images[trip.id] = (await codec.getNextFrame()).image;
        } finally {
          codec.dispose();
        }
        break;
      } catch (_) {
        // A missing photo must not prevent the route from being animated.
      }
    }
  }
  return images;
}

class JourneyPainter extends CustomPainter {
  const JourneyPainter(this.renderer, this.progress);
  final JourneyRenderer renderer;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) =>
      renderer.paint(canvas, size, progress);

  @override
  bool shouldRepaint(covariant JourneyPainter oldDelegate) =>
      oldDelegate.renderer != renderer || oldDelegate.progress != progress;
}
