import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../trips/trip.dart';
import '../video/wrapped_stats.dart';
import '../video/wrapped_video_format.dart';
import '../video/wrapped_video_options.dart';
import '../video/wrapped_video_theme.dart';
import 'journey_timeline.dart';
import 'video_photo_loader.dart';
import 'world_map.dart';

class _MomentResources {
  _MomentResources({
    this.mapBackground,
    required this.photoIds,
    required this.photos,
  });

  final ui.Image? mapBackground;
  final List<String> photoIds;

  /// Images loaded by the renderer (owned and disposed with the resources).
  final Map<String, ui.Image> photos;

  void dispose() {
    mapBackground?.dispose();
    for (final image in photos.values) {
      image.dispose();
    }
  }
}

class JourneyRenderer {
  JourneyRenderer({
    required this.timeline,
    required this.map,
    WrappedVideoOptions options = const WrappedVideoOptions(),
    Map<String, ui.Image> photos = const {},
    VideoPhotoLoader? photoLoader,
  }) : _options = options,
       _preloadedPhotos = Map.of(photos),
       _photoLoader = photoLoader ?? loadVideoPhoto;

  final JourneyTimeline timeline;
  final WorldMap map;
  final Map<String, ui.Image> _preloadedPhotos;
  final VideoPhotoLoader _photoLoader;
  final Map<int, _MomentResources> _resources = {};
  final Map<int, Future<void>> _pending = {};
  final Map<JourneyScene, _SceneMap> _maps = {};
  late final WrappedStats _stats = WrappedStats.fromWrapped(timeline.wrapped);
  WrappedVideoOptions _options;
  bool _disposed = false;
  int _generation = 0;
  int _revision = 0;

  WrappedVideoOptions get options => _options;
  WrappedVideoTheme get theme => _options.theme;
  WrappedVideoFormat get format => _options.format;
  WrappedStats get stats => _stats;

  int get width => format.width;
  int get height => format.height;
  Size get size => Size(width.toDouble(), height.toDouble());

  double get _pad => switch (format.id) {
    'square' => 48,
    'landscape' => 44,
    _ => 36,
  };

  Rect get _mapRect => switch (format.id) {
    'square' => const Rect.fromLTWH(48, 224, 984, 470),
    'landscape' => const Rect.fromLTWH(44, 190, 700, 480),
    _ => const Rect.fromLTWH(28, 236, 664, 700),
  };

  Offset get _kickerOrigin => Offset(_pad, switch (format.id) {
    'vertical' => 64,
    'square' => 44,
    _ => 32,
  });

  /// Changes whenever the painted output may have changed without playback
  /// advancing (theme, title, cover photo or async resources loaded).
  int get revision => _revision;

  void updateOptions(WrappedVideoOptions options) {
    if (options == _options) return;
    final previousFormat = _options.formatId;
    final previousCover = resolveCoverPhotoId(
      timeline.wrapped,
      _options.coverPhotoId,
    );
    _options = options;
    final nextCover = resolveCoverPhotoId(
      timeline.wrapped,
      options.coverPhotoId,
    );
    if (previousFormat != options.formatId) {
      _generation++;
      _pending.clear();
      for (final resources in _resources.values) {
        resources.dispose();
      }
      _resources.clear();
      _maps.clear();
    } else if (previousCover != nextCover) {
      _generation++;
      invalidateMoment(0);
    }
    _revision++;
  }

  bool hasMomentResources(int index) => _resources.containsKey(index);

  void invalidateMoment(int index) {
    _pending.remove(index);
    final resources = _resources.remove(index);
    resources?.dispose();
    _revision++;
  }

  /// Releases cached photos/maps for moments that are no longer needed.
  void retainMoments(Set<int> keep) {
    final toRemove = _resources.keys
        .where((key) => !keep.contains(key))
        .toList();
    if (toRemove.isEmpty) return;
    for (final key in toRemove) {
      _resources.remove(key)?.dispose();
    }
    _revision++;
  }

  Future<void> prepareMoment(int index) {
    if (_disposed || index < 0 || index >= timeline.moments.length) {
      return Future.value();
    }
    if (_resources.containsKey(index)) return Future.value();
    final pending = _pending[index];
    if (pending != null) return pending;
    late final Future<void> future;
    future = _loadMoment(index).whenComplete(() {
      if (identical(_pending[index], future)) _pending.remove(index);
    });
    _pending[index] = future;
    return future;
  }

  List<String> _coverCandidates() {
    final ids = wrappedPhotoIds(timeline.wrapped);
    final preferred = _options.coverPhotoId;
    if (preferred == null || !ids.contains(preferred)) return ids;
    return [preferred, ...ids.where((id) => id != preferred)];
  }

  Future<void> _loadMoment(int index) async {
    final generation = _generation;
    final moment = timeline.moments[index];
    ui.Image? mapBackground;
    if (moment.kind == JourneyMomentKind.route && moment.scene != null) {
      try {
        mapBackground = await prepareMapBackground(moment.scene!);
      } catch (_) {
        mapBackground = null;
      }
    }
    if (_disposed || generation != _generation) {
      mapBackground?.dispose();
      return;
    }

    final orderedIds = <String>[];
    final loaded = <String, ui.Image>{};
    if (moment.kind == JourneyMomentKind.cover) {
      for (final id in _coverCandidates()) {
        if (_disposed || generation != _generation) break;
        if (_preloadedPhotos.containsKey(id)) {
          orderedIds.add(id);
          break;
        }
        final image = await _photoLoader(id);
        if (image != null) {
          loaded[id] = image;
          orderedIds.add(id);
          break;
        }
      }
    } else if (moment.kind == JourneyMomentKind.destination &&
        moment.photoIds.isNotEmpty) {
      final results = await Future.wait(
        moment.photoIds.map((id) async {
          if (_preloadedPhotos.containsKey(id)) {
            return (id, null as ui.Image?);
          }
          final image = await _photoLoader(id);
          return (id, image);
        }),
      );
      for (final (id, image) in results) {
        if (image != null) {
          loaded[id] = image;
          orderedIds.add(id);
        } else if (_preloadedPhotos.containsKey(id)) {
          orderedIds.add(id);
        }
      }
    }

    if (_disposed || generation != _generation) {
      mapBackground?.dispose();
      for (final image in loaded.values) {
        image.dispose();
      }
      return;
    }
    _resources[index]?.dispose();
    _resources[index] = _MomentResources(
      mapBackground: mapBackground,
      photoIds: List.unmodifiable(orderedIds),
      photos: loaded,
    );
    _revision++;
  }

  ui.Image? _imageFor(String id, _MomentResources? resources) =>
      resources?.photos[id] ?? _preloadedPhotos[id];

  _SceneMap _projection(JourneyScene scene) =>
      _maps.putIfAbsent(scene, () => _SceneMap(scene, _mapRect));

  Future<ui.Image> prepareMapBackground(JourneyScene scene) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..translate(-_mapRect.left, -_mapRect.top);
    _drawMapBackground(canvas, _projection(scene), theme);
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(
        _mapRect.width.toInt(),
        _mapRect.height.toInt(),
      );
    } finally {
      picture.dispose();
    }
  }

  void paint(Canvas canvas, Size target, double time) {
    final frame = timeline.at(time);
    final moment = frame.moment;
    final theme = this.theme;
    final resources = _resources[frame.index];
    canvas.save();
    canvas.scale(target.width / width, target.height / height);
    _paintBackground(canvas, theme);
    switch (moment.kind) {
      case JourneyMomentKind.cover:
        _paintCover(canvas, theme, moment, frame.progress, resources);
      case JourneyMomentKind.route:
        _paintRoute(canvas, theme, moment, frame.progress, resources);
      case JourneyMomentKind.destination:
        _paintDestination(canvas, theme, moment, frame.progress, resources);
      case JourneyMomentKind.stats:
        _paintStats(canvas, theme, moment, frame.progress);
    }
    _paintSceneTransition(canvas, theme, frame.index, frame.progress);
    canvas.restore();
  }

  void _paintBackground(Canvas canvas, WrappedVideoTheme theme) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()..shader = theme.backgroundGradient.createShader(rect),
    );
  }

  void _paintSceneTransition(
    Canvas canvas,
    WrappedVideoTheme theme,
    int index,
    double progress,
  ) {
    final moment = timeline.moments[index];
    final total = moment.duration.inMicroseconds;
    if (total <= 0) return;
    final fadeIn = (Duration(milliseconds: 320).inMicroseconds / total).clamp(
      0.02,
      0.28,
    );
    final fadeOut = (Duration(milliseconds: 260).inMicroseconds / total).clamp(
      0.02,
      0.24,
    );
    var overlay = 0.0;
    if (progress < fadeIn) {
      final t = progress / fadeIn;
      overlay = (1 - t) * (1 - t);
    }
    final isLast = index == timeline.moments.length - 1;
    if (!isLast) {
      final remaining = 1 - progress;
      if (remaining < fadeOut) {
        final t = remaining / fadeOut;
        overlay = math.max(overlay, (1 - t) * (1 - t));
      }
    }
    if (overlay > 0.001) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = theme.backgroundDeep.withValues(alpha: overlay),
      );
    }
  }

  // -------------------------------------------------------------------------
  // Cover
  // -------------------------------------------------------------------------

  void _paintCover(
    Canvas canvas,
    WrappedVideoTheme theme,
    JourneyMoment moment,
    double progress,
    _MomentResources? resources,
  ) {
    final year = timeline.wrapped.year;
    final w = width.toDouble();
    final h = height.toDouble();
    final coverId = resources?.photoIds.isNotEmpty == true
        ? resources!.photoIds.first
        : null;
    final image = coverId == null ? null : _imageFor(coverId, resources);
    if (image != null) {
      final zoom = 1.06 + .08 * Curves.easeOutSine.transform(progress);
      final pan = Offset(12 * (progress - .5), -8 * (progress - .3));
      _drawImageCover(canvas, image, Offset.zero & size, zoom: zoom, pan: pan);
      final top = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          theme.backgroundDeep.withValues(alpha: .72),
          theme.backgroundDeep.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, w, h * .27));
      canvas.drawRect(Rect.fromLTWH(0, 0, w, h * .27), Paint()..shader = top);
      final bottom = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          theme.backgroundDeep.withValues(alpha: 0),
          theme.backgroundDeep.withValues(alpha: .88),
          theme.backgroundDeep,
        ],
        stops: const [0, .58, 1],
      ).createShader(Rect.fromLTWH(0, h * .38, w, h * .62));
      canvas.drawRect(
        Rect.fromLTWH(0, h * .38, w, h * .62),
        Paint()..shader = bottom,
      );
    } else {
      _paintDecorativeBackdrop(canvas, theme, progress);
    }

    _drawKicker(canvas, theme, 'TRIPPLY WRAPPED', _kickerOrigin);
    _drawPill(
      canvas,
      '$year',
      Offset(w - _pad - 104, _kickerOrigin.dy),
      width: 104,
      height: 44,
      fill: theme.textPrimary.withValues(alpha: .12),
      border: theme.textPrimary.withValues(alpha: .26),
      style: _bodyStyle(
        theme,
        size: 20,
        weight: FontWeight.w800,
        color: theme.textPrimary,
        letterSpacing: 1.2,
      ),
    );

    final reveal = Curves.easeOutCubic.transform(
      ((progress - .04) / .42).clamp(0.0, 1.0),
    );
    final titleSize = switch (format.id) {
      'square' => 88.0,
      'landscape' => 74.0,
      _ => 82.0,
    };
    final title = _options.titleOrDefault(year);
    final titleStyle = TextStyle(
      fontFamily: theme.displayFontFamily,
      fontFamilyFallback: [theme.bodyFontFamily],
      fontSize: titleSize,
      fontWeight: theme.titleWeight,
      color: theme.textPrimary.withValues(alpha: reveal),
      height: 1.02,
      letterSpacing: -1.6,
    );
    final titleWidth = w - _pad * 2;
    final titlePainter = _layoutText(
      title,
      titleStyle,
      titleWidth,
      format.id == 'landscape' ? 2 : 3,
    );
    final footerY = h - _pad - 26;
    final statsY = footerY - 96;
    final titleTop = statsY - 18 - titlePainter.height + (1 - reveal) * 22;
    final titleHeight = titlePainter.height;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(_pad + 2, titleTop - 30, 64 * reveal, 8),
        const Radius.circular(4),
      ),
      Paint()..color = theme.accent,
    );
    titlePainter.paint(canvas, Offset(_pad, titleTop));
    titlePainter.dispose();

    final statsLine =
        '${_plural(stats.trips, 'viaje', 'viajes')} · '
        '${_plural(stats.destinations, 'destino', 'destinos')}';
    _text(
      canvas,
      statsLine,
      Offset(_pad, titleTop + titleHeight + 18),
      titleWidth,
      style: _bodyStyle(
        theme,
        size: format.id == 'landscape' ? 22 : 24,
        weight: FontWeight.w600,
        color: theme.textSecondary.withValues(alpha: reveal),
      ),
    );
    _text(
      canvas,
      'Tu año, en un viaje',
      Offset(_pad, footerY),
      titleWidth,
      style: _bodyStyle(
        theme,
        size: format.id == 'landscape' ? 18 : 20,
        weight: FontWeight.w600,
        color: theme.textSecondary.withValues(alpha: .85 * reveal),
      ),
    );
  }

  void _paintDecorativeBackdrop(
    Canvas canvas,
    WrappedVideoTheme theme,
    double progress,
  ) {
    final w = width.toDouble();
    final h = height.toDouble();
    final unit = math.min(w, h);
    final drift = progress * 18;
    final topCenter = Offset(w - w * .1 + drift * .4, h * .16 - drift * .3);
    canvas.drawCircle(
      topCenter,
      unit * .34,
      Paint()..color = theme.accent.withValues(alpha: .18),
    );
    canvas.drawCircle(
      topCenter,
      unit * .23,
      Paint()..color = theme.accent.withValues(alpha: .12),
    );
    canvas.drawCircle(
      Offset(w * .1 - drift * .3, h * .78 + drift * .2),
      unit * .29,
      Paint()..color = theme.accentSoft.withValues(alpha: .12),
    );
    final ringCenter = Offset(w * .17, h * .26);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = theme.accent.withValues(alpha: .24);
    canvas.drawCircle(ringCenter, unit * .125, ring);
    canvas.drawCircle(ringCenter, unit * .07, ring);
    final point = Paint()..color = theme.accent.withValues(alpha: .6);
    canvas.drawCircle(Offset(w * .77, h * .61), 9, point);
    canvas.drawCircle(ringCenter, 12, point);
  }
  // -------------------------------------------------------------------------
  // Route
  // -------------------------------------------------------------------------

  void _paintRoute(
    Canvas canvas,
    WrappedVideoTheme theme,
    JourneyMoment moment,
    double progress,
    _MomentResources? resources,
  ) {
    final scene = moment.scene!;
    final totalTrips = timeline.wrapped.trips.length;
    final projection = _projection(scene);
    final titleSize = switch (format.id) {
      'square' => 52.0,
      'landscape' => 42.0,
      _ => 48.0,
    };
    final titleWidth = format.id == 'landscape'
        ? width.toDouble() - _pad - 24
        : width.toDouble() - _pad * 2;
    _drawKicker(
      canvas,
      theme,
      'VIAJE ${scene.tripNumber} DE $totalTrips',
      _kickerOrigin,
    );
    final titleTop = _kickerOrigin.dy + 52;
    final destinationPainter = _layoutText(
      scene.trip.destination,
      TextStyle(
        fontFamily: theme.displayFontFamily,
        fontFamilyFallback: [theme.bodyFontFamily],
        fontSize: titleSize,
        fontWeight: theme.titleWeight,
        color: theme.textPrimary,
        height: 1.08,
        letterSpacing: -.8,
      ),
      titleWidth,
      2,
    );
    destinationPainter.paint(canvas, Offset(_pad, titleTop));
    destinationPainter.dispose();

    _drawMapCard(
      canvas,
      theme,
      projection,
      scene,
      progress,
      resources?.mapBackground,
    );
    _drawRouteFooter(canvas, theme, scene, progress);
  }

  void _drawMapCard(
    Canvas canvas,
    WrappedVideoTheme theme,
    _SceneMap projection,
    JourneyScene scene,
    double progress,
    ui.Image? mapBackground,
  ) {
    final outline = RRect.fromRectAndRadius(
      _mapRect,
      const Radius.circular(34),
    );
    canvas.save();
    canvas.clipRRect(outline);
    if (mapBackground == null || mapBackground.width != _mapRect.width) {
      _drawMapBackground(canvas, projection, theme);
    } else {
      canvas.drawImage(mapBackground, _mapRect.topLeft, Paint());
    }
    _drawRoute(canvas, theme, projection, scene, progress);
    canvas.restore();

    canvas.drawRRect(
      outline,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = theme.textPrimary.withValues(alpha: .14),
    );

    // Attribution pill inside the map.
    final attributionStyle = _bodyStyle(
      theme,
      size: 14,
      weight: FontWeight.w600,
      color: Colors.white.withValues(alpha: .85),
    );
    final attribution = _layoutText('Natural Earth', attributionStyle, 150, 1);
    final pillRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        _mapRect.left + 20,
        _mapRect.bottom - 44,
        attribution.width + 20,
        28,
      ),
      const Radius.circular(14),
    );
    canvas.drawRRect(
      pillRect,
      Paint()..color = Colors.black.withValues(alpha: .26),
    );
    attribution.paint(canvas, Offset(_mapRect.left + 30, _mapRect.bottom - 38));
    attribution.dispose();
  }

  void _drawRouteFooter(
    Canvas canvas,
    WrappedVideoTheme theme,
    JourneyScene scene,
    double progress,
  ) {
    final landscape = format.id == 'landscape';
    final square = format.id == 'square';
    final rect = landscape
        ? const Rect.fromLTWH(770, 190, 466, 480)
        : square
        ? const Rect.fromLTWH(48, 716, 984, 276)
        : const Rect.fromLTWH(28, 966, 664, 266);
    final card = RRect.fromRectAndRadius(rect, const Radius.circular(34));
    canvas.drawRRect(
      card,
      Paint()..color = theme.textPrimary.withValues(alpha: .08),
    );
    canvas.drawRRect(
      card,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = theme.textPrimary.withValues(alpha: .16),
    );

    final transport = scene.transport;
    final icon = switch (transport) {
      Transport.car => Icons.directions_car_filled_rounded,
      Transport.plane => Icons.flight_rounded,
      Transport.boat => Icons.directions_boat_filled_rounded,
      null =>
        scene.to == null
            ? Icons.image_not_supported_rounded
            : Icons.place_rounded,
    };
    final badgeCenter = landscape
        ? Offset(rect.left + 76, rect.top + 76)
        : Offset(rect.left + 62, rect.top + 66);
    canvas.drawCircle(
      badgeCenter,
      40,
      Paint()..color = theme.accent.withValues(alpha: .18),
    );
    canvas.drawCircle(
      badgeCenter,
      40,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = theme.accent.withValues(alpha: .5),
    );
    _drawIcon(canvas, icon, badgeCenter, 38, theme.accent);

    final heading =
        transport?.label ??
        (scene.to == null ? 'Recuerdo del viaje' : 'Destino');
    final description = transport != null
        ? '${WrappedStats.formatNumber(scene.distanceKm.round())} km · recorrido estimado'
        : 'Lugar visitado';
    final dates = formatTripDates(scene.trip.startDate, scene.trip.endDate);
    if (landscape) {
      final textLeft = rect.left + 30;
      final textWidth = rect.width - 60;
      _text(
        canvas,
        heading.toUpperCase(),
        Offset(textLeft, rect.top + 138),
        textWidth,
        style: _bodyStyle(
          theme,
          size: 20,
          weight: FontWeight.w800,
          color: theme.accent,
          letterSpacing: 1.6,
        ),
      );
      _text(
        canvas,
        description,
        Offset(textLeft, rect.top + 174),
        textWidth,
        maxLines: 2,
        style: _bodyStyle(
          theme,
          size: 30,
          weight: FontWeight.w700,
          color: theme.textPrimary,
        ),
      );
      _text(
        canvas,
        dates,
        Offset(textLeft, rect.top + 252),
        textWidth,
        maxLines: 2,
        style: _bodyStyle(
          theme,
          size: 21,
          weight: FontWeight.w500,
          color: theme.textSecondary,
        ),
      );
    } else {
      final textLeft = rect.left + 122;
      final textWidth = rect.width - 150;
      _text(
        canvas,
        heading.toUpperCase(),
        Offset(textLeft, rect.top + 28),
        textWidth,
        style: _bodyStyle(
          theme,
          size: 20,
          weight: FontWeight.w800,
          color: theme.accent,
          letterSpacing: 1.6,
        ),
      );
      _text(
        canvas,
        description,
        Offset(textLeft, rect.top + 64),
        textWidth,
        maxLines: 2,
        style: _bodyStyle(
          theme,
          size: square ? 30 : 28,
          weight: FontWeight.w700,
          color: theme.textPrimary,
        ),
      );
      _text(
        canvas,
        dates,
        Offset(textLeft, rect.top + 116),
        textWidth,
        maxLines: 2,
        style: _bodyStyle(
          theme,
          size: 21,
          weight: FontWeight.w500,
          color: theme.textSecondary,
        ),
      );
    }

    // Subtle progress bar for the current leg.
    final barRect = Rect.fromLTWH(
      landscape ? rect.left + 30 : rect.left + 24,
      rect.bottom - 52,
      landscape ? rect.width - 60 : rect.width - 48,
      6,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(barRect, const Radius.circular(3)),
      Paint()..color = theme.textPrimary.withValues(alpha: .12),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          barRect.left,
          barRect.top,
          barRect.width * progress.clamp(0.0, 1.0),
          6,
        ),
        const Radius.circular(3),
      ),
      Paint()..color = theme.accent.withValues(alpha: .85),
    );
  }

  void _drawMapBackground(
    Canvas canvas,
    _SceneMap projection,
    WrappedVideoTheme theme,
  ) {
    canvas.drawRect(_mapRect, Paint()..color = theme.ocean);
    canvas.save();
    canvas.translate(
      _mapRect.center.dx - projection.longitude * projection.scale,
      _mapRect.center.dy + projection.latitude * projection.scale,
    );
    canvas.scale(projection.scale);
    final grid = Paint()
      ..color = theme.textPrimary.withValues(alpha: .08)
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
    final fill = Paint()..color = theme.land;
    final shore = Paint()
      ..color = theme.shore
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
    WrappedVideoTheme theme,
    _SceneMap projection,
    JourneyScene scene,
    double progress,
  ) {
    if (scene.from != null && scene.to != null && projection.metric != null) {
      final metric = projection.metric!;
      canvas.drawPath(
        projection.route!,
        Paint()
          ..color = theme.routeBase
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
          ..color = theme.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8
          ..strokeCap = StrokeCap.round,
      );
      _pin(
        canvas,
        theme,
        projection.project(scene.from!),
        10,
        theme.textPrimary,
      );
      _pin(canvas, theme, projection.project(scene.to!), 10, theme.accent);
      final position =
          metric.getTangentForOffset(distance)?.position ??
          projection.project(scene.from!);
      _transportMarker(canvas, theme, position, scene.transport!);
    } else if (scene.to != null) {
      _pin(canvas, theme, projection.project(scene.to!), 22, theme.accent);
    } else {
      final panel = RRect.fromRectAndRadius(
        Rect.fromCenter(center: _mapRect.center, width: 420, height: 118),
        const Radius.circular(24),
      );
      canvas.drawRRect(
        panel,
        Paint()..color = theme.backgroundDeep.withValues(alpha: .82),
      );
      _text(
        canvas,
        'Ubicación sin coordenadas',
        Offset(_mapRect.center.dx - 190, _mapRect.center.dy - 26),
        380,
        maxLines: 2,
        align: TextAlign.center,
        style: _bodyStyle(
          theme,
          size: 28,
          weight: FontWeight.w700,
          color: theme.textPrimary,
        ),
      );
    }
  }

  void _pin(
    Canvas canvas,
    WrappedVideoTheme theme,
    Offset center,
    double radius,
    Color color,
  ) {
    canvas.drawCircle(
      center,
      radius + 4,
      Paint()..color = theme.backgroundDeep.withValues(alpha: .7),
    );
    canvas.drawCircle(center, radius, Paint()..color = color);
  }

  void _transportMarker(
    Canvas canvas,
    WrappedVideoTheme theme,
    Offset center,
    Transport transport,
  ) {
    final icon = switch (transport) {
      Transport.car => Icons.directions_car_filled_rounded,
      Transport.plane => Icons.flight_rounded,
      Transport.boat => Icons.directions_boat_filled_rounded,
    };
    canvas.drawCircle(
      center.translate(0, 3),
      33,
      Paint()..color = Colors.black.withValues(alpha: .24),
    );
    canvas.drawCircle(center, 31, Paint()..color = theme.accent);
    _drawIcon(canvas, icon, center, 38, theme.backgroundDeep);
  }

  // -------------------------------------------------------------------------
  // Destination photos
  // -------------------------------------------------------------------------

  void _paintDestination(
    Canvas canvas,
    WrappedVideoTheme theme,
    JourneyMoment moment,
    double progress,
    _MomentResources? resources,
  ) {
    final trip = moment.trip!;
    final totalTrips = timeline.wrapped.trips.length;
    final ids = resources?.photoIds ?? const <String>[];
    final introSeconds =
        JourneyTimeline.destinationIntroDuration.inMilliseconds / 1000;
    final photoSeconds =
        JourneyTimeline.destinationPhotoDuration.inMilliseconds / 1000;
    final elapsedSeconds = progress * moment.duration.inMilliseconds / 1000;
    final w = width.toDouble();
    final h = height.toDouble();

    if (ids.isNotEmpty) {
      final slotIndex = ((elapsedSeconds - introSeconds) / photoSeconds)
          .floor()
          .clamp(0, ids.length - 1);
      final slotProgress =
          (((elapsedSeconds - introSeconds) / photoSeconds) - slotIndex).clamp(
            0.0,
            1.0,
          );

      ui.Image? imageAt(int slot) {
        final id = ids[slot % ids.length];
        return _imageFor(id, resources);
      }

      void drawPhoto(int slot, double slotProgressValue, double alpha) {
        final image = imageAt(slot);
        if (image == null) return;
        final global = (slot + slotProgressValue) / ids.length;
        final zoom = 1.05 + .07 * global;
        final panX = (slot.isEven ? 1 : -1) * 10 * (slotProgressValue - .5);
        _drawImageCover(
          canvas,
          image,
          Offset.zero & size,
          zoom: zoom,
          pan: Offset(panX, -6 * (slotProgressValue - .5)),
          alpha: alpha,
        );
      }

      const transitionFraction = .28;
      if (slotIndex > 0 && slotProgress < transitionFraction) {
        drawPhoto(slotIndex - 1, 1, 1);
        final blend = Curves.easeInOutCubic.transform(
          (slotProgress / transitionFraction).clamp(0.0, 1.0),
        );
        drawPhoto(slotIndex, slotProgress, blend);
      } else {
        drawPhoto(slotIndex, slotProgress, 1);
      }

      final top = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          theme.backgroundDeep.withValues(alpha: .74),
          theme.backgroundDeep.withValues(alpha: .18),
          theme.backgroundDeep.withValues(alpha: 0),
        ],
        stops: const [0, .62, 1],
      ).createShader(Rect.fromLTWH(0, 0, w, h * .27));
      canvas.drawRect(Rect.fromLTWH(0, 0, w, h * .27), Paint()..shader = top);
      final bottom = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          theme.backgroundDeep.withValues(alpha: 0),
          theme.backgroundDeep.withValues(alpha: .84),
          theme.backgroundDeep.withValues(alpha: .98),
        ],
        stops: const [0, .52, 1],
      ).createShader(Rect.fromLTWH(0, h * .42, w, h * .58));
      canvas.drawRect(
        Rect.fromLTWH(0, h * .42, w, h * .58),
        Paint()..shader = bottom,
      );

      _drawKicker(
        canvas,
        theme,
        'DESTINO ${moment.tripNumber} DE $totalTrips',
        _kickerOrigin,
      );
      _drawDestinationText(canvas, theme, trip, progress, reveal: true);
      _drawPhotoDots(
        canvas,
        theme,
        count: ids.length,
        active: slotIndex,
        transition: slotProgress,
      );
    } else {
      _paintDecorativeBackdrop(canvas, theme, progress);
      _drawKicker(
        canvas,
        theme,
        'DESTINO ${moment.tripNumber} DE $totalTrips',
        _kickerOrigin,
      );
      final pinCenter = Offset(w / 2, h * .42);
      final radius = math.min(w, h) * .14;
      canvas.drawCircle(
        pinCenter,
        radius,
        Paint()..color = theme.accent.withValues(alpha: .16),
      );
      canvas.drawCircle(
        pinCenter,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = theme.accent.withValues(alpha: .45),
      );
      _drawIcon(
        canvas,
        Icons.place_rounded,
        pinCenter,
        radius * .95,
        theme.accent,
      );
      _drawDestinationText(canvas, theme, trip, progress, reveal: false);
    }
  }

  void _drawDestinationText(
    Canvas canvas,
    WrappedVideoTheme theme,
    Trip trip,
    double progress, {
    required bool reveal,
  }) {
    final alpha = reveal
        ? Curves.easeOutCubic.transform(
            ((progress - .04) / .16).clamp(0.0, 1.0),
          )
        : 1.0;
    final slide = reveal ? (1 - alpha) * 18 : 0.0;
    final titleSize = switch (format.id) {
      'square' => 72.0,
      'landscape' => 58.0,
      _ => 64.0,
    };
    final textWidth = width.toDouble() - _pad * 2;
    final titlePainter = _layoutText(
      trip.destination,
      TextStyle(
        fontFamily: theme.displayFontFamily,
        fontFamilyFallback: [theme.bodyFontFamily],
        fontSize: titleSize,
        fontWeight: theme.titleWeight,
        color: theme.textPrimary.withValues(alpha: alpha),
        height: 1.04,
        letterSpacing: -1.2,
      ),
      textWidth,
      2,
    );
    final h = height.toDouble();
    final textBottomLimit = h - (format.id == 'landscape' ? 88 : 100);
    final titleBottom = textBottomLimit - 46;
    final titleTop = titleBottom - titlePainter.height + slide;
    final titleHeight = titlePainter.height;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(_pad + 2, titleTop - 26, 58 * alpha, 7),
        const Radius.circular(4),
      ),
      Paint()..color = theme.accent,
    );
    titlePainter.paint(canvas, Offset(_pad, titleTop));
    titlePainter.dispose();
    _text(
      canvas,
      formatTripDates(trip.startDate, trip.endDate),
      Offset(_pad, titleTop + titleHeight + 16),
      textWidth,
      maxLines: 2,
      style: _bodyStyle(
        theme,
        size: format.id == 'landscape' ? 23 : 25,
        weight: FontWeight.w600,
        color: theme.textSecondary.withValues(alpha: alpha),
      ),
    );
  }

  void _drawPhotoDots(
    Canvas canvas,
    WrappedVideoTheme theme, {
    required int count,
    required int active,
    required double transition,
  }) {
    if (count <= 1) return;
    const dotSize = 8.0;
    const spacing = 14.0;
    final totalWidth = count * dotSize + (count - 1) * spacing;
    var x = (width - totalWidth) / 2;
    final y = height.toDouble() - (format.id == 'landscape' ? 38 : 64);
    for (var i = 0; i < count; i++) {
      final selected = i == active;
      final widthFactor = selected
          ? 1 + .6 * math.sin(transition * math.pi)
          : 1.0;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, dotSize * widthFactor, dotSize),
          const Radius.circular(4),
        ),
        Paint()
          ..color = i <= active
              ? theme.accent
              : theme.textSecondary.withValues(alpha: .45),
      );
      x += dotSize * widthFactor + spacing;
    }
  }
  // -------------------------------------------------------------------------
  // Stats
  // -------------------------------------------------------------------------

  void _paintStats(
    Canvas canvas,
    WrappedVideoTheme theme,
    JourneyMoment moment,
    double progress,
  ) {
    _paintGlowBackdrop(canvas, theme, progress);
    switch (format.id) {
      case 'landscape':
        _paintStatsLandscape(canvas, theme, progress);
      case 'square':
        _paintStatsSquare(canvas, theme, progress);
      default:
        _paintStatsVertical(canvas, theme, progress);
    }
  }

  void _drawStatsHeader(
    Canvas canvas,
    WrappedVideoTheme theme,
    double progress, {
    required Offset kickerOffset,
    required Offset titleOffset,
    required double titleSize,
    required Offset subtitleOffset,
    required double maxWidth,
    double subtitleSize = 23,
  }) {
    final year = timeline.wrapped.year;
    final reveal = Curves.easeOutCubic.transform(
      (progress / .18).clamp(0.0, 1.0),
    );
    _drawKicker(canvas, theme, 'TU AÑO EN VIAJES', kickerOffset, alpha: reveal);
    _text(
      canvas,
      '$year en cifras',
      titleOffset,
      maxWidth,
      maxLines: 1,
      style: TextStyle(
        fontFamily: theme.displayFontFamily,
        fontFamilyFallback: [theme.bodyFontFamily],
        fontSize: titleSize,
        fontWeight: theme.titleWeight,
        color: theme.textPrimary.withValues(alpha: reveal),
        height: 1.08,
        letterSpacing: -1,
      ),
    );
    _text(
      canvas,
      'Todo lo que has recorrido este año',
      subtitleOffset,
      maxWidth,
      style: _bodyStyle(
        theme,
        size: subtitleSize,
        weight: FontWeight.w500,
        color: theme.textSecondary.withValues(alpha: reveal),
      ),
    );
  }

  void _drawGlassCard(
    Canvas canvas,
    WrappedVideoTheme theme,
    Rect rect,
    double reveal, {
    double radius = 34,
  }) {
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas.drawRRect(
      rrect,
      Paint()..color = theme.textPrimary.withValues(alpha: .08 * reveal),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = theme.textPrimary.withValues(alpha: .16 * reveal),
    );
  }

  void _paintStatsVertical(
    Canvas canvas,
    WrappedVideoTheme theme,
    double progress,
  ) {
    final w = width.toDouble();
    _drawStatsHeader(
      canvas,
      theme,
      progress,
      kickerOffset: const Offset(36, 64),
      titleOffset: const Offset(36, 122),
      titleSize: 56,
      subtitleOffset: const Offset(36, 196),
      maxWidth: w - 72,
    );
    final counterReveal = Curves.easeOutCubic.transform(
      ((progress - .08) / .55).clamp(0.0, 1.0),
    );
    final hero = const Rect.fromLTWH(36, 270, 648, 296);
    _drawGlassCard(canvas, theme, hero, 1, radius: 36);
    _text(
      canvas,
      'KILÓMETROS RECORRIDOS',
      const Offset(64, 300),
      520,
      style: _bodyStyle(
        theme,
        size: 19,
        weight: FontWeight.w800,
        color: theme.accent,
        letterSpacing: 1.6,
      ),
    );
    _drawCounter(
      canvas,
      theme,
      stats.kilometers,
      counterReveal,
      const Offset(60, 348),
      520,
      104,
    );
    _text(
      canvas,
      'km',
      const Offset(64, 492),
      400,
      style: _bodyStyle(
        theme,
        size: 25,
        weight: FontWeight.w700,
        color: theme.textSecondary,
      ),
    );
    _drawStatsIcon(
      canvas,
      theme,
      Icons.route_rounded,
      const Offset(620, 342),
      42,
      counterReveal,
    );

    final cards = _statCards();
    const gap = 16.0;
    final cardWidth = (648 - gap * 2) / 3;
    for (var i = 0; i < cards.length; i++) {
      final reveal = Curves.easeOutCubic.transform(
        ((progress - .24 - i * .06) / .42).clamp(0.0, 1.0),
      );
      final rect = Rect.fromLTWH(
        36 + i * (cardWidth + gap),
        598 + (1 - reveal) * 20,
        cardWidth,
        252,
      );
      _drawGlassCard(canvas, theme, rect, reveal, radius: 32);
      _drawIcon(
        canvas,
        cards[i].icon,
        Offset(rect.left + 40, rect.top + 42),
        26,
        theme.accent.withValues(alpha: reveal),
      );
      _drawCounter(
        canvas,
        theme,
        cards[i].value,
        reveal,
        Offset(rect.left + 22, rect.top + 78),
        cardWidth - 44,
        58,
      );
      _text(
        canvas,
        cards[i].label,
        Offset(rect.left + 22, rect.top + 168),
        cardWidth - 44,
        maxLines: 2,
        style: _bodyStyle(
          theme,
          size: 20,
          weight: FontWeight.w600,
          color: theme.textSecondary.withValues(alpha: reveal),
          height: 1.2,
        ),
      );
    }

    final footerReveal = Curves.easeOutCubic.transform(
      ((progress - .44) / .3).clamp(0.0, 1.0),
    );
    final dividerY = 934.0;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w / 2 - 90 * footerReveal, dividerY, 180, 3),
        const Radius.circular(2),
      ),
      Paint()..color = theme.accent.withValues(alpha: .55 * footerReveal),
    );
    _drawStatsClosing(
      canvas,
      theme,
      footerReveal,
      titleY: 976,
      subtitleY: 1044,
      titleSize: 46,
      width: w,
    );
    _drawFooterPill(
      canvas,
      theme,
      footerReveal,
      Offset(w / 2 - 166, 1136),
      width: 332,
      height: 46,
      fontSize: 18,
    );
  }

  void _paintStatsSquare(
    Canvas canvas,
    WrappedVideoTheme theme,
    double progress,
  ) {
    final w = width.toDouble();
    _drawStatsHeader(
      canvas,
      theme,
      progress,
      kickerOffset: const Offset(48, 44),
      titleOffset: const Offset(48, 100),
      titleSize: 54,
      subtitleOffset: const Offset(48, 168),
      maxWidth: w - 96,
      subtitleSize: 22,
    );
    final counterReveal = Curves.easeOutCubic.transform(
      ((progress - .08) / .55).clamp(0.0, 1.0),
    );
    final hero = const Rect.fromLTWH(48, 216, 984, 252);
    _drawGlassCard(canvas, theme, hero, 1, radius: 34);
    _text(
      canvas,
      'KILÓMETROS RECORRIDOS',
      const Offset(76, 240),
      760,
      style: _bodyStyle(
        theme,
        size: 18,
        weight: FontWeight.w800,
        color: theme.accent,
        letterSpacing: 1.5,
      ),
    );
    _drawCounter(
      canvas,
      theme,
      stats.kilometers,
      counterReveal,
      const Offset(72, 282),
      760,
      96,
    );
    _text(
      canvas,
      'km',
      const Offset(76, 408),
      400,
      style: _bodyStyle(
        theme,
        size: 24,
        weight: FontWeight.w700,
        color: theme.textSecondary,
      ),
    );
    _drawStatsIcon(
      canvas,
      theme,
      Icons.route_rounded,
      const Offset(956, 284),
      40,
      counterReveal,
    );

    final cards = _statCards();
    const gap = 16.0;
    final cardWidth = (984 - gap * 2) / 3;
    for (var i = 0; i < cards.length; i++) {
      final reveal = Curves.easeOutCubic.transform(
        ((progress - .24 - i * .06) / .42).clamp(0.0, 1.0),
      );
      final rect = Rect.fromLTWH(
        48 + i * (cardWidth + gap),
        492 + (1 - reveal) * 20,
        cardWidth,
        230,
      );
      _drawGlassCard(canvas, theme, rect, reveal, radius: 30);
      _drawIcon(
        canvas,
        cards[i].icon,
        Offset(rect.left + 40, rect.top + 42),
        26,
        theme.accent.withValues(alpha: reveal),
      );
      _drawCounter(
        canvas,
        theme,
        cards[i].value,
        reveal,
        Offset(rect.left + 22, rect.top + 78),
        cardWidth - 44,
        62,
      );
      _text(
        canvas,
        cards[i].label,
        Offset(rect.left + 22, rect.top + 164),
        cardWidth - 44,
        maxLines: 2,
        style: _bodyStyle(
          theme,
          size: 20,
          weight: FontWeight.w600,
          color: theme.textSecondary.withValues(alpha: reveal),
          height: 1.2,
        ),
      );
    }

    final footerReveal = Curves.easeOutCubic.transform(
      ((progress - .44) / .3).clamp(0.0, 1.0),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w / 2 - 90 * footerReveal, 768, 180, 3),
        const Radius.circular(2),
      ),
      Paint()..color = theme.accent.withValues(alpha: .55 * footerReveal),
    );
    _drawStatsClosing(
      canvas,
      theme,
      footerReveal,
      titleY: 798,
      subtitleY: 862,
      titleSize: 44,
      width: w,
    );
    _drawFooterPill(
      canvas,
      theme,
      footerReveal,
      Offset(w / 2 - 160, 930),
      width: 320,
      height: 46,
      fontSize: 17,
    );
  }

  void _paintStatsLandscape(
    Canvas canvas,
    WrappedVideoTheme theme,
    double progress,
  ) {
    _drawStatsHeader(
      canvas,
      theme,
      progress,
      kickerOffset: const Offset(44, 30),
      titleOffset: const Offset(44, 78),
      titleSize: 48,
      subtitleOffset: const Offset(44, 140),
      maxWidth: 900,
      subtitleSize: 21,
    );
    final counterReveal = Curves.easeOutCubic.transform(
      ((progress - .08) / .55).clamp(0.0, 1.0),
    );
    final hero = const Rect.fromLTWH(44, 190, 560, 466);
    _drawGlassCard(canvas, theme, hero, 1, radius: 34);
    _text(
      canvas,
      'KILÓMETROS RECORRIDOS',
      const Offset(70, 218),
      420,
      style: _bodyStyle(
        theme,
        size: 17,
        weight: FontWeight.w800,
        color: theme.accent,
        letterSpacing: 1.4,
      ),
    );
    _drawCounter(
      canvas,
      theme,
      stats.kilometers,
      counterReveal,
      const Offset(66, 266),
      440,
      104,
    );
    _text(
      canvas,
      'km',
      const Offset(70, 418),
      300,
      style: _bodyStyle(
        theme,
        size: 24,
        weight: FontWeight.w700,
        color: theme.textSecondary,
      ),
    );
    _drawStatsIcon(
      canvas,
      theme,
      Icons.route_rounded,
      const Offset(540, 254),
      38,
      counterReveal,
    );

    final cards = _statCards();
    const left = 628.0;
    const cardWidth = 608.0;
    const cardHeight = 142.0;
    const gap = 20.0;
    for (var i = 0; i < cards.length; i++) {
      final reveal = Curves.easeOutCubic.transform(
        ((progress - .24 - i * .06) / .42).clamp(0.0, 1.0),
      );
      final rect = Rect.fromLTWH(
        left,
        190 + i * (cardHeight + gap) + (1 - reveal) * 14,
        cardWidth,
        cardHeight,
      );
      _drawGlassCard(canvas, theme, rect, reveal, radius: 28);
      _drawIcon(
        canvas,
        cards[i].icon,
        Offset(rect.left + 52, rect.center.dy),
        30,
        theme.accent.withValues(alpha: reveal),
      );
      _drawCounter(
        canvas,
        theme,
        cards[i].value,
        reveal,
        Offset(rect.left + 98, rect.top + 18),
        280,
        52,
      );
      _text(
        canvas,
        cards[i].label,
        Offset(rect.left + 98, rect.top + 82),
        300,
        maxLines: 2,
        style: _bodyStyle(
          theme,
          size: 20,
          weight: FontWeight.w600,
          color: theme.textSecondary.withValues(alpha: reveal),
          height: 1.2,
        ),
      );
    }

    final footerReveal = Curves.easeOutCubic.transform(
      ((progress - .44) / .3).clamp(0.0, 1.0),
    );
    _drawFooterPill(
      canvas,
      theme,
      footerReveal,
      const Offset(640 - 150, 672),
      width: 300,
      height: 34,
      fontSize: 14,
    );
  }

  List<_StatCard> _statCards() => [
    _StatCard(label: 'Viajes', value: stats.trips, icon: Icons.luggage_rounded),
    _StatCard(
      label: 'Destinos',
      value: stats.destinations,
      icon: Icons.place_rounded,
    ),
    _StatCard(
      label: 'Días de viaje',
      value: stats.days,
      icon: Icons.calendar_month_rounded,
    ),
  ];

  void _drawCounter(
    Canvas canvas,
    WrappedVideoTheme theme,
    int value,
    double reveal,
    Offset offset,
    double maxWidth,
    double fontSize,
  ) {
    final animated = (value * reveal).round();
    _text(
      canvas,
      WrappedStats.formatNumber(animated),
      offset,
      maxWidth,
      style: TextStyle(
        fontFamily: theme.displayFontFamily,
        fontFamilyFallback: [theme.bodyFontFamily],
        fontSize: fontSize,
        fontWeight: FontWeight.w800,
        color: theme.textPrimary.withValues(alpha: reveal),
        height: 1.04,
        letterSpacing: -1.6,
      ),
    );
  }

  void _drawStatsIcon(
    Canvas canvas,
    WrappedVideoTheme theme,
    IconData icon,
    Offset center,
    double radius,
    double alpha,
  ) {
    canvas.drawCircle(
      center,
      radius,
      Paint()..color = theme.accent.withValues(alpha: .18 * alpha),
    );
    _drawIcon(
      canvas,
      icon,
      center,
      radius,
      theme.accent.withValues(alpha: alpha),
    );
  }

  void _drawStatsClosing(
    Canvas canvas,
    WrappedVideoTheme theme,
    double reveal, {
    required double titleY,
    required double subtitleY,
    required double titleSize,
    required double width,
  }) {
    _text(
      canvas,
      'Tu año, en viajes',
      Offset(36, titleY),
      width - 72,
      align: TextAlign.center,
      style: TextStyle(
        fontFamily: theme.displayFontFamily,
        fontFamilyFallback: [theme.bodyFontFamily],
        fontSize: titleSize,
        fontWeight: theme.titleWeight,
        color: theme.textPrimary.withValues(alpha: reveal),
        height: 1.1,
        letterSpacing: -.6,
      ),
    );
    _text(
      canvas,
      'Cada viaje cuenta. Esto es solo el principio.',
      Offset(36, subtitleY),
      width - 72,
      maxLines: 2,
      align: TextAlign.center,
      style: _bodyStyle(
        theme,
        size: 22,
        weight: FontWeight.w500,
        color: theme.textSecondary.withValues(alpha: reveal),
      ),
    );
  }

  void _drawFooterPill(
    Canvas canvas,
    WrappedVideoTheme theme,
    double reveal,
    Offset offset, {
    required double width,
    required double height,
    required double fontSize,
  }) {
    _drawPill(
      canvas,
      'TRIPPLY WRAPPED ${timeline.wrapped.year}',
      offset,
      width: width,
      height: height,
      fill: theme.textPrimary.withValues(alpha: .07 * reveal),
      border: theme.textPrimary.withValues(alpha: .18 * reveal),
      style: _bodyStyle(
        theme,
        size: fontSize,
        weight: FontWeight.w800,
        color: theme.textSecondary.withValues(alpha: reveal),
        letterSpacing: 1.6,
      ),
    );
  }

  void _paintGlowBackdrop(
    Canvas canvas,
    WrappedVideoTheme theme,
    double progress,
  ) {
    final w = width.toDouble();
    final h = height.toDouble();
    final unit = math.min(w, h);
    final drift = progress * 14;
    canvas.drawCircle(
      Offset(w - w * .08 + drift * .3, h * .1 - drift * .2),
      unit * .38,
      Paint()..color = theme.accent.withValues(alpha: .13),
    );
    canvas.drawCircle(
      Offset(w * .06 - drift * .2, h * .9 + drift * .2),
      unit * .35,
      Paint()..color = theme.accentSoft.withValues(alpha: .1),
    );
  }
  // -------------------------------------------------------------------------
  // Shared painting helpers
  // -------------------------------------------------------------------------

  TextStyle _bodyStyle(
    WrappedVideoTheme theme, {
    required double size,
    FontWeight weight = FontWeight.w500,
    Color? color,
    double? letterSpacing,
    double? height,
  }) => TextStyle(
    fontFamily: theme.bodyFontFamily,
    fontSize: size,
    fontWeight: weight,
    color: color ?? theme.textPrimary,
    letterSpacing: letterSpacing,
    height: height ?? 1.15,
  );

  TextPainter _layoutText(
    String text,
    TextStyle style,
    double maxWidth,
    int maxLines, {
    TextAlign align = TextAlign.left,
  }) {
    final painter =
        TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: TextDirection.ltr,
          textAlign: align,
          maxLines: maxLines,
          ellipsis: '…',
        )..layout(
          minWidth: align == TextAlign.center ? maxWidth : 0,
          maxWidth: maxWidth,
        );
    return painter;
  }

  void _text(
    Canvas canvas,
    String text,
    Offset offset,
    double maxWidth, {
    required TextStyle style,
    int maxLines = 1,
    TextAlign align = TextAlign.left,
  }) {
    final painter = _layoutText(text, style, maxWidth, maxLines, align: align);
    painter.paint(canvas, offset);
    painter.dispose();
  }

  void _drawKicker(
    Canvas canvas,
    WrappedVideoTheme theme,
    String text,
    Offset offset, {
    double alpha = 1,
  }) {
    final style = _bodyStyle(
      theme,
      size: 18,
      weight: FontWeight.w800,
      color: theme.accent.withValues(alpha: alpha),
      letterSpacing: 2.2,
    );
    final painter = _layoutText(text, style, 500, 1);
    final padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 9);
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        offset.dx,
        offset.dy,
        painter.width + padding.horizontal,
        painter.height + padding.vertical,
      ),
      const Radius.circular(18),
    );
    canvas.drawRRect(
      rect,
      Paint()..color = theme.accent.withValues(alpha: .14 * alpha),
    );
    canvas.drawRRect(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = theme.accent.withValues(alpha: .45 * alpha),
    );
    painter.paint(
      canvas,
      Offset(offset.dx + padding.left, offset.dy + padding.top),
    );
    painter.dispose();
  }

  void _drawPill(
    Canvas canvas,
    String text,
    Offset offset, {
    required double width,
    required double height,
    required Color fill,
    required Color border,
    required TextStyle style,
  }) {
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(offset.dx, offset.dy, width, height),
      Radius.circular(height / 2),
    );
    canvas.drawRRect(rect, Paint()..color = fill);
    canvas.drawRRect(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = border,
    );
    final painter = _layoutText(
      text,
      style,
      width - 16,
      1,
      align: TextAlign.center,
    );
    painter.paint(
      canvas,
      Offset(
        offset.dx + (width - painter.width) / 2,
        offset.dy + (height - painter.height) / 2,
      ),
    );
    painter.dispose();
  }

  void _drawIcon(
    Canvas canvas,
    IconData icon,
    Offset center,
    double size,
    Color color,
  ) {
    final painter = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: size,
          color: color,
          height: 1,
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

  void _drawImageCover(
    Canvas canvas,
    ui.Image image,
    Rect dest, {
    required double zoom,
    required Offset pan,
    double alpha = 1,
  }) {
    final source = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    final fitted = applyBoxFit(BoxFit.cover, source.size, dest.size);
    final src = Alignment.center.inscribe(fitted.source, source);
    final needsLayer = alpha < 0.999;
    canvas.save();
    if (needsLayer) {
      canvas.saveLayer(
        dest,
        Paint()..color = Colors.white.withValues(alpha: alpha),
      );
    }
    canvas.clipRect(dest);
    canvas.translate(dest.center.dx + pan.dx, dest.center.dy + pan.dy);
    canvas.scale(zoom);
    canvas.translate(-dest.center.dx, -dest.center.dy);
    canvas.drawImageRect(
      image,
      src,
      dest,
      Paint()..filterQuality = FilterQuality.medium,
    );
    if (needsLayer) {
      canvas.restore();
    }
    canvas.restore();
  }

  String _plural(int count, String singular, String plural) =>
      '$count ${count == 1 ? singular : plural}';

  void dispose() {
    _disposed = true;
    _generation++;
    for (final resources in _resources.values) {
      resources.dispose();
    }
    _resources.clear();
    _pending.clear();
    for (final image in _preloadedPhotos.values) {
      image.dispose();
    }
    _preloadedPhotos.clear();
    _maps.clear();
    _revision++;
  }
}

class _StatCard {
  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final int value;
  final IconData icon;
}

/// Formats a date range in Spanish, e.g. `12 – 18 ago 2026`.
String formatTripDates(DateTime start, DateTime end) {
  const months = [
    'ene',
    'feb',
    'mar',
    'abr',
    'may',
    'jun',
    'jul',
    'ago',
    'sep',
    'oct',
    'nov',
    'dic',
  ];
  final s = DateTime(start.year, start.month, start.day);
  final e = DateTime(end.year, end.month, end.day);
  if (e.isBefore(s)) return _singleDate(s, months);
  if (s == e) return _singleDate(s, months);
  if (s.year == e.year && s.month == e.month) {
    return '${s.day} – ${e.day} ${months[e.month - 1]} ${e.year}';
  }
  if (s.year == e.year) {
    return '${s.day} ${months[s.month - 1]} – ${e.day} ${months[e.month - 1]} ${e.year}';
  }
  return '${_singleDate(s, months)} – ${_singleDate(e, months)}';
}

String _singleDate(DateTime date, List<String> months) =>
    '${date.day} ${months[date.month - 1]} ${date.year}';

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

class JourneyPainter extends CustomPainter {
  const JourneyPainter(this.renderer, this.progress, {this.revision = 0});

  final JourneyRenderer renderer;
  final double progress;
  final int revision;

  @override
  void paint(Canvas canvas, Size size) =>
      renderer.paint(canvas, size, progress);

  @override
  bool shouldRepaint(covariant JourneyPainter oldDelegate) =>
      oldDelegate.renderer != renderer ||
      oldDelegate.progress != progress ||
      oldDelegate.revision != revision;
}
