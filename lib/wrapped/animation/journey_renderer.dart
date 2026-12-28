import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../trips/trip.dart';
import '../../trips/trip_transport_icon.dart';
import '../video/wrapped_stats.dart';
import '../video/wrapped_video_format.dart';
import '../video/wrapped_video_options.dart';
import '../video/wrapped_video_style.dart';
import '../video/wrapped_video_theme.dart';
import 'app_icon_loader.dart';
import 'journey_overview.dart';
import 'journey_timeline.dart';
import 'journey_track.dart' show JourneyCamera;
import 'journey_vehicle.dart';
import 'globe_surface.dart';
import 'video_photo_loader.dart';
import 'world_map.dart';
import '../../l10n/tripply_strings.dart';

class _MomentResources {
  _MomentResources({
    required this.photoIds,
    required this.photos,
    this.avatar,
    this.clipFrames = const [],
  });

  final List<String> photoIds;

  /// Images loaded by the renderer (owned and disposed with the resources).
  final Map<String, ui.Image> photos;
  final ui.Image? avatar;
  final List<ui.Image> clipFrames;
  ui.Image? exitFrame;
  ui.Image? arrivalMap;

  void dispose() {
    exitFrame?.dispose();
    arrivalMap?.dispose();
    avatar?.dispose();
    for (final image in clipFrames) {
      image.dispose();
    }
    for (final image in photos.values) {
      image.dispose();
    }
  }
}

/// Paints the Wrapped video. Preview and exported MP4 share this renderer.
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

  static const sceneTransitionDuration = Duration(milliseconds: 480);
  static const _monthNames = [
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

  final JourneyTimeline timeline;
  final WorldMap map;
  GlobeSurface? _globeSurface;
  late final _overview = JourneyOverview(timeline);
  ui.Image? _overviewImage;
  ui.Shader? _backgroundShader;
  ui.Shader? _vignetteShader;
  Future<void>? _iconLoad;
  ui.Image? _appIcon;
  TextPainter? _watermark;
  TextPainter? _interiorWatermark;
  final Map<String, ui.Image> _preloadedPhotos;
  final VideoPhotoLoader _photoLoader;
  final Map<int, _MomentResources> _resources = {};
  final Map<int, Future<void>> _pending = {};
  late final WrappedStats _stats = WrappedStats.fromWrapped(timeline.wrapped);
  late final WrappedFunFacts _funFacts = WrappedFunFacts.fromWrapped(
    timeline.wrapped,
  );
  WrappedVideoOptions _options;
  bool _disposed = false;
  int _generation = 0;
  int _revision = 0;

  WrappedVideoOptions get options => _options;
  WrappedVideoTheme get theme => _options.theme;
  WrappedVideoFormat get format => _options.format;
  WrappedVideoStyle get style => _options.style;
  WrappedVideoMapStyle get mapStyle => _options.mapStyle;
  WrappedStats get stats => _stats;
  WrappedFunFacts get funFacts => _funFacts;

  int get width => format.width;
  int get height => format.height;
  Size get size => Size(width.toDouble(), height.toDouble());

  double get _pad => switch (format.id) {
    'square' => 48,
    'landscape' => 44,
    _ => 36,
  };

  Rect get _mapRect => switch (format.id) {
    'square' => const Rect.fromLTWH(48, 210, 984, 500),
    'landscape' => const Rect.fromLTWH(36, 138, 720, 530),
    _ => const Rect.fromLTWH(28, 218, 664, 760),
  };

  Rect get _routeInfoRect => switch (format.id) {
    'square' => const Rect.fromLTWH(48, 734, 984, 258),
    'landscape' => const Rect.fromLTWH(786, 150, 458, 518),
    _ => const Rect.fromLTWH(28, 1004, 664, 224),
  };

  Offset get _kickerOrigin => Offset(_pad, switch (format.id) {
    'vertical' => 64,
    'square' => 44,
    _ => 30,
  });

  /// Changes whenever the painted output may have changed without playback
  /// advancing (theme, title, cover photo or async resources loaded).
  int get revision => _revision;

  bool _showWatermark = true;
  bool get showWatermark => _showWatermark;

  set showWatermark(bool visible) {
    if (_showWatermark == visible) return;
    _showWatermark = visible;
    _clearSceneImages();
    _revision++;
  }

  void _clearSceneImages() {
    for (final resources in _resources.values) {
      resources.exitFrame?.dispose();
      resources.exitFrame = null;
      resources.arrivalMap?.dispose();
      resources.arrivalMap = null;
    }
  }

  void updateOptions(WrappedVideoOptions options) {
    if (options == _options) return;
    _clearSceneImages();
    if (options.formatId != _options.formatId ||
        options.mapStyleId != _options.mapStyleId ||
        options.themeId != _options.themeId) {
      _overviewImage?.dispose();
      _overviewImage = null;
      _backgroundShader?.dispose();
      _backgroundShader = null;
      _vignetteShader?.dispose();
      _vignetteShader = null;
    }
    final previousFormat = _options.formatId;
    final profileChanged = _options.profile != options.profile;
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
      _watermark?.dispose();
      _watermark = null;
      _generation++;
      _pending.clear();
      for (final resources in _resources.values) {
        resources.dispose();
      }
      _resources.clear();
    } else if (previousCover != nextCover || profileChanged) {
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

  /// Releases cached photos for moments that are no longer needed.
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

  Future<void> _prepareAppIcon() async {
    final icon = await loadAppIcon();
    if (_disposed) {
      icon?.dispose();
      return;
    }
    _appIcon = icon;
  }

  Future<ui.Image?> _loadAvatar() async {
    final profile = _options.profile;
    if (profile == null) return null;
    try {
      return await decodeVideoImage(profile.avatar);
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadMoment(int index) async {
    final generation = _generation;
    final iconLoad = _iconLoad ??= _prepareAppIcon();
    final moment = timeline.moments[index];
    final orderedIds = <String>[];
    final loaded = <String, ui.Image>{};
    final clipFrames = <ui.Image>[];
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
    } else if (moment.clip != null) {
      for (final bytes in moment.clip!.frames) {
        if (_disposed || generation != _generation) break;
        try {
          clipFrames.add(await decodeVideoImage(bytes));
        } catch (_) {
          // A damaged frame should not prevent the rest of the video playing.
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
    await iconLoad;
    final avatar = moment.kind == JourneyMomentKind.cover
        ? await _loadAvatar()
        : null;
    if (_disposed || generation != _generation) {
      avatar?.dispose();
      for (final image in clipFrames) {
        image.dispose();
      }
      for (final image in loaded.values) {
        image.dispose();
      }
      return;
    }
    _resources[index]?.dispose();
    _resources[index] = _MomentResources(
      photoIds: List.unmodifiable(orderedIds),
      photos: loaded,
      avatar: avatar,
      clipFrames: clipFrames,
    );
    _revision++;
  }

  ui.Image? _imageFor(String id, _MomentResources? resources) =>
      resources?.photos[id] ?? _preloadedPhotos[id];

  ui.Image? _coverImage(_MomentResources? resources) {
    final resourceIds = resources?.photoIds ?? const <String>[];
    for (final id in resourceIds) {
      final image = _imageFor(id, resources);
      if (image != null) return image;
    }
    return null;
  }

  List<ui.Image> _destinationImages(
    _MomentResources? resources,
    JourneyMoment moment,
  ) {
    final ids = resources?.photoIds ?? const <String>[];
    final images = <ui.Image>[];
    for (final id in ids) {
      final image = _imageFor(id, resources);
      if (image != null) images.add(image);
    }
    if (images.isEmpty) {
      for (final id in moment.photoIds) {
        final image = _preloadedPhotos[id];
        if (image != null) images.add(image);
      }
    }
    return images;
  }

  // -------------------------------------------------------------------------
  // Frame orchestration
  // -------------------------------------------------------------------------

  void paint(Canvas canvas, Size target, double time) {
    final normalized = time.clamp(0.0, 1.0);
    final frame = timeline.at(normalized);
    final theme = _options.theme;
    canvas.save();
    canvas.scale(target.width / width, target.height / height);
    final elapsedUs = (frame.moment.duration.inMicroseconds * frame.progress)
        .round();
    final transitionUs = sceneTransitionDuration.inMicroseconds;
    if (frame.index > 0 && elapsedUs < transitionUs) {
      final raw = (elapsedUs / transitionUs).clamp(0.0, 1.0);
      final blend = Curves.easeInOutCubic.transform(raw);
      final previous = timeline.moments[frame.index - 1];
      final resources = _resources[frame.index - 1];
      _paintScaled(canvas, 1.0 + .03 * blend, () {
        if (resources == null || target != size) {
          _paintMomentContent(canvas, theme, previous, 1, resources);
          return;
        }
        // Only the zoom changes during the outgoing half of a transition.
        final image = resources.exitFrame ??= _rasterize(size, (layer) {
          _paintMomentContent(layer, theme, previous, 1, resources);
        });
        canvas.drawImage(
          image,
          Offset.zero,
          Paint()..filterQuality = FilterQuality.low,
        );
      });
      canvas.saveLayer(
        Offset.zero & size,
        Paint()..color = Colors.white.withValues(alpha: blend),
      );
      _paintScaled(
        canvas,
        1.075 - .075 * blend,
        () => _paintMomentContent(
          canvas,
          theme,
          frame.moment,
          frame.progress,
          _resources[frame.index],
        ),
      );
      canvas.restore();
    } else {
      _paintMomentContent(
        canvas,
        theme,
        frame.moment,
        frame.progress,
        _resources[frame.index],
      );
    }
    _paintVignetteAndGrain(canvas, normalized);
    _paintStoryProgress(canvas, theme, normalized);
    if (showWatermark) _paintWatermark(canvas, theme, normalized);
    canvas.restore();
  }

  ui.Image _rasterize(Size bounds, void Function(Canvas) draw) {
    final recorder = ui.PictureRecorder();
    draw(Canvas(recorder));
    final picture = recorder.endRecording();
    try {
      return picture.toImageSync(bounds.width.ceil(), bounds.height.ceil());
    } finally {
      picture.dispose();
    }
  }

  void _paintScaled(Canvas canvas, double scale, VoidCallback paint) {
    if ((scale - 1).abs() < .0001) {
      paint();
      return;
    }
    canvas.save();
    canvas.translate(width / 2, height / 2);
    canvas.scale(scale);
    canvas.translate(-width / 2, -height / 2);
    paint();
    canvas.restore();
  }

  void _paintMomentContent(
    Canvas canvas,
    WrappedVideoTheme theme,
    JourneyMoment moment,
    double progress,
    _MomentResources? resources,
  ) {
    _paintBackground(canvas, theme);
    switch (moment.kind) {
      case JourneyMomentKind.cover:
        _paintCover(canvas, theme, moment, progress, resources);
      case JourneyMomentKind.timeline:
        _paintYearTimeline(canvas, theme, moment, progress);
      case JourneyMomentKind.route:
        _paintRoute(canvas, theme, moment, progress);
      case JourneyMomentKind.destination:
        _paintDestination(canvas, theme, moment, progress, resources);
      case JourneyMomentKind.clip:
        _paintClip(canvas, theme, moment, progress, resources);
      case JourneyMomentKind.stats:
        _paintStats(canvas, theme, moment, progress);
    }
  }

  void _paintBackground(Canvas canvas, WrappedVideoTheme theme) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = _backgroundShader ??= theme.backgroundGradient.createShader(
          rect,
        ),
    );
  }

  void _paintAmbient(
    Canvas canvas,
    WrappedVideoTheme theme,
    Color accent,
    double progress, {
    double intensity = 1,
  }) {
    final w = width.toDouble();
    final h = height.toDouble();
    final unit = math.min(w, h);
    final drift = progress * 18;
    canvas.drawCircle(
      Offset(w - w * .05 + drift * .3, h * .08 - drift * .2),
      unit * .42,
      Paint()..color = accent.withValues(alpha: .14 * intensity),
    );
    canvas.drawCircle(
      Offset(w * .04 - drift * .2, h * .92 + drift * .15),
      unit * .38,
      Paint()..color = theme.accentSoft.withValues(alpha: .10 * intensity),
    );
  }

  Color _accentFor(int tripNumber, WrappedVideoTheme theme) {
    final palette = <Color>[
      theme.accent,
      const Color(0xFF2FB8B0),
      const Color(0xFFE7B33C),
      const Color(0xFF9B7BE6),
      const Color(0xFFE8627A),
      const Color(0xFF6FA8DC),
    ];
    return palette[(tripNumber - 1).clamp(0, palette.length - 1)];
  }

  // -------------------------------------------------------------------------
  // Cover hook
  // -------------------------------------------------------------------------

  void _paintCover(
    Canvas canvas,
    WrappedVideoTheme theme,
    JourneyMoment moment,
    double progress,
    _MomentResources? resources,
  ) {
    final w = width.toDouble();
    final h = height.toDouble();
    final accent = theme.accent;
    final image = _coverImage(resources);
    if (image != null) {
      final zoom = 1.06 + .07 * progress;
      final pan = Offset((progress - .5) * 12, (progress - .5) * -8);
      _drawPhotoCover(canvas, image, Offset.zero & size, zoom: zoom, pan: pan);
      final topGradient = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          theme.backgroundDeep.withValues(alpha: .58),
          theme.backgroundDeep.withValues(alpha: .08),
          theme.backgroundDeep.withValues(alpha: 0),
        ],
        stops: const [0, .32, 1],
      ).createShader(Rect.fromLTWH(0, 0, w, h * .4));
      canvas.drawRect(
        Rect.fromLTWH(0, 0, w, h * .4),
        Paint()..shader = topGradient,
      );
      final bottomGradient = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          theme.backgroundDeep.withValues(alpha: 0),
          theme.backgroundDeep.withValues(alpha: .72),
          theme.backgroundDeep.withValues(alpha: .94),
        ],
        stops: const [0, .46, 1],
      ).createShader(Rect.fromLTWH(0, h * .38, w, h * .62));
      canvas.drawRect(
        Rect.fromLTWH(0, h * .38, w, h * .62),
        Paint()..shader = bottomGradient,
      );
    } else {
      _paintAmbient(canvas, theme, accent, progress);
      _paintFallbackPattern(canvas, theme, accent, progress);
    }

    final entry = Curves.easeOutCubic.transform(
      (progress / .32).clamp(0.0, 1.0),
    );
    final kickerStyle = _bodyStyle(
      theme,
      size: format.id == 'landscape' ? 15 : 16,
      weight: FontWeight.w800,
      color: Colors.white.withValues(alpha: .88 * entry),
      letterSpacing: 2.4,
    );
    _text(
      canvas,
      '${showWatermark ? 'TRIPPLY ' : ''}WRAPPED · ${timeline.wrapped.year}',
      Offset(_pad, _kickerOrigin.dy),
      w - _pad * 2,
      style: kickerStyle.copyWith(shadows: _textShadows()),
      align: TextAlign.center,
    );

    final profile = _options.profile;
    if (profile != null) {
      _paintProfile(canvas, theme, profile.handle, resources?.avatar, entry);
    }

    final title = _options.titleOrDefault(timeline.wrapped.year);
    final titleSize = switch (format.id) {
      'landscape' => 78.0,
      'square' => 86.0,
      _ => 88.0,
    };
    final titleStyle = TextStyle(
      fontFamily: theme.displayFontFamily,
      fontFamilyFallback: [theme.bodyFontFamily],
      fontSize: titleSize,
      fontWeight: theme.titleWeight,
      color: Colors.white.withValues(alpha: entry),
      height: 1.02,
      letterSpacing: -2.4,
      shadows: _textShadows(blur: 22, alpha: .55),
    );
    final titlePainter = _layoutText(
      title,
      titleStyle,
      w - _pad * 2,
      2,
      align: TextAlign.center,
    );
    final titleHeight = titlePainter.height;
    final titleY = h * (format.id == 'landscape' ? .5 : .57) + (1 - entry) * 34;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(w / 2, titleY - 26),
          width: 64 * entry,
          height: 6,
        ),
        const Radius.circular(4),
      ),
      Paint()..color = accent,
    );
    titlePainter.paint(canvas, Offset(_pad, titleY));
    titlePainter.dispose();

    final tripCount = timeline.wrapped.trips.length;
    final photoCount = timeline.wrapped.photoCount;
    final subtitle =
        '$tripCount ${tripCount == 1 ? tr('viaje') : tr('viajes')} · $photoCount ${photoCount == 1 ? tr('foto') : tr('fotos')} · ${timeline.wrapped.year}';
    _text(
      canvas,
      subtitle,
      Offset(_pad, titleY + titleHeight + 18),
      w - _pad * 2,
      style: _bodyStyle(
        theme,
        size: format.id == 'landscape' ? 20 : 22,
        weight: FontWeight.w600,
        color: Colors.white.withValues(alpha: .9 * entry),
        letterSpacing: .2,
      ).copyWith(shadows: _textShadows(blur: 12, alpha: .45)),
      align: TextAlign.center,
    );
  }

  void _paintProfile(
    Canvas canvas,
    WrappedVideoTheme theme,
    String handle,
    ui.Image? avatar,
    double entry,
  ) {
    if (entry == 0) return;
    final diameter = format.id == 'square' ? 100.0 : 84.0;
    final maxWidth = width - 2 * _pad - diameter - 48;
    final style = _bodyStyle(
      theme,
      size: 30,
      weight: FontWeight.w800,
      color: Colors.white,
    );
    final label = _layoutText(handle, style, double.infinity, 1);
    if (label.width > maxWidth) {
      label.text = TextSpan(
        text: handle,
        style: style.copyWith(fontSize: 30 * maxWidth / label.width),
      );
      label.layout(maxWidth: maxWidth);
    }
    final pill = Rect.fromCenter(
      center: Offset(
        width / 2,
        height * (format.id == 'landscape' ? .27 : .33),
      ),
      width: label.width + diameter + 48,
      height: diameter + 12,
    );
    canvas.saveLayer(
      pill,
      Paint()..color = Colors.white.withValues(alpha: entry),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(pill, Radius.circular(pill.height / 2)),
      Paint()..color = const Color(0xB3000000),
    );
    final photo = Rect.fromLTWH(
      pill.left + 6,
      pill.top + 6,
      diameter,
      diameter,
    );
    canvas.save();
    canvas.clipPath(Path()..addOval(photo));
    if (avatar != null) {
      paintImage(canvas: canvas, rect: photo, image: avatar, fit: BoxFit.cover);
    } else {
      canvas.drawOval(photo, Paint()..color = theme.accent);
    }
    canvas.restore();
    label.paint(
      canvas,
      Offset(photo.right + 14, pill.center.dy - label.height / 2),
    );
    label.dispose();
    canvas.restore();
  }

  void _paintFallbackPattern(
    Canvas canvas,
    WrappedVideoTheme theme,
    Color accent,
    double progress,
  ) {
    final w = width.toDouble();
    final h = height.toDouble();
    final unit = math.min(w, h);
    final ringCenter = Offset(w * .18, h * .28);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..color = accent.withValues(alpha: .24);
    canvas.drawCircle(ringCenter, unit * .16, ring);
    canvas.drawCircle(ringCenter, unit * .09, ring);
    canvas.drawCircle(
      Offset(w * .82, h * .65),
      unit * .28,
      Paint()..color = accent.withValues(alpha: .10),
    );
    canvas.drawCircle(
      Offset(w * .22, h * .8),
      unit * .12,
      Paint()..color = theme.accentSoft.withValues(alpha: .14),
    );
    for (var i = 0; i < 9; i++) {
      final dx = w * (.12 + (i * .137) % .78);
      final dy = h * (.14 + (i * .213) % .72);
      canvas.drawCircle(
        Offset(dx, dy),
        2.2,
        Paint()..color = Colors.white.withValues(alpha: .16),
      );
    }
  }

  // -------------------------------------------------------------------------
  // Year timeline
  // -------------------------------------------------------------------------

  void _paintYearTimeline(
    Canvas canvas,
    WrappedVideoTheme theme,
    JourneyMoment moment,
    double progress,
  ) {
    final w = width.toDouble();
    final h = height.toDouble();
    _paintAmbient(canvas, theme, theme.accent, progress);
    final origin = _kickerOrigin;
    final kickerAlpha = Curves.easeOutCubic.transform(
      (progress / .16).clamp(0.0, 1.0),
    );
    _drawKicker(
      canvas,
      theme,
      tr('TU AÑO EN VIAJES'),
      origin,
      alpha: kickerAlpha,
    );
    final titleTop = origin.dy + 54;
    final entry = Curves.easeOutCubic.transform(
      ((progress - .04) / .2).clamp(0.0, 1.0),
    );
    final titleSize = switch (format.id) {
      'landscape' => 44.0,
      'square' => 48.0,
      _ => 50.0,
    };
    _text(
      canvas,
      tr('{0}, mes a mes', [timeline.wrapped.year]),
      Offset(_pad, titleTop + (1 - entry) * 20),
      w - _pad * 2,
      maxLines: 1,
      style: TextStyle(
        fontFamily: theme.displayFontFamily,
        fontFamilyFallback: [theme.bodyFontFamily],
        fontSize: titleSize,
        fontWeight: theme.titleWeight,
        color: theme.textPrimary.withValues(alpha: entry),
        height: 1.05,
        letterSpacing: -1.3,
      ),
    );
    final subtitleY = titleTop + titleSize * 1.25;
    final totalTrips = timeline.wrapped.trips.length;
    final totalPhotos = timeline.wrapped.photoCount;
    _text(
      canvas,
      '$totalTrips ${totalTrips == 1 ? tr('viaje') : tr('viajes')} · $totalPhotos ${totalPhotos == 1 ? tr('foto') : tr('fotos')}',
      Offset(_pad, subtitleY),
      w - _pad * 2,
      style: _bodyStyle(
        theme,
        size: format.id == 'landscape' ? 19 : 21,
        weight: FontWeight.w600,
        color: theme.textSecondary,
      ),
    );

    final barLeft = _pad + (format.id == 'landscape' ? 12 : 18);
    final barRight = w - barLeft;
    final barWidth = barRight - barLeft;
    final barY = switch (format.id) {
      'landscape' => h * .63,
      'square' => h * .57,
      _ => h * .58,
    };
    final barHeight = format.id == 'landscape' ? 10.0 : 12.0;
    final barRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(barLeft, barY, barWidth, barHeight),
      Radius.circular(barHeight / 2),
    );
    canvas.drawRRect(
      barRect,
      Paint()..color = theme.textPrimary.withValues(alpha: .14),
    );
    final fillT = Curves.easeInOutCubic.transform(
      ((progress - .12) / .66).clamp(0.0, 1.0),
    );
    if (fillT > 0) {
      final fillWidth = barWidth * fillT;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(barLeft, barY, fillWidth, barHeight),
          Radius.circular(barHeight / 2),
        ),
        Paint()
          ..shader = LinearGradient(
            colors: [theme.accentSoft, theme.accent],
          ).createShader(Rect.fromLTWH(barLeft, barY, barWidth, barHeight)),
      );
      canvas.drawCircle(
        Offset(barLeft + fillWidth, barY + barHeight / 2),
        barHeight * .8,
        Paint()..color = theme.accent.withValues(alpha: .35),
      );
    }

    final labelY = barY + barHeight + 16;
    for (var month = 0; month < 12; month++) {
      final fraction = month / 12;
      final x = barLeft + barWidth * fraction;
      final tickHeight =
          (labelY - barY - 4) * (month == 0 || month == 11 ? 1.0 : .55);
      canvas.drawLine(
        Offset(x, barY - tickHeight),
        Offset(x, barY - 2),
        Paint()
          ..strokeWidth = 1.3
          ..color = theme.textPrimary.withValues(
            alpha: fillT >= fraction ? .38 : .14,
          ),
      );
      final active = fillT >= fraction;
      _text(
        canvas,
        _monthNames[month],
        Offset(x - 26, labelY),
        52,
        align: TextAlign.center,
        style: _bodyStyle(
          theme,
          size: format.id == 'landscape' ? 15 : 17,
          weight: active ? FontWeight.w800 : FontWeight.w600,
          color: active
              ? theme.textPrimary
              : theme.textSecondary.withValues(alpha: .55),
        ),
      );
    }

    final trips = timeline.wrapped.trips;
    for (var index = 0; index < trips.length; index++) {
      final trip = trips[index];
      final accent = _accentFor(index + 1, theme);
      final fraction =
          ((trip.startDate.month - 1) + (trip.startDate.day - 1) / 30) / 12;
      final x = barLeft + barWidth * fraction.clamp(0.0, 1.0);
      final reveal = Curves.easeOutCubic.transform(
        ((progress - .24 - index * .09) / .28).clamp(0.0, 1.0),
      );
      if (reveal <= 0) continue;
      final markerY = barY + barHeight / 2;
      canvas.drawCircle(
        Offset(x, markerY),
        15 * reveal,
        Paint()..color = accent.withValues(alpha: .22),
      );
      canvas.drawCircle(
        Offset(x, markerY),
        6.5 * reveal,
        Paint()..color = accent,
      );
      final lift = index.isEven ? 74.0 : 112.0;
      final lineTop = markerY - lift * reveal;
      canvas.drawLine(
        Offset(x, markerY - 18),
        Offset(x, lineTop),
        Paint()
          ..strokeWidth = 1.6
          ..color = accent.withValues(alpha: .6 * reveal),
      );
      final label = trip.destination.trim().isEmpty
          ? tr('Destino')
          : trip.destination.trim();
      final style = _bodyStyle(
        theme,
        size: format.id == 'landscape' ? 16 : 18,
        weight: FontWeight.w800,
        color: theme.textPrimary.withValues(alpha: reveal),
      );
      final painter = _layoutText(label, style, 190, 1);
      final pillWidth = math.min(190.0, painter.width + 22);
      final pillHeight = painter.height + 14;
      final minX = _pad;
      final maxX = math.max(minX, w - _pad - pillWidth);
      final left = (x - pillWidth / 2).clamp(minX, maxX);
      final top = math.max(_pad + 20, lineTop - pillHeight - 8);
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(left, top, pillWidth, pillHeight),
        const Radius.circular(14),
      );
      canvas.drawRRect(
        rect,
        Paint()..color = theme.backgroundDeep.withValues(alpha: .82 * reveal),
      );
      canvas.drawRRect(
        rect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = accent.withValues(alpha: .7 * reveal),
      );
      painter.paint(canvas, Offset(left + 11, top + 7));
      painter.dispose();
    }

    final closing = Curves.easeOutCubic.transform(
      ((progress - .58) / .28).clamp(0.0, 1.0),
    );
    _text(
      canvas,
      tr('Enero — Diciembre'),
      Offset(_pad, h * .8),
      w - _pad * 2,
      align: TextAlign.center,
      style: TextStyle(
        fontFamily: theme.displayFontFamily,
        fontFamilyFallback: [theme.bodyFontFamily],
        fontSize: format.id == 'landscape' ? 30 : 36,
        fontWeight: theme.titleWeight,
        color: theme.textPrimary.withValues(alpha: closing),
        letterSpacing: -.6,
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Route / map
  // -------------------------------------------------------------------------

  void _paintRoute(
    Canvas canvas,
    WrappedVideoTheme theme,
    JourneyMoment moment,
    double progress,
  ) {
    final scene = moment.scene!;
    final accent = _accentFor(scene.tripNumber, theme);
    _paintAmbient(canvas, theme, accent, progress);
    final totalTrips = timeline.wrapped.trips.length;
    final origin = _kickerOrigin;
    final entry = Curves.easeOutCubic.transform(
      (progress / .22).clamp(0.0, 1.0),
    );
    _drawKicker(
      canvas,
      theme,
      tr('VIAJE {0} DE {1}', [scene.tripNumber, totalTrips]),
      origin,
      alpha: entry,
    );
    final titleTop = origin.dy + 50;
    final titleSize = switch (format.id) {
      'square' => 56.0,
      'landscape' => 42.0,
      _ => 50.0,
    };
    final titleWidth = format.id == 'landscape'
        ? 720.0
        : width.toDouble() - _pad * 2;
    final title = scene.stopLabel(moment.stopIndex);
    final titlePainter = _layoutText(
      title,
      TextStyle(
        fontFamily: theme.displayFontFamily,
        fontFamilyFallback: [theme.bodyFontFamily],
        fontSize: titleSize,
        fontWeight: theme.titleWeight,
        color: theme.textPrimary.withValues(alpha: entry),
        height: 1.06,
        letterSpacing: -.9,
      ),
      titleWidth,
      format.id == 'landscape' ? 1 : 2,
    );
    titlePainter.paint(canvas, Offset(_pad, titleTop + (1 - entry) * 18));
    titlePainter.dispose();

    final routeProgress = moment.routeProgress(vehicleProgress(progress));
    final view = moment.view;
    final transport = view.transport;
    final motion = transport == null || !scene.hasRoute
        ? VehicleMotion.still
        : VehicleMotion.forLeg(
            transport,
            progress,
            moment.duration,
            turn: view.flight == null ? view.track.turnAt(routeProgress) : 0,
          );
    if (view.flight != null) {
      _drawGlobeMap(
        canvas,
        _mapRect,
        view,
        routeProgress,
        accent,
        motion: motion,
      );
    } else {
      _drawFlatMap(
        canvas,
        _mapRect,
        view,
        routeProgress,
        accent,
        motion: motion,
      );
    }
    _drawRouteFooter(canvas, theme, moment, progress, accent);
  }

  JourneyCamera _cameraFor(JourneyMap view, Rect area, double progress) {
    final to = view.unavailable
        ? view.scene.path.stops[view.firstStop + 1]
        : view.scene.to;
    if (to == null) {
      return JourneyCamera(
        const GeoPoint(18, 0),
        math.min(area.width / 360, area.height / 150),
      );
    }
    final from = view.scene.from;
    if (from == null || view.unavailable) {
      final t = Curves.easeInOutCubic.transform(
        (progress / .7).clamp(0.0, 1.0),
      );
      final zoom = .88 + .12 * t;
      return JourneyCamera(to, math.min(area.width, area.height) / 11.5 * zoom);
    }
    final bounds = view.track.bounds;
    final scale =
        math.min(
          area.width / math.max(bounds.width, .6),
          area.height / math.max(bounds.height, .6),
        ) *
        1.15;
    return JourneyCamera.follow(view.track, progress, scale);
  }

  void _drawFlatMap(
    Canvas canvas,
    Rect area,
    JourneyMap view,
    double progress,
    Color accent, {
    bool attribution = true,
    VehicleMotion motion = VehicleMotion.still,
  }) {
    final palette = _options.mapStyle;
    final theme = _options.theme;
    final radius = RRect.fromRectAndRadius(area, const Radius.circular(32));
    canvas.save();
    canvas.clipRRect(radius);
    canvas.drawRect(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(palette.ocean, Colors.white, .06)!,
            palette.ocean,
            Color.lerp(palette.ocean, Colors.black, .28)!,
          ],
        ).createShader(area),
    );

    final scene = view.scene;
    final camera = _cameraFor(view, area, progress);
    final tilt = Matrix4.identity()
      ..setEntry(3, 2, .0011)
      ..rotateX(format.id == 'landscape' ? .26 : .34);
    canvas.save();
    canvas.translate(area.center.dx, area.center.dy);
    canvas.transform(tilt.storage);
    canvas.translate(-area.center.dx, -area.center.dy);

    // Graticule for depth.
    final visibleLon = area.width / camera.scale;
    final visibleLat = area.height / camera.scale;
    final gridPaint = Paint()
      ..color = palette.grid
      ..strokeWidth = 1;
    for (var lon = -180.0; lon <= 180; lon += 30) {
      final shifted = wrapLongitude(lon);
      if ((shifted - camera.center.longitude).abs() > visibleLon) continue;
      final x =
          area.center.dx +
          wrapLongitude(shifted - camera.center.longitude) * camera.scale;
      canvas.drawLine(
        Offset(x, area.top - 40),
        Offset(x, area.bottom + 40),
        gridPaint,
      );
    }
    for (var lat = -60.0; lat <= 60; lat += 30) {
      if ((lat - camera.center.latitude).abs() > visibleLat) continue;
      final y = area.center.dy + (camera.center.latitude - lat) * camera.scale;
      canvas.drawLine(
        Offset(area.left - 40, y),
        Offset(area.right + 40, y),
        gridPaint,
      );
    }

    _drawLand(canvas, area, camera);

    // Heat map: illuminates every destination visited so far.
    for (var i = 0; i < scene.visitedDestinations.length; i++) {
      final point = scene.visitedDestinations[i];
      final position = camera.project(point, area);
      final pointAccent = _accentFor(i + 1, theme);
      final isCurrent = scene.to != null && point.distanceTo(scene.to!) < 2;
      final pulse = isCurrent ? 1 + .12 * math.sin(progress * math.pi) : 1;
      final glow = 34.0 * pulse * (isCurrent ? 1.25 : .85);
      canvas.drawCircle(
        position,
        glow,
        Paint()
          ..color = pointAccent.withValues(alpha: isCurrent ? .26 : .15)
          ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, 22),
      );
      canvas.drawCircle(
        position,
        glow * .42,
        Paint()..color = pointAccent.withValues(alpha: isCurrent ? .2 : .1),
      );
    }

    final from = scene.from;
    final to = view.unavailable
        ? scene.path.stops[view.firstStop + 1]
        : scene.to;
    if (from != null && to != null && !view.unavailable) {
      _drawJourneyPath(canvas, area, view, camera, progress, accent, motion);
    } else if (to != null) {
      final position = camera.project(to, area);
      _drawPin(canvas, position, 13, accent, theme);
      _drawMapLabel(
        canvas,
        area,
        palette,
        theme,
        view.unavailable ? view.stopLabel(1) : scene.destinationLabel,
        position,
        above: true,
      );
    }
    canvas.restore();

    canvas.restore();
    canvas.drawRRect(
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = palette.ink.withValues(alpha: .18),
    );
    if (attribution) {
      _drawAttribution(canvas, area, palette);
    }
  }

  void _drawLand(Canvas canvas, Rect area, JourneyCamera camera) {
    canvas.save();
    canvas.translate(area.center.dx, area.center.dy);
    canvas.scale(camera.scale);
    canvas.translate(-camera.center.longitude, camera.center.latitude);
    final landPaint = Paint()..color = mapStyle.land;
    final shorePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1 / camera.scale
      ..color = mapStyle.shore.withValues(alpha: .8);
    // Only draw the wrapped copies that intersect the visible longitude range.
    final halfSpan = area.width / (2 * camera.scale);
    for (final shift in const [-360.0, 0.0, 360.0]) {
      if ((shift - camera.center.longitude).abs() > 180 + halfSpan) continue;
      canvas.save();
      canvas.translate(shift, 0);
      canvas.drawPath(map.land, landPaint);
      canvas.drawPath(map.land, shorePaint);
      canvas.restore();
    }
    canvas.restore();
  }

  void _drawGlobeMap(
    Canvas canvas,
    Rect area,
    JourneyMap view,
    double progress,
    Color accent, {
    VehicleMotion motion = VehicleMotion.still,
  }) {
    final palette = _options.mapStyle;
    final rrect = RRect.fromRectAndRadius(area, const Radius.circular(32));
    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawRect(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(palette.ocean, Colors.black, .45)!,
            Color.lerp(palette.ocean, Colors.black, .72)!,
          ],
        ).createShader(area),
    );
    // Stars.
    for (var i = 0; i < 34; i++) {
      final x = area.left + ((i * 97.3) % area.width);
      final y = area.top + ((i * 53.7) % area.height);
      canvas.drawCircle(
        Offset(x, y),
        1.1 + (i % 3) * .35,
        Paint()..color = Colors.white.withValues(alpha: .18 + (i % 4) * .05),
      );
    }

    final radius = math.min(area.width, area.height) * .42;
    final center = area.center;
    final frame = view.flight!.frameAt(progress);

    // Globe glow.
    canvas.drawCircle(
      center,
      radius * 1.12,
      Paint()
        ..color = accent.withValues(alpha: .13)
        ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, 32),
    );
    canvas.save();
    final globeClip = Path()
      ..addOval(Rect.fromCircle(center: center, radius: radius));
    canvas.clipPath(globeClip);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-.35, -.4),
          radius: 1.1,
          colors: [
            Color.lerp(palette.ocean, Colors.white, .22)!,
            palette.ocean,
            Color.lerp(palette.ocean, Colors.black, .62)!,
          ],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );

    final surface = _globeSurface ??= GlobeSurface(map);
    surface.paint(canvas, frame.view, center, radius, palette.land);

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-.25, -.3),
          radius: 1.25,
          colors: [
            Colors.white.withValues(alpha: .10),
            Colors.transparent,
            Colors.black.withValues(alpha: .42),
          ],
          stops: const [0, .55, 1],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
    // The projected route, including the stroke width and pins, is clipped
    // to the same disc as the land. No line can bridge the hidden hemisphere.
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(radius);
    _drawRouteStrokes(canvas, frame.planned, frame.travelled, radius, accent);
    canvas.restore();
    for (var i = 0; i < frame.stops.length; i++) {
      final point = frame.stops[i];
      if (point == null) continue;
      _drawPin(
        canvas,
        center + point * radius,
        i == 0 || i == frame.stops.length - 1 ? 10 : 7,
        i == 0 ? palette.ink : accent,
        theme,
      );
    }
    canvas.restore();

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..color = palette.shore.withValues(alpha: .75),
    );
    canvas.drawCircle(
      center,
      radius + 6,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = accent.withValues(alpha: .35),
    );

    for (var i = 0; i < frame.stops.length; i++) {
      if ((view.stopProgress(i) - progress).abs() > .00001) continue;
      _drawMapLabel(
        canvas,
        area,
        palette,
        theme,
        view.stopLabel(i),
        center,
        above: true,
      );
      break;
    }
    drawJourneyVehicle(
      canvas,
      transport: Transport.plane,
      tangent: ui.Tangent(center, frame.direction),
      distance: 0,
      accent: accent,
      motion: motion,
    );
    canvas.restore();
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = palette.ink.withValues(alpha: .18),
    );
    _drawAttribution(canvas, area, palette);
  }

  void _drawJourneyPath(
    Canvas canvas,
    Rect area,
    JourneyMap view,
    JourneyCamera camera,
    double progress,
    Color accent,
    VehicleMotion motion,
  ) {
    final theme = _options.theme;
    final palette = _options.mapStyle;
    final transport = view.transport!;
    final track = view.track;
    final metric = track.metric;
    final pose = camera.pose;
    if (metric == null || pose == null) return;
    final scale = camera.scale;
    final distance = metric.length * progress;
    final offset = camera.pathOffset(area);
    Offset project(Offset point) => offset + point * scale;
    canvas.save();
    canvas.translate(offset.dx, offset.dy);
    canvas.scale(scale);
    _drawRouteStrokes(
      canvas,
      track.path,
      metric.extractPath(0, distance),
      scale,
      accent,
    );
    canvas.restore();
    final start = project(track.stops.first);
    final end = project(track.stops.last);
    for (var i = 1; i < track.stops.length - 1; i++) {
      final point = project(track.stops[i]);
      _drawPin(canvas, point, 7, accent, theme);
      if (track.isAtStop(i, distance)) {
        _drawMapLabel(
          canvas,
          area,
          palette,
          theme,
          view.stopLabel(i),
          point,
          above: true,
        );
      }
    }
    _drawPin(canvas, start, 9, palette.ink, theme);
    _drawPin(canvas, end, 11, accent, theme);
    final originAbove = start.dy <= end.dy;
    _drawMapLabel(
      canvas,
      area,
      palette,
      theme,
      view.stopLabel(0),
      start,
      above: originAbove,
    );
    _drawMapLabel(
      canvas,
      area,
      palette,
      theme,
      view.stopLabel(track.stops.length - 1),
      end,
      above: !originAbove,
    );
    drawJourneyVehicle(
      canvas,
      transport: transport,
      tangent: ui.Tangent(area.center, pose.vector),
      distance: distance * scale,
      accent: accent,
      motion: motion,
    );
  }

  void _drawRouteStrokes(
    Canvas canvas,
    Path planned,
    Path travelled,
    double scale,
    Color accent,
  ) {
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
      planned,
      stroke
        ..strokeWidth = 5 / scale
        ..color = mapStyle.routeBase,
    );
    canvas.drawPath(
      travelled,
      stroke
        ..strokeWidth = 11 / scale
        ..color = theme.backgroundDeep.withValues(alpha: .44),
    );
    canvas.drawPath(
      travelled,
      stroke
        ..strokeWidth = 7 / scale
        ..color = accent,
    );
    canvas.drawPath(
      travelled,
      stroke
        ..strokeWidth = 2 / scale
        ..color = Colors.white.withValues(alpha: .8),
    );
  }

  void _drawAttribution(
    Canvas canvas,
    Rect area,
    WrappedVideoMapStyle palette,
  ) {
    final style = _bodyStyle(
      _options.theme,
      size: 12,
      weight: FontWeight.w600,
      color: palette.ink.withValues(alpha: .72),
    );
    final painter = _layoutText(_mapCredits, style, area.width - 50, 1);
    final pillRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(area.left + 16, area.bottom - 36, painter.width + 18, 24),
      const Radius.circular(12),
    );
    canvas.drawRRect(
      pillRect,
      Paint()..color = palette.ocean.withValues(alpha: .55),
    );
    painter.paint(canvas, Offset(area.left + 25, area.bottom - 32));
    painter.dispose();
  }

  late final String _mapCredits = 'Natural Earth';

  void _drawPin(
    Canvas canvas,
    Offset center,
    double radius,
    Color color,
    WrappedVideoTheme theme,
  ) {
    canvas.drawCircle(
      center,
      radius + 4,
      Paint()..color = theme.backgroundDeep.withValues(alpha: .72),
    );
    canvas.drawCircle(center, radius, Paint()..color = color);
    canvas.drawCircle(
      center,
      radius * .36,
      Paint()..color = theme.backgroundDeep.withValues(alpha: .55),
    );
  }

  void _drawMapLabel(
    Canvas canvas,
    Rect area,
    WrappedVideoMapStyle palette,
    WrappedVideoTheme theme,
    String text,
    Offset anchor, {
    required bool above,
  }) {
    final trimmed = text.trim();
    if (trimmed.isEmpty || !area.contains(anchor)) return;
    final style = _bodyStyle(
      theme,
      size: format.id == 'landscape' ? 14 : 16,
      weight: FontWeight.w700,
      color: palette.ink,
    );
    final painter = _layoutText(trimmed, style, 200, 1);
    final width = math.min(220.0, painter.width + 20);
    final height = painter.height + 12;
    final minX = area.left + 8;
    final maxX = math.max(minX, area.right - width - 8);
    final x = (anchor.dx - width / 2).clamp(minX, maxX);
    final minY = area.top + 8;
    final maxY = math.max(minY, area.bottom - height - 8);
    final rawY = above ? anchor.dy - height - 76 : anchor.dy + 76;
    final y = rawY.clamp(minY, maxY);
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(x, y, width, height),
      const Radius.circular(12),
    );
    canvas.drawRRect(
      rect,
      Paint()..color = palette.ocean.withValues(alpha: .86),
    );
    canvas.drawRRect(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..color = palette.shore.withValues(alpha: .65),
    );
    painter.paint(canvas, Offset(x + 10, y + 6));
    painter.dispose();
  }

  void _drawRouteFooter(
    Canvas canvas,
    WrappedVideoTheme theme,
    JourneyMoment moment,
    double progress,
    Color accent,
  ) {
    final scene = moment.scene!;
    final rect = _routeInfoRect;
    final landscape = format.id == 'landscape';
    final card = RRect.fromRectAndRadius(rect, const Radius.circular(32));
    final reveal = Curves.easeOutCubic.transform(
      ((progress - .14) / .28).clamp(0.0, 1.0),
    );
    canvas.drawRRect(
      card,
      Paint()..color = theme.textPrimary.withValues(alpha: .07 * reveal),
    );
    canvas.drawRRect(
      card,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = theme.textPrimary.withValues(alpha: .14 * reveal),
    );

    final transport = moment.transport;
    final icon =
        transport?.icon ??
        (scene.to == null
            ? Icons.image_not_supported_rounded
            : Icons.place_rounded);
    final badgeCenter = landscape
        ? Offset(rect.left + 62, rect.top + 64)
        : Offset(rect.left + 56, rect.top + 58);
    canvas.drawCircle(
      badgeCenter,
      36,
      Paint()..color = accent.withValues(alpha: .18 * reveal),
    );
    canvas.drawCircle(
      badgeCenter,
      36,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = accent.withValues(alpha: .55 * reveal),
    );
    _drawIcon(canvas, icon, badgeCenter, 32, accent.withValues(alpha: reveal));

    final heading = moment.view.unavailable
        ? tr('Ruta no disponible')
        : transport?.label ??
              (scene.to == null
                  ? tr('Recuerdo del viaje')
                  : tr('Solo destino'));
    final dates = formatTripDates(scene.trip.startDate, scene.trip.endDate);
    final hasDistance = scene.from != null && scene.to != null;
    final stop = moment.stopIndex ?? 0;
    final origin = stop > 1
        ? scene.stopLabel(stop - 1)
        : scene.originLabel.trim().isNotEmpty
        ? scene.originLabel.trim()
        : tr('Origen');
    final destination = scene.stopLabel(stop);
    final locationLine = hasDistance
        ? '$origin  →  $destination'
        : scene.to == null
        ? tr('Sin ubicación')
        : tr('Solo destino');

    if (landscape) {
      _text(
        canvas,
        heading.toUpperCase(),
        Offset(rect.left + 112, rect.top + 34),
        rect.width - 140,
        style: _bodyStyle(
          theme,
          size: 18,
          weight: FontWeight.w800,
          color: accent.withValues(alpha: reveal),
          letterSpacing: 1.7,
        ),
      );
      _text(
        canvas,
        locationLine,
        Offset(rect.left + 112, rect.top + 64),
        rect.width - 140,
        maxLines: 2,
        style: _bodyStyle(
          theme,
          size: 20,
          weight: FontWeight.w700,
          color: theme.textPrimary.withValues(alpha: reveal),
        ),
      );
      _text(
        canvas,
        dates,
        Offset(rect.left + 112, rect.top + 116),
        rect.width - 140,
        maxLines: 2,
        style: _bodyStyle(
          theme,
          size: 16,
          weight: FontWeight.w600,
          color: theme.textSecondary.withValues(alpha: reveal),
        ),
      );
      if (hasDistance) {
        _text(
          canvas,
          WrappedStats.formatNumber(scene.distanceKm.round()),
          Offset(rect.left + 30, rect.top + 216),
          rect.width - 60,
          maxLines: 1,
          style: TextStyle(
            fontFamily: theme.displayFontFamily,
            fontFamilyFallback: [theme.bodyFontFamily],
            fontSize: 82,
            fontWeight: FontWeight.w800,
            color: theme.textPrimary.withValues(alpha: reveal),
            height: 1,
            letterSpacing: -3,
          ),
        );
        _text(
          canvas,
          'km',
          Offset(rect.left + 34, rect.top + 312),
          rect.width - 60,
          style: _bodyStyle(
            theme,
            size: 24,
            weight: FontWeight.w700,
            color: theme.textSecondary.withValues(alpha: reveal),
          ),
        );
      }
    } else {
      _text(
        canvas,
        heading.toUpperCase(),
        Offset(rect.left + 110, rect.top + 28),
        rect.width - 136,
        style: _bodyStyle(
          theme,
          size: 17,
          weight: FontWeight.w800,
          color: accent.withValues(alpha: reveal),
          letterSpacing: 1.6,
        ),
      );
      _text(
        canvas,
        locationLine,
        Offset(rect.left + 110, rect.top + 58),
        rect.width - 136,
        maxLines: 1,
        style: _bodyStyle(
          theme,
          size: 19,
          weight: FontWeight.w700,
          color: theme.textPrimary.withValues(alpha: reveal),
        ),
      );
      _text(
        canvas,
        dates,
        Offset(rect.left + 110, rect.top + 90),
        rect.width - 136,
        maxLines: 1,
        style: _bodyStyle(
          theme,
          size: 16,
          weight: FontWeight.w600,
          color: theme.textSecondary.withValues(alpha: reveal),
        ),
      );
      if (hasDistance) {
        _text(
          canvas,
          '${WrappedStats.formatNumber(scene.distanceKm.round())} km',
          Offset(rect.left + 110, rect.top + 124),
          rect.width - 136,
          maxLines: 1,
          style: TextStyle(
            fontFamily: theme.displayFontFamily,
            fontFamilyFallback: [theme.bodyFontFamily],
            fontSize: 40,
            fontWeight: FontWeight.w800,
            color: theme.textPrimary.withValues(alpha: reveal),
            height: 1,
            letterSpacing: -1.2,
          ),
        );
      }
    }
  }

  // -------------------------------------------------------------------------
  // Destination photos
  // -------------------------------------------------------------------------

  void _paintClip(
    Canvas canvas,
    WrappedVideoTheme theme,
    JourneyMoment moment,
    double progress,
    _MomentResources? resources,
  ) {
    final frames = resources?.clipFrames ?? const <ui.Image>[];
    final accent = _accentFor(moment.tripNumber, theme);
    if (frames.isEmpty) {
      _paintDestinationFallback(
        canvas,
        theme,
        moment,
        progress,
        accent,
        splitMap: false,
      );
      return;
    }
    final index = (progress * frames.length).floor().clamp(
      0,
      frames.length - 1,
    );
    final frame = frames[index];
    final area = Offset.zero & size;
    paintImage(canvas: canvas, rect: area, image: frame, fit: BoxFit.cover);
    if ((frame.width / frame.height - size.aspectRatio).abs() > .35) {
      canvas.drawRect(
        area,
        Paint()..color = theme.backgroundDeep.withValues(alpha: .65),
      );
      paintImage(canvas: canvas, rect: area, image: frame, fit: BoxFit.contain);
    }
    _paintDestinationOverlay(
      canvas,
      theme,
      moment,
      progress,
      accent,
      tr('VÍDEO'),
    );
  }

  void _paintDestination(
    Canvas canvas,
    WrappedVideoTheme theme,
    JourneyMoment moment,
    double progress,
    _MomentResources? resources,
  ) {
    final images = _destinationImages(resources, moment);
    final accent = _accentFor(moment.tripNumber, theme);
    switch (style.layout) {
      case WrappedVideoPhotoLayout.fullscreen:
        if (images.isEmpty) {
          _paintDestinationFallback(
            canvas,
            theme,
            moment,
            progress,
            accent,
            splitMap: false,
          );
        } else {
          _paintFullscreenPhotos(
            canvas,
            theme,
            moment,
            progress,
            images,
            accent,
          );
        }
      case WrappedVideoPhotoLayout.polaroid:
        if (images.isEmpty) {
          _paintDestinationFallback(
            canvas,
            theme,
            moment,
            progress,
            accent,
            splitMap: false,
          );
        } else {
          _paintPolaroidPhotos(canvas, theme, moment, progress, images, accent);
        }
      case WrappedVideoPhotoLayout.splitMapPhoto:
        _paintSplitPhotos(
          canvas,
          theme,
          moment,
          progress,
          images,
          accent,
          resources,
        );
    }
  }

  String _destinationKicker(JourneyMoment moment) => tr('VIAJE {0} DE {1}', [
    moment.tripNumber,
    timeline.wrapped.trips.length,
  ]);

  String _destinationTitle(JourneyMoment moment) {
    final scene = moment.scene;
    if (scene != null) {
      return scene.stopLabel(moment.stopIndex);
    }
    final trip = moment.trip;
    return trip == null || trip.destination.trim().isEmpty
        ? tr('Destino')
        : trip.destination.trim();
  }

  String _destinationDates(JourneyMoment moment) {
    final trip = moment.trip;
    if (trip == null) return '';
    return formatTripDates(trip.startDate, trip.endDate);
  }

  void _paintFullscreenPhotos(
    Canvas canvas,
    WrappedVideoTheme theme,
    JourneyMoment moment,
    double progress,
    List<ui.Image> images,
    Color accent,
  ) {
    final total = moment.duration.inMilliseconds / 1000;
    final count = images.length;
    final slotSeconds = count == 0 ? 1.0 : total / count;
    final elapsed = progress * total;
    final slotIndex = (elapsed / slotSeconds).floor().clamp(0, count - 1);
    final slotProgress = ((elapsed / slotSeconds) - slotIndex).clamp(0.0, 1.0);

    void drawSlot(int slot, double local, double alpha) {
      final image = images[slot % count];
      final overall = (slot + local) / count;
      final zoom = 1.055 + .085 * overall;
      final direction = slot.isEven ? 1 : -1;
      final pan = Offset(
        direction * 14 * (local - .5) + (overall - .5) * 10,
        -10 * (local - .5) + (overall - .5) * -6,
      );
      _drawPhotoCover(
        canvas,
        image,
        Offset.zero & size,
        zoom: zoom,
        pan: pan,
        alpha: alpha,
      );
    }

    const transition = .22;
    if (slotIndex > 0 && slotProgress < transition) {
      drawSlot(slotIndex - 1, 1, 1);
      final blend = Curves.easeInOutCubic.transform(
        (slotProgress / transition).clamp(0.0, 1.0),
      );
      drawSlot(slotIndex, slotProgress, blend);
    } else {
      drawSlot(slotIndex, slotProgress, 1);
    }

    final photoCountBadge = moment.photoIds.isNotEmpty
        ? moment.photoIds.length
        : images.length;
    _paintDestinationOverlay(
      canvas,
      theme,
      moment,
      progress,
      accent,
      '$photoCountBadge ${photoCountBadge == 1 ? tr('FOTO') : tr('FOTOS')}',
    );
    if (count > 1) {
      _drawPhotoDots(
        canvas,
        theme,
        count: count,
        active: slotIndex,
        transition: slotProgress,
        accent: accent,
      );
    }
  }

  void _paintDestinationOverlay(
    Canvas canvas,
    WrappedVideoTheme theme,
    JourneyMoment moment,
    double progress,
    Color accent,
    String label,
  ) {
    final w = width.toDouble();
    final h = height.toDouble();
    // Soft top/bottom gradients for readable typography.
    final topGradient = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        theme.backgroundDeep.withValues(alpha: .55),
        theme.backgroundDeep.withValues(alpha: .08),
        theme.backgroundDeep.withValues(alpha: 0),
      ],
      stops: const [0, .58, 1],
    ).createShader(Rect.fromLTWH(0, 0, w, h * .26));
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h * .26),
      Paint()..shader = topGradient,
    );
    final bottomGradient = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        theme.backgroundDeep.withValues(alpha: 0),
        theme.backgroundDeep.withValues(alpha: .78),
        theme.backgroundDeep.withValues(alpha: .98),
      ],
      stops: const [0, .5, 1],
    ).createShader(Rect.fromLTWH(0, h * .44, w, h * .56));
    canvas.drawRect(
      Rect.fromLTWH(0, h * .44, w, h * .56),
      Paint()..shader = bottomGradient,
    );

    final kickerAlpha = Curves.easeOutCubic.transform(
      ((progress - .01) / .16).clamp(0.0, 1.0),
    );
    _drawKicker(
      canvas,
      theme,
      '${_destinationKicker(moment)} · $label',
      _kickerOrigin,
      alpha: kickerAlpha,
    );
    _drawDestinationText(
      canvas,
      theme,
      moment,
      progress,
      accent,
      includeKicker: false,
    );
  }

  void _paintPolaroidPhotos(
    Canvas canvas,
    WrappedVideoTheme theme,
    JourneyMoment moment,
    double progress,
    List<ui.Image> images,
    Color accent,
  ) {
    final w = width.toDouble();
    final h = height.toDouble();
    // Blurred-like backdrop using the current photo darkened heavily.
    final total = moment.duration.inMilliseconds / 1000;
    final slot = ((progress * total) / math.max(.001, total / images.length))
        .floor()
        .clamp(0, images.length - 1);
    _drawPhotoCover(
      canvas,
      images[slot],
      Offset.zero & size,
      zoom: 1.18 + .04 * progress,
      pan: Offset((progress - .5) * 18, (progress - .5) * 10),
    );
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = theme.backgroundDeep.withValues(alpha: .68),
    );
    _paintAmbient(canvas, theme, accent, progress, intensity: .7);

    final cardWidth = switch (format.id) {
      'landscape' => 190.0,
      'square' => 260.0,
      _ => 250.0,
    };
    final padding = cardWidth * .055;
    final imageHeight = cardWidth * 1.08;
    final captionHeight = cardWidth * .2;
    final cardHeight = imageHeight + captionHeight + padding * 2.4;
    final center = Offset(w / 2, h * (format.id == 'landscape' ? .45 : .44));
    final visibleCount = math.min(slot + 1, 4);
    final offsets = <Offset>[
      Offset(-cardWidth * .34, cardWidth * .10),
      Offset(cardWidth * .33, -cardWidth * .06),
      Offset(-cardWidth * .10, cardWidth * .04),
      Offset(cardWidth * .21, cardWidth * .22),
    ];
    final angles = <double>[-0.13, 0.10, -0.045, 0.075];

    for (var i = 0; i < visibleCount; i++) {
      final photoIndex = slot - visibleCount + 1 + i;
      final reveal = Curves.easeOutBack.transform(
        ((progress * images.length - photoIndex) / .55).clamp(0.0, 1.0),
      );
      if (reveal <= 0) continue;
      final opacity = (reveal.clamp(0.0, 1.0));
      final dropdown = (1 - reveal.clamp(0.0, 1.0)) * -h * .58;
      final angle = angles[i % angles.length] + (1 - opacity) * .4;
      final target = offsets[i % offsets.length];
      canvas.save();
      canvas.translate(center.dx + target.dx, center.dy + target.dy + dropdown);
      canvas.rotate(angle);
      final cardRect = Rect.fromCenter(
        center: Offset.zero,
        width: cardWidth,
        height: cardHeight,
      );
      final cardRRect = RRect.fromRectAndRadius(
        cardRect,
        const Radius.circular(12),
      );
      canvas.drawRRect(
        cardRRect.shift(const Offset(0, 12)),
        Paint()
          ..color = Colors.black.withValues(alpha: .42 * opacity)
          ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, 20),
      );
      canvas.drawRRect(
        cardRRect,
        Paint()..color = const Color(0xFFFDFBF6).withValues(alpha: opacity),
      );
      final imageRect = Rect.fromLTWH(
        cardRect.left + padding,
        cardRect.top + padding,
        cardWidth - padding * 2,
        imageHeight,
      );
      canvas.save();
      canvas.clipRRect(
        RRect.fromRectAndRadius(imageRect, const Radius.circular(6)),
      );
      _drawPhotoCover(
        canvas,
        images[photoIndex],
        imageRect,
        zoom: 1.05 + .06 * progress,
        pan: Offset((progress - .5) * 8, (progress - .5) * -5),
        alpha: opacity,
      );
      canvas.restore();
      if (showWatermark) {
        _text(
          canvas,
          'TRIPPLY',
          Offset(cardRect.left + padding + 2, imageRect.bottom + padding * .58),
          cardWidth - padding * 2,
          style: _bodyStyle(
            theme,
            size: cardWidth * .062,
            weight: FontWeight.w800,
            color: const Color(0xFF6E6357).withValues(alpha: opacity),
            letterSpacing: 2.2,
          ),
        );
      }
      _drawIcon(
        canvas,
        Icons.favorite_rounded,
        Offset(cardRect.right - padding - 10, imageRect.bottom + padding * .9),
        cardWidth * .09,
        accent.withValues(alpha: opacity),
      );
      canvas.restore();
    }

    final topGradient = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        theme.backgroundDeep.withValues(alpha: .55),
        theme.backgroundDeep.withValues(alpha: .05),
        theme.backgroundDeep.withValues(alpha: 0),
      ],
      stops: const [0, .55, 1],
    ).createShader(Rect.fromLTWH(0, 0, w, h * .26));
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h * .26),
      Paint()..shader = topGradient,
    );
    final bottomGradient = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        theme.backgroundDeep.withValues(alpha: 0),
        theme.backgroundDeep.withValues(alpha: .72),
        theme.backgroundDeep.withValues(alpha: .96),
      ],
      stops: const [0, .5, 1],
    ).createShader(Rect.fromLTWH(0, h * .52, w, h * .48));
    canvas.drawRect(
      Rect.fromLTWH(0, h * .52, w, h * .48),
      Paint()..shader = bottomGradient,
    );

    final countPhotos = images.length;
    _drawKicker(
      canvas,
      theme,
      '${_destinationKicker(moment)} · $countPhotos ${countPhotos == 1 ? tr('FOTO') : tr('FOTOS')}',
      _kickerOrigin,
    );
    _drawDestinationText(
      canvas,
      theme,
      moment,
      progress,
      accent,
      includeKicker: false,
    );
  }

  void _paintSplitPhotos(
    Canvas canvas,
    WrappedVideoTheme theme,
    JourneyMoment moment,
    double progress,
    List<ui.Image> images,
    Color accent,
    _MomentResources? resources,
  ) {
    final w = width.toDouble();
    final scene = moment.scene;
    final entry = Curves.easeOutCubic.transform(
      (progress / .22).clamp(0.0, 1.0),
    );
    _drawKicker(
      canvas,
      theme,
      '${_destinationKicker(moment)} · ${images.isEmpty ? tr('SIN FOTOS') : '${images.length} ${images.length == 1 ? tr('FOTO') : tr('FOTOS')}'}',
      _kickerOrigin,
      alpha: entry,
    );
    final titleTop = _kickerOrigin.dy + 48;
    final title = _destinationTitle(moment);
    final titleSize = switch (format.id) {
      'landscape' => 38.0,
      'square' => 44.0,
      _ => 44.0,
    };
    _text(
      canvas,
      title,
      Offset(_pad, titleTop + (1 - entry) * 16),
      w - _pad * 2,
      maxLines: 1,
      style: TextStyle(
        fontFamily: theme.displayFontFamily,
        fontFamilyFallback: [theme.bodyFontFamily],
        fontSize: titleSize,
        fontWeight: theme.titleWeight,
        color: theme.textPrimary.withValues(alpha: entry),
        height: 1.05,
        letterSpacing: -1,
      ),
    );
    _text(
      canvas,
      _destinationDates(moment),
      Offset(_pad, titleTop + titleSize * 1.22),
      w - _pad * 2,
      maxLines: 1,
      style: _bodyStyle(
        theme,
        size: format.id == 'landscape' ? 16 : 18,
        weight: FontWeight.w600,
        color: theme.textSecondary.withValues(alpha: entry),
      ),
    );

    final mapRect = switch (format.id) {
      'square' => const Rect.fromLTWH(48, 176, 984, 322),
      'landscape' => const Rect.fromLTWH(36, 146, 1208, 262),
      _ => const Rect.fromLTWH(28, 212, 664, 400),
    };
    final photoRect = switch (format.id) {
      'square' => const Rect.fromLTWH(48, 512, 984, 500),
      'landscape' => const Rect.fromLTWH(36, 422, 1208, 272),
      _ => const Rect.fromLTWH(28, 628, 664, 592),
    };

    if (scene != null) {
      final view = moment.view;
      void drawMap(Canvas layer) {
        if (view.flight != null) {
          _drawGlobeMap(layer, mapRect, view, moment.arrivalProgress, accent);
        } else {
          _drawFlatMap(
            layer,
            mapRect,
            view,
            moment.arrivalProgress,
            accent,
            attribution: false,
          );
        }
      }

      if (resources == null) {
        drawMap(canvas);
      } else {
        final bounds = mapRect.inflate(2);
        final image = resources.arrivalMap ??= _rasterize(bounds.size, (layer) {
          layer.translate(-bounds.left, -bounds.top);
          drawMap(layer);
        });
        canvas.drawImage(image, bounds.topLeft, Paint());
      }
    } else {
      final palette = _options.mapStyle;
      final r = RRect.fromRectAndRadius(mapRect, const Radius.circular(32));
      canvas.drawRRect(r, Paint()..color = palette.ocean);
      canvas.drawRRect(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = palette.ink.withValues(alpha: .16),
      );
    }

    final photoRadius = RRect.fromRectAndRadius(
      photoRect,
      const Radius.circular(30),
    );
    canvas.save();
    canvas.clipRRect(photoRadius);
    if (images.isNotEmpty) {
      final total = moment.duration.inMilliseconds / 1000;
      final slotSeconds = total / images.length;
      final elapsed = progress * total;
      final slot = (elapsed / slotSeconds).floor().clamp(0, images.length - 1);
      final local = ((elapsed / slotSeconds) - slot).clamp(0.0, 1.0);
      final zoom = 1.06 + .07 * (slot + local) / images.length;
      _drawPhotoCover(
        canvas,
        images[slot],
        photoRect,
        zoom: zoom,
        pan: Offset((local - .5) * 12, -6 * (local - .5)),
      );
      final bottomGradient =
          LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.transparent,
              theme.backgroundDeep.withValues(alpha: .78),
            ],
          ).createShader(
            Rect.fromLTWH(
              photoRect.left,
              photoRect.bottom - photoRect.height * .38,
              photoRect.width,
              photoRect.height * .38,
            ),
          );
      canvas.drawRect(
        Rect.fromLTWH(
          photoRect.left,
          photoRect.bottom - photoRect.height * .38,
          photoRect.width,
          photoRect.height * .38,
        ),
        Paint()..shader = bottomGradient,
      );
      if (images.length > 1) {
        _drawPhotoDots(
          canvas,
          theme,
          count: images.length,
          active: slot,
          transition: local,
          accent: accent,
          yOverride: photoRect.bottom - 30,
        );
      }
    } else {
      canvas.drawRect(
        photoRect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [theme.surface, theme.backgroundDeep],
          ).createShader(photoRect),
      );
      _paintFallbackPattern(canvas, theme, accent, progress);
      final center = photoRect.center;
      final radius = math.min(photoRect.width, photoRect.height) * .16;
      canvas.drawCircle(
        center,
        radius,
        Paint()..color = accent.withValues(alpha: .18),
      );
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = accent.withValues(alpha: .55),
      );
      _drawIcon(
        canvas,
        Icons.photo_camera_rounded,
        center,
        radius * .9,
        accent,
      );
    }
    canvas.restore();
    canvas.drawRRect(
      photoRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..color = theme.textPrimary.withValues(alpha: .14),
    );
  }

  void _paintDestinationFallback(
    Canvas canvas,
    WrappedVideoTheme theme,
    JourneyMoment moment,
    double progress,
    Color accent, {
    required bool splitMap,
  }) {
    final w = width.toDouble();
    final h = height.toDouble();
    _paintAmbient(canvas, theme, accent, progress);
    _paintFallbackPattern(canvas, theme, accent, progress);
    final center = splitMap ? Offset(w / 2, h * .44) : Offset(w / 2, h * .4);
    final radius = math.min(w, h) * .15;
    canvas.drawCircle(
      center,
      radius * 1.2,
      Paint()
        ..color = accent.withValues(alpha: .13)
        ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, 26),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()..color = accent.withValues(alpha: .17),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = accent.withValues(alpha: .55),
    );
    _drawIcon(canvas, Icons.photo_camera_rounded, center, radius * .88, accent);
    _drawKicker(
      canvas,
      theme,
      _destinationKicker(moment),
      _kickerOrigin,
      alpha: Curves.easeOutCubic.transform((progress / .18).clamp(0.0, 1.0)),
    );
    _drawDestinationText(
      canvas,
      theme,
      moment,
      progress,
      accent,
      includeKicker: false,
      dateOnlyLayout: true,
    );
    final count = moment.photoIds.length;
    if (count > 0) {
      _drawKicker(
        canvas,
        theme,
        '$count ${count == 1 ? tr('FOTO') : tr('FOTOS')}',
        Offset(w / 2 - 62, center.dy + radius + 24),
        alpha: 1,
      );
    }
  }

  void _drawDestinationText(
    Canvas canvas,
    WrappedVideoTheme theme,
    JourneyMoment moment,
    double progress,
    Color accent, {
    bool includeKicker = true,
    bool dateOnlyLayout = false,
  }) {
    final w = width.toDouble();
    final h = height.toDouble();
    final entry = Curves.easeOutCubic.transform(
      ((progress - .015) / .22).clamp(0.0, 1.0),
    );
    if (entry <= 0) return;
    final title = _destinationTitle(moment);
    final dates = _destinationDates(moment);
    final landscape = format.id == 'landscape';
    final titleSize = switch (format.id) {
      'square' => 60.0,
      'landscape' => 48.0,
      _ => 56.0,
    };
    final style = TextStyle(
      fontFamily: theme.displayFontFamily,
      fontFamilyFallback: [theme.bodyFontFamily],
      fontSize: titleSize,
      fontWeight: theme.titleWeight,
      color: Colors.white.withValues(alpha: entry),
      height: 1.04,
      letterSpacing: -1.4,
      shadows: _textShadows(blur: 20, alpha: .55),
    );
    final textWidth = w - _pad * 2;
    final painter = _layoutText(title, style, textWidth, 2);
    final dateY = dateOnlyLayout ? h * .64 : h - (landscape ? 48 : 92);
    final titleBottom = dateY - 40;
    final slide = (1 - entry) * 26;
    final titleTop = titleBottom - painter.height + slide;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(_pad + 2, titleTop - 22, 56 * entry, 6),
        const Radius.circular(4),
      ),
      Paint()..color = accent,
    );
    painter.paint(canvas, Offset(_pad, titleTop));
    painter.dispose();
    _text(
      canvas,
      dates,
      Offset(_pad, dateY + (1 - entry) * 12),
      textWidth,
      maxLines: 2,
      style: _bodyStyle(
        theme,
        size: landscape ? 19 : 21,
        weight: FontWeight.w600,
        color: Colors.white.withValues(alpha: .9 * entry),
        letterSpacing: .1,
      ).copyWith(shadows: _textShadows(blur: 10, alpha: .45)),
    );
    if (includeKicker) {
      _drawKicker(
        canvas,
        theme,
        _destinationKicker(moment),
        _kickerOrigin,
        alpha: entry,
      );
    }
  }

  void _drawPhotoDots(
    Canvas canvas,
    WrappedVideoTheme theme, {
    required int count,
    required int active,
    required double transition,
    required Color accent,
    double? yOverride,
  }) {
    if (count <= 1) return;
    final dotSize = 7.0;
    final spacing = 10.0;
    final totalWidth = count * dotSize + (count - 1) * spacing;
    var x = (width - totalWidth) / 2;
    final y =
        yOverride ?? height.toDouble() - (format.id == 'landscape' ? 34 : 58);
    for (var i = 0; i < count; i++) {
      final selected = i == active;
      final widthFactor = selected
          ? 1 + .8 * math.sin(transition * math.pi)
          : 1.0;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, dotSize * widthFactor, dotSize),
          const Radius.circular(4),
        ),
        Paint()
          ..color = i <= active ? accent : Colors.white.withValues(alpha: .42),
      );
      x += dotSize * widthFactor + spacing;
    }
  }

  // -------------------------------------------------------------------------
  // Stats
  // -------------------------------------------------------------------------

  /// Rasterize the static map once, including all route lines and pins.
  void _drawOverview(Canvas canvas, Rect area, double progress) {
    if (_overview.routes.isEmpty) return;
    final reveal = Curves.easeOutCubic.transform(
      ((progress - .18) / .32).clamp(0.0, 1.0),
    );
    if (reveal == 0) return;
    final bounds = area.inflate(2);
    final image = _overviewImage ??= _rasterize(bounds.size, (layer) {
      layer.translate(-bounds.left, -bounds.top);
      _recordOverview(layer, area);
    });
    canvas.drawImage(
      image,
      bounds.topLeft,
      Paint()..color = Colors.white.withValues(alpha: reveal),
    );
  }

  void _recordOverview(Canvas canvas, Rect area) {
    final frame = RRect.fromRectAndRadius(area, const Radius.circular(24));
    final camera = _overview.cameraFor(area);
    canvas.save();
    canvas.clipRRect(frame);
    canvas.drawRect(area, Paint()..color = mapStyle.ocean);
    _drawLand(canvas, area, camera);

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final wrapWidth = camera.scale * 360;
    for (final route in _overview.routes) {
      if (route.points.length < 2) continue;
      final path = _overview.projectRoute(route.points, camera, area);
      final bounds = path.getBounds();
      final accent = _accentFor(route.tripNumber, theme);
      for (final shift in [-wrapWidth, 0.0, wrapWidth]) {
        if (bounds.right + shift < area.left ||
            bounds.left + shift > area.right) {
          continue;
        }
        canvas.save();
        canvas.translate(shift, 0);
        canvas.drawPath(
          path,
          stroke
            ..strokeWidth = 5
            ..color = const Color(0xB3202631),
        );
        canvas.drawPath(
          path,
          stroke
            ..strokeWidth = 3
            ..color = accent,
        );
        canvas.restore();
      }
    }
    for (final route in _overview.routes) {
      final accent = _accentFor(route.tripNumber, theme);
      for (final stop in route.stops) {
        final pin = camera.project(stop, area);
        canvas.drawCircle(pin, 4.5, Paint()..color = Colors.white);
        canvas.drawCircle(pin, 3, Paint()..color = accent);
      }
    }
    canvas.restore();
    canvas.drawRRect(
      frame,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = theme.textPrimary.withValues(alpha: .2),
    );
    _drawAttribution(canvas, area, mapStyle);
  }

  void _paintStats(
    Canvas canvas,
    WrappedVideoTheme theme,
    JourneyMoment moment,
    double progress,
  ) {
    _paintAmbient(canvas, theme, theme.accent, progress);
    switch (format.id) {
      case 'landscape':
        _paintStatsLandscape(canvas, theme, progress);
      case 'square':
        _paintStatsSquare(canvas, theme, progress);
      default:
        _paintStatsVertical(canvas, theme, progress);
    }
  }

  void _paintStatsVertical(
    Canvas canvas,
    WrappedVideoTheme theme,
    double progress,
  ) {
    final w = width.toDouble();
    final accent = theme.accent;
    _drawStatsHeader(
      canvas,
      theme,
      progress,
      kickerOffset: const Offset(36, 58),
      titleOffset: const Offset(36, 108),
      titleSize: 52,
      subtitleOffset: const Offset(36, 176),
      maxWidth: w - 72,
    );
    final counterReveal = Curves.easeOutCubic.transform(
      ((progress - .12) / .38).clamp(0.0, 1.0),
    );
    final hero = const Rect.fromLTWH(36, 236, 648, 286);
    _drawGlassCard(canvas, theme, hero, 1, radius: 34);
    _text(
      canvas,
      tr('KILÓMETROS RECORRIDOS'),
      const Offset(64, 262),
      540,
      style: _bodyStyle(
        theme,
        size: 18,
        weight: FontWeight.w800,
        color: accent,
        letterSpacing: 1.7,
      ),
    );
    _drawCounter(
      canvas,
      theme,
      stats.kilometers,
      counterReveal,
      const Offset(60, 300),
      540,
      104,
      color: theme.textPrimary,
    );
    _text(
      canvas,
      'km',
      const Offset(64, 430),
      360,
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
      const Offset(612, 316),
      48,
      accent,
      counterReveal,
    );

    final cards = _statCards();
    const gap = 10.0;
    final cardWidth = (648 - gap * 2) / 3;
    for (var i = 0; i < cards.length; i++) {
      final reveal = Curves.easeOutCubic.transform(
        ((progress - .2 - i * .05) / .36).clamp(0.0, 1.0),
      );
      final rect = Rect.fromLTWH(
        36 + i * (cardWidth + gap),
        538,
        cardWidth,
        140,
      );
      _drawGlassCard(canvas, theme, rect, reveal, radius: 26);
      _drawIcon(
        canvas,
        cards[i].icon,
        Offset(rect.left + 26, rect.top + 28),
        20,
        accent.withValues(alpha: reveal),
      );
      _drawCounter(
        canvas,
        theme,
        cards[i].value,
        reveal,
        Offset(rect.left + 18, rect.top + 52),
        cardWidth - 36,
        42,
        color: theme.textPrimary,
      );
      _text(
        canvas,
        cards[i].label,
        Offset(rect.left + 18, rect.top + 102),
        cardWidth - 30,
        maxLines: 1,
        style: _bodyStyle(
          theme,
          size: 14,
          weight: FontWeight.w600,
          color: theme.textSecondary.withValues(alpha: reveal),
        ),
      );
    }

    _drawFunFactsCard(
      canvas,
      theme,
      progress,
      const Rect.fromLTWH(36, 700, 648, 204),
      twoColumns: true,
    );
    _drawOverview(canvas, const Rect.fromLTWH(36, 924, 648, 238), progress);

    final closing = Curves.easeOutCubic.transform(
      ((progress - .56) / .26).clamp(0.0, 1.0),
    );
    _text(
      canvas,
      tr('¿Y tu {0}?', [timeline.wrapped.year]),
      Offset(36, _overview.routes.isEmpty ? 936 : 1184),
      w - 72,
      align: TextAlign.center,
      style: TextStyle(
        fontFamily: theme.displayFontFamily,
        fontFamilyFallback: [theme.bodyFontFamily],
        fontSize: 52,
        fontWeight: theme.titleWeight,
        color: theme.textPrimary.withValues(alpha: closing),
        letterSpacing: -1.4,
        height: 1.05,
        shadows: _textShadows(blur: 16, alpha: .35),
      ),
    );
  }

  void _paintStatsSquare(
    Canvas canvas,
    WrappedVideoTheme theme,
    double progress,
  ) {
    final w = width.toDouble();
    final accent = theme.accent;
    _drawStatsHeader(
      canvas,
      theme,
      progress,
      kickerOffset: const Offset(48, 36),
      titleOffset: const Offset(48, 82),
      titleSize: 50,
      subtitleOffset: const Offset(48, 140),
      maxWidth: w - 96,
      subtitleSize: 21,
    );
    final counterReveal = Curves.easeOutCubic.transform(
      ((progress - .12) / .38).clamp(0.0, 1.0),
    );
    final hero = const Rect.fromLTWH(48, 188, 984, 222);
    _drawGlassCard(canvas, theme, hero, 1, radius: 32);
    _text(
      canvas,
      tr('KILÓMETROS RECORRIDOS'),
      const Offset(76, 210),
      760,
      style: _bodyStyle(
        theme,
        size: 17,
        weight: FontWeight.w800,
        color: accent,
        letterSpacing: 1.6,
      ),
    );
    _drawCounter(
      canvas,
      theme,
      stats.kilometers,
      counterReveal,
      const Offset(72, 242),
      760,
      88,
      color: theme.textPrimary,
    );
    _text(
      canvas,
      'km',
      const Offset(76, 342),
      300,
      style: _bodyStyle(
        theme,
        size: 21,
        weight: FontWeight.w700,
        color: theme.textSecondary,
      ),
    );
    _drawStatsIcon(
      canvas,
      theme,
      Icons.route_rounded,
      const Offset(940, 260),
      46,
      accent,
      counterReveal,
    );

    final cards = _statCards();
    const gap = 10.0;
    final cardWidth = (984 - gap * 2) / 3;
    for (var i = 0; i < cards.length; i++) {
      final reveal = Curves.easeOutCubic.transform(
        ((progress - .2 - i * .05) / .36).clamp(0.0, 1.0),
      );
      final rect = Rect.fromLTWH(
        48 + i * (cardWidth + gap),
        428,
        cardWidth,
        118,
      );
      _drawGlassCard(canvas, theme, rect, reveal, radius: 24);
      _drawIcon(
        canvas,
        cards[i].icon,
        Offset(rect.left + 26, rect.top + 26),
        19,
        accent.withValues(alpha: reveal),
      );
      _drawCounter(
        canvas,
        theme,
        cards[i].value,
        reveal,
        Offset(rect.left + 18, rect.top + 44),
        cardWidth - 36,
        40,
        color: theme.textPrimary,
      );
      _text(
        canvas,
        cards[i].label,
        Offset(rect.left + 18, rect.top + 86),
        cardWidth - 30,
        maxLines: 1,
        style: _bodyStyle(
          theme,
          size: 14,
          weight: FontWeight.w600,
          color: theme.textSecondary.withValues(alpha: reveal),
        ),
      );
    }

    _drawFunFactsCard(
      canvas,
      theme,
      progress,
      const Rect.fromLTWH(48, 566, 984, 170),
      twoColumns: false,
    );
    _drawOverview(canvas, const Rect.fromLTWH(48, 754, 984, 204), progress);

    final closing = Curves.easeOutCubic.transform(
      ((progress - .56) / .26).clamp(0.0, 1.0),
    );
    _text(
      canvas,
      tr('¿Y tu {0}?', [timeline.wrapped.year]),
      Offset(48, _overview.routes.isEmpty ? 770 : 978),
      w - 96,
      align: TextAlign.center,
      style: TextStyle(
        fontFamily: theme.displayFontFamily,
        fontFamilyFallback: [theme.bodyFontFamily],
        fontSize: 46,
        fontWeight: theme.titleWeight,
        color: theme.textPrimary.withValues(alpha: closing),
        letterSpacing: -1.2,
        height: 1.05,
      ),
    );
  }

  void _paintStatsLandscape(
    Canvas canvas,
    WrappedVideoTheme theme,
    double progress,
  ) {
    final accent = theme.accent;
    _drawStatsHeader(
      canvas,
      theme,
      progress,
      kickerOffset: const Offset(44, 26),
      titleOffset: const Offset(44, 68),
      titleSize: 44,
      subtitleOffset: const Offset(44, 122),
      maxWidth: 900,
      subtitleSize: 19,
    );
    final counterReveal = Curves.easeOutCubic.transform(
      ((progress - .12) / .38).clamp(0.0, 1.0),
    );
    final hero = Rect.fromLTWH(
      44,
      166,
      520,
      _overview.routes.isEmpty ? 356 : 206,
    );
    _drawGlassCard(canvas, theme, hero, 1, radius: 32);
    _text(
      canvas,
      tr('KILÓMETROS RECORRIDOS'),
      const Offset(70, 190),
      420,
      style: _bodyStyle(
        theme,
        size: 16,
        weight: FontWeight.w800,
        color: accent,
        letterSpacing: 1.4,
      ),
    );
    _drawCounter(
      canvas,
      theme,
      stats.kilometers,
      counterReveal,
      const Offset(66, 222),
      420,
      92,
      color: theme.textPrimary,
    );
    _text(
      canvas,
      'km',
      const Offset(70, 334),
      240,
      style: _bodyStyle(
        theme,
        size: 22,
        weight: FontWeight.w700,
        color: theme.textSecondary,
      ),
    );
    _drawStatsIcon(
      canvas,
      theme,
      Icons.route_rounded,
      const Offset(490, 230),
      40,
      accent,
      counterReveal,
    );

    final cards = _statCards();
    for (var i = 0; i < cards.length; i++) {
      final reveal = Curves.easeOutCubic.transform(
        ((progress - .2 - i * .05) / .36).clamp(0.0, 1.0),
      );
      final rect = Rect.fromLTWH(596, 166 + i * (104 + 12), 640, 104);
      _drawGlassCard(canvas, theme, rect, reveal, radius: 24);
      _drawIcon(
        canvas,
        cards[i].icon,
        Offset(rect.left + 38, rect.center.dy),
        24,
        accent.withValues(alpha: reveal),
      );
      _drawCounter(
        canvas,
        theme,
        cards[i].value,
        reveal,
        Offset(rect.left + 76, rect.top + 18),
        220,
        38,
        color: theme.textPrimary,
      );
      _text(
        canvas,
        cards[i].label,
        Offset(rect.left + 76, rect.top + 66),
        240,
        maxLines: 1,
        style: _bodyStyle(
          theme,
          size: 15,
          weight: FontWeight.w600,
          color: theme.textSecondary.withValues(alpha: reveal),
        ),
      );
    }

    _drawFunFactsCard(
      canvas,
      theme,
      progress,
      const Rect.fromLTWH(596, 514, 640, 150),
      twoColumns: true,
    );
    _drawOverview(canvas, const Rect.fromLTWH(44, 388, 520, 210), progress);

    final closing = Curves.easeOutCubic.transform(
      ((progress - .56) / .26).clamp(0.0, 1.0),
    );
    _text(
      canvas,
      tr('¿Y tu {0}?', [timeline.wrapped.year]),
      Offset(44, _overview.routes.isEmpty ? 558 : 620),
      520,
      align: TextAlign.center,
      style: TextStyle(
        fontFamily: theme.displayFontFamily,
        fontFamilyFallback: [theme.bodyFontFamily],
        fontSize: 38,
        fontWeight: theme.titleWeight,
        color: theme.textPrimary.withValues(alpha: closing),
        letterSpacing: -1,
        height: 1.05,
      ),
    );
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
    double subtitleSize = 22,
  }) {
    final year = timeline.wrapped.year;
    final reveal = Curves.easeOutCubic.transform(
      (progress / .18).clamp(0.0, 1.0),
    );
    _drawKicker(
      canvas,
      theme,
      tr('TU AÑO EN VIAJES'),
      kickerOffset,
      alpha: reveal,
    );
    _text(
      canvas,
      tr('{0} en cifras', [year]),
      titleOffset,
      maxWidth,
      maxLines: 1,
      style: TextStyle(
        fontFamily: theme.displayFontFamily,
        fontFamilyFallback: [theme.bodyFontFamily],
        fontSize: titleSize,
        fontWeight: theme.titleWeight,
        color: theme.textPrimary.withValues(alpha: reveal),
        height: 1.05,
        letterSpacing: -1.2,
      ),
    );
    _text(
      canvas,
      tr('Todo lo que has recorrido este año'),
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
    double radius = 32,
  }) {
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas.drawRRect(
      rrect,
      Paint()..color = theme.textPrimary.withValues(alpha: .075 * reveal),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..color = theme.textPrimary.withValues(alpha: .16 * reveal),
    );
  }

  void _drawFunFactsCard(
    Canvas canvas,
    WrappedVideoTheme theme,
    double progress,
    Rect rect, {
    required bool twoColumns,
  }) {
    final reveal = Curves.easeOutCubic.transform(
      ((progress - .36) / .3).clamp(0.0, 1.0),
    );
    _drawGlassCard(canvas, theme, rect, reveal, radius: 28);
    _text(
      canvas,
      tr('DATOS CURIOSOS'),
      Offset(rect.left + 22, rect.top + 16),
      rect.width - 44,
      style: _bodyStyle(
        theme,
        size: 14,
        weight: FontWeight.w800,
        color: theme.accent.withValues(alpha: reveal),
        letterSpacing: 1.5,
      ),
    );
    final facts = <_StatFact>[
      (
        label: tr('Viaje más largo'),
        value: _funFacts.longestTripKm > 0
            ? '${_funFacts.longestTripLabel} · ${WrappedStats.formatNumber(_funFacts.longestTripKm)} km'
            : _funFacts.longestTripLabel,
        icon: Icons.explore_rounded,
      ),
      (
        label: tr('Mes que más viajaste'),
        value: _funFacts.topMonthName,
        icon: Icons.calendar_month_rounded,
      ),
      (
        label: tr('Vueltas a España'),
        value: _funFacts.spainLapsLabel,
        icon: Icons.loop_rounded,
      ),
      (
        label: tr('Fotos del año'),
        value: _funFacts.photosLabel,
        icon: Icons.photo_library_rounded,
      ),
    ];
    if (twoColumns) {
      final colWidth = (rect.width - 22 * 2 - 14) / 2;
      for (var i = 0; i < facts.length; i++) {
        final col = i % 2;
        final row = i ~/ 2;
        final x = rect.left + 22 + col * (colWidth + 14);
        final y = rect.top + 46 + row * 74;
        _drawFunFact(
          canvas,
          theme,
          facts[i],
          Offset(x, y),
          colWidth,
          reveal,
          compact: true,
        );
      }
    } else {
      final colWidth = (rect.width - 24 * 2 - 12 * 3) / 4;
      for (var i = 0; i < facts.length; i++) {
        final x = rect.left + 24 + i * (colWidth + 12);
        _drawFunFact(
          canvas,
          theme,
          facts[i],
          Offset(x, rect.top + 48),
          colWidth,
          reveal,
          compact: false,
        );
      }
    }
  }

  void _drawFunFact(
    Canvas canvas,
    WrappedVideoTheme theme,
    _StatFact fact,
    Offset offset,
    double width,
    double reveal, {
    required bool compact,
  }) {
    _drawIcon(
      canvas,
      fact.icon,
      offset + const Offset(11, 12),
      compact ? 18 : 16,
      theme.accent.withValues(alpha: reveal),
    );
    _text(
      canvas,
      fact.label.toUpperCase(),
      offset + const Offset(26, 1),
      width - 26,
      maxLines: 1,
      style: _bodyStyle(
        theme,
        size: compact ? 11 : 10.5,
        weight: FontWeight.w700,
        color: theme.textSecondary.withValues(alpha: reveal),
        letterSpacing: .7,
      ),
    );
    _text(
      canvas,
      fact.value,
      offset + Offset(compact ? 4 : 26, compact ? 26 : 24),
      compact ? width : width - 4,
      maxLines: compact ? 2 : 2,
      style: _bodyStyle(
        theme,
        size: compact ? 16 : 14.5,
        weight: FontWeight.w700,
        color: theme.textPrimary.withValues(alpha: reveal),
        height: 1.2,
      ),
    );
  }

  void _drawCounter(
    Canvas canvas,
    WrappedVideoTheme theme,
    int value,
    double reveal,
    Offset offset,
    double maxWidth,
    double fontSize, {
    required Color color,
  }) {
    final safeReveal = reveal.clamp(0.0, 1.0);
    final animated = (value * safeReveal).round().clamp(0, value);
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
        color: color.withValues(alpha: safeReveal),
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
    double size,
    Color color,
    double reveal,
  ) {
    canvas.drawCircle(
      center,
      size * .86,
      Paint()..color = color.withValues(alpha: .13 * reveal),
    );
    canvas.drawCircle(
      center,
      size * .86,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = color.withValues(alpha: .4 * reveal),
    );
    _drawIcon(
      canvas,
      icon,
      center,
      size * .82,
      color.withValues(alpha: reveal),
    );
  }

  // Keep both marks above the scene transforms and crossfades.
  void _paintWatermark(Canvas canvas, WrappedVideoTheme theme, double time) {
    const label = 'Made With Tripply';
    final painter = _watermark ??= _layoutText(
      label,
      _bodyStyle(
        theme,
        size: format.id == 'square' ? 24 : 22,
        weight: FontWeight.w800,
        color: Colors.white,
      ),
      320,
      1,
    );
    final pillHeight = painter.height + 16;
    final iconSize = pillHeight - 10;
    final pillWidth = painter.width + iconSize + 32;
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        width - _pad - pillWidth,
        _kickerOrigin.dy,
        pillWidth,
        pillHeight,
      ),
      Radius.circular(pillHeight / 2),
    );
    canvas.drawRRect(rect, Paint()..color = const Color(0xB3000000));
    canvas.drawRRect(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = const Color(0x66FFFFFF),
    );
    _drawWatermarkIcon(
      canvas,
      Offset(rect.left + 7 + iconSize / 2, rect.center.dy),
      iconSize,
      1,
    );
    painter.paint(canvas, Offset(rect.left + iconSize + 16, rect.top + 8));

    // A slowly drifting interior mark survives a crop of the outer edges.
    final stamp = _interiorWatermark ??= _layoutText(
      label,
      _bodyStyle(
        theme,
        size: 28,
        weight: FontWeight.w800,
        color: const Color(0x70FFFFFF),
      ).copyWith(shadows: _textShadows(blur: 4, alpha: .65)),
      380,
      1,
    );
    final seconds =
        time *
        timeline.duration.inMicroseconds /
        Duration.microsecondsPerSecond;
    final phase = seconds * 2 * math.pi / 12;
    final baseY = format.id == 'landscape' ? .33 : .65;
    canvas.save();
    canvas.translate(
      width * (.5 + .13 * math.sin(phase)),
      height * (baseY + .025 * math.cos(phase)),
    );
    canvas.rotate(-.22);
    const stampIconSize = 40.0;
    const gap = 10.0;
    final left = -(stamp.width + stampIconSize + gap) / 2;
    _drawWatermarkIcon(
      canvas,
      Offset(left + stampIconSize / 2, 0),
      stampIconSize,
      .55,
    );
    stamp.paint(canvas, Offset(left + stampIconSize + gap, -stamp.height / 2));
    canvas.restore();
  }

  void _drawWatermarkIcon(
    Canvas canvas,
    Offset center,
    double size,
    double opacity,
  ) {
    final icon = _appIcon;
    if (icon == null) return;
    final target = Rect.fromCenter(center: center, width: size, height: size);
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(target, Radius.circular(size * .24)),
    );
    canvas.drawImageRect(
      icon,
      Rect.fromLTWH(0, 0, icon.width.toDouble(), icon.height.toDouble()),
      target,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Colors.white.withValues(alpha: opacity),
    );
    canvas.restore();
  }

  List<_StatCard> _statCards() => [
    _StatCard(
      label: tr('Viajes'),
      value: stats.trips,
      icon: Icons.luggage_rounded,
    ),
    _StatCard(
      label: tr('Destinos'),
      value: stats.destinations,
      icon: Icons.place_rounded,
    ),
    _StatCard(
      label: tr('Días de viaje'),
      value: stats.days,
      icon: Icons.calendar_month_rounded,
    ),
  ];

  // -------------------------------------------------------------------------
  // Chrome: grain, vignette and stories progress
  // -------------------------------------------------------------------------

  void _paintVignetteAndGrain(Canvas canvas, double time) {
    final rect = Offset.zero & size;
    final vignette = _vignetteShader ??= RadialGradient(
      center: Alignment.center,
      radius: 1.05,
      colors: [
        Colors.transparent,
        Colors.black.withValues(alpha: .22),
        Colors.black.withValues(alpha: .36),
      ],
      stops: const [.48, .82, 1],
    ).createShader(rect);
    canvas.drawRect(rect, Paint()..shader = vignette);
    final rng = math.Random((time * 100000).round());
    final grainPaint = Paint()..color = Colors.white.withValues(alpha: .035);
    for (var i = 0; i < 95; i++) {
      final x = rng.nextDouble() * width;
      final y = rng.nextDouble() * height;
      final s = .7 + rng.nextDouble() * 1.3;
      canvas.drawRect(Rect.fromLTWH(x, y, s, s), grainPaint);
    }
  }

  void _paintStoryProgress(
    Canvas canvas,
    WrappedVideoTheme theme,
    double time,
  ) {
    final w = width.toDouble();
    final heightBar = 4.0;
    final rect = Rect.fromLTWH(10, 10, w - 20, heightBar);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(2));
    canvas.drawRRect(
      rrect,
      Paint()..color = Colors.black.withValues(alpha: .28),
    );
    final fillWidth = (w - 20) * time.clamp(0.0, 1.0);
    if (fillWidth > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(10, 10, fillWidth, heightBar),
          const Radius.circular(2),
        ),
        Paint()..color = theme.accent,
      );
    }
  }

  // -------------------------------------------------------------------------
  // Shared painting helpers
  // -------------------------------------------------------------------------

  List<Shadow> _textShadows({double blur = 14, double alpha = .5}) => [
    Shadow(
      color: Colors.black.withValues(alpha: alpha),
      blurRadius: blur,
      offset: const Offset(0, 3),
    ),
  ];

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
    return TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textAlign: align,
      maxLines: maxLines,
      ellipsis: '…',
    )..layout(
      minWidth: align == TextAlign.center ? maxWidth : 0,
      maxWidth: maxWidth,
    );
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
    if (alpha <= 0) return;
    final style = _bodyStyle(
      theme,
      size: format.id == 'landscape' ? 14 : 16,
      weight: FontWeight.w800,
      color: theme.accent.withValues(alpha: alpha),
      letterSpacing: 2.1,
    );
    final painter = _layoutText(text, style, 560, 1);
    final padding = EdgeInsets.symmetric(
      horizontal: format.id == 'landscape' ? 12 : 14,
      vertical: format.id == 'landscape' ? 7 : 9,
    );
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
        ..strokeWidth = 1.5
        ..color = theme.accent.withValues(alpha: .45 * alpha),
    );
    painter.paint(
      canvas,
      Offset(offset.dx + padding.left, offset.dy + padding.top),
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

  void _drawPhotoCover(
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
    // Bias the crop slightly upward so faces and heads stay in frame.
    final src = const Alignment(0, -.25).inscribe(fitted.source, source);
    final needsLayer = alpha < .999;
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

  void dispose() {
    _disposed = true;
    _overviewImage?.dispose();
    _overviewImage = null;
    _backgroundShader?.dispose();
    _backgroundShader = null;
    _vignetteShader?.dispose();
    _vignetteShader = null;
    _appIcon?.dispose();
    _appIcon = null;
    _watermark?.dispose();
    _watermark = null;
    _interiorWatermark?.dispose();
    _interiorWatermark = null;
    _globeSurface?.dispose();
    _globeSurface = null;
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

typedef _StatFact = ({String label, String value, IconData icon});

/// Compact date range for the preview and exported video.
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
  if (e.isBefore(s) || s == e) return _singleDate(s, months);
  final language = TripplyLanguages.current.languageCode;
  final startMonth = tr(months[s.month - 1]);
  final endMonth = tr(months[e.month - 1]);
  if (language == 'en' && s.year == e.year) {
    return s.month == e.month
        ? '$startMonth ${s.day}–${e.day}, ${e.year}'
        : '$startMonth ${s.day} – $endMonth ${e.day}, ${e.year}';
  }
  final daySuffix = language == 'de' ? '.' : '';
  if (s.year == e.year && s.month == e.month) {
    return '${s.day}$daySuffix – ${e.day}$daySuffix $endMonth ${e.year}';
  }
  if (s.year == e.year) {
    return '${s.day}$daySuffix $startMonth – ${e.day}$daySuffix $endMonth ${e.year}';
  }
  return '${_singleDate(s, months)} – ${_singleDate(e, months)}';
}

String _singleDate(DateTime date, List<String> months) {
  final month = tr(months[date.month - 1]);
  return switch (TripplyLanguages.current.languageCode) {
    'en' => '$month ${date.day}, ${date.year}',
    'de' => '${date.day}. $month ${date.year}',
    _ => '${date.day} $month ${date.year}',
  };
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
