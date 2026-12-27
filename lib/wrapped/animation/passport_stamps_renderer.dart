import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../trips/trip_route_cleaner.dart';
import '../travel_wrapped.dart';
import '../video/wrapped_video_format.dart';
import '../video/wrapped_video_options.dart';
import '../video/wrapped_video_theme.dart';
import 'journey_renderer.dart';
import '../../l10n/tripply_strings.dart';

enum PassportStampTextMode { full, compact, summary }

class PassportStamp {
  const PassportStamp({
    required this.destination,
    required this.dates,
    required this.shortDates,
    required this.accent,
    this.importance = 0,
  });

  final String destination;
  final String dates;

  /// Month + year fallback used when a stamp is too small for full dates.
  final String shortDates;
  final Color accent;
  final int importance;
}

const _monthAbbr = [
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

List<PassportStamp> buildPassportStamps(
  TravelWrapped wrapped,
  WrappedVideoOptions options,
) {
  final routes = buildTripRoutes(wrapped);
  final theme = options.theme;
  final palette = <Color>[
    theme.accent,
    const Color(0xFF2FB8B0),
    const Color(0xFFE7B33C),
    const Color(0xFF9B7BE6),
    const Color(0xFFE8627A),
    const Color(0xFF6FA8DC),
  ];
  return [
    for (var i = 0; i < routes.length; i++)
      () {
        final route = routes[i];
        final trip = route.trip;
        final start = DateTime.utc(
          trip.startDate.year,
          trip.startDate.month,
          trip.startDate.day,
        );
        final end = DateTime.utc(
          trip.endDate.year,
          trip.endDate.month,
          trip.endDate.day,
        );
        final days = end.difference(start).inDays + 1;
        final photos = trip.includedPhotoIds.length;
        final importance =
            photos * 4 +
            (days < 1 ? 1 : days) * 2 +
            (route.distanceKm / 100).round();
        return PassportStamp(
          destination: route.destinationLabel,
          dates: formatTripDates(trip.startDate, trip.endDate),
          shortDates:
              '${_monthAbbr[trip.startDate.month - 1]} ${trip.startDate.year}',
          accent: palette[i % palette.length],
          importance: importance,
        );
      }(),
  ];
}

/// A stamp placed on the summary image. All geometry is in output pixels, so
/// the preview (same PNG bytes) and the exported image are identical.
class PassportStampPlacement {
  const PassportStampPlacement({
    required this.center,
    required this.radius,
    required this.visualRadius,
    required this.bounds,
    required this.rotation,
    required this.textMode,
    this.stamp,
    this.overflowCount = 0,
  });

  final Offset center;

  /// Radius of the outer stamp ring.
  final double radius;

  /// Radius including the soft halo, used for bounds and collision checks.
  final double visualRadius;
  final Rect bounds;

  /// Radians. Kept small for a subtle stamped effect.
  final double rotation;
  final PassportStampTextMode textMode;
  final PassportStamp? stamp;

  /// Number of destinations represented by a "+N destinos más" stamp.
  final int overflowCount;

  bool get isOverflow => overflowCount > 0;

  String get overflowLabel {
    final n = overflowCount;
    return '+$n ${n == 1 ? tr('destino más') : tr('destinos más')}';
  }
}

/// Resolution-independent layout of the passport stamps image.
class PassportStampsLayout {
  const PassportStampsLayout({
    required this.canvasSize,
    required this.unit,
    required this.safeRect,
    required this.gridRect,
    required this.placements,
    required this.totalStamps,
    required this.shownStamps,
    required this.overflowCount,
    required this.columns,
    required this.rows,
  });

  static const maxRotation = .10;
  static const _safeInset = 28.0;
  static const _sideMargin = 58.0;
  static const _headerBottom = 196.0;
  static const _footerReserve = 130.0;
  static const _gridFill = .41;
  static const _visualMargin = 1.08;
  static const _maxRadius = 310.0;
  static const _minLegibleRadius = 94.0;
  static const _fullDetailRadius = 112.0;

  final Size canvasSize;
  final double unit;
  final Rect safeRect;
  final Rect gridRect;
  final List<PassportStampPlacement> placements;
  final int totalStamps;
  final int shownStamps;
  final int overflowCount;
  final int columns;
  final int rows;

  double get titleFontSize => 58 * unit;
  double get subtitleFontSize => 19 * unit;
  double get footerFontSize => 17 * unit;
  Offset get titleOffset =>
      Offset(safeRect.left + 32 * unit, safeRect.top + 24 * unit);
  double get gridTop => gridRect.top;
}

class _GridSolution {
  const _GridSolution(this.radius, this.columns, this.rows);

  final double radius;
  final int columns;
  final int rows;
}

PassportStampsLayout buildPassportStampsLayout({
  required Size canvasSize,
  required List<PassportStamp> stamps,
  required WrappedVideoOptions options,
  int seed = 0,
}) {
  final w = canvasSize.width;
  final h = canvasSize.height;
  final u = math.min(w, h) / 1080.0;
  final safeRect = Rect.fromLTRB(
    PassportStampsLayout._safeInset * u,
    PassportStampsLayout._safeInset * u,
    w - PassportStampsLayout._safeInset * u,
    h - PassportStampsLayout._safeInset * u,
  );
  final gridRect = Rect.fromLTRB(
    PassportStampsLayout._sideMargin * u,
    PassportStampsLayout._headerBottom * u,
    w - PassportStampsLayout._sideMargin * u,
    h - PassportStampsLayout._footerReserve * u,
  );
  final maxRadius = PassportStampsLayout._maxRadius * u;
  final minLegible = PassportStampsLayout._minLegibleRadius * u;
  final fullDetail = PassportStampsLayout._fullDetailRadius * u;

  _GridSolution bestFor(int slots) {
    var best = const _GridSolution(0, 1, 1);
    final maxColumns = math.min(slots, 12);
    for (var cols = 1; cols <= maxColumns; cols++) {
      final rows = (slots / cols).ceil();
      final cellW = gridRect.width / cols;
      final cellH = gridRect.height / rows;
      var radius = math.min(cellW, cellH) * PassportStampsLayout._gridFill;
      if (radius > maxRadius) radius = maxRadius;
      if (radius > best.radius + .001) {
        best = _GridSolution(radius, cols, rows);
      }
    }
    return best;
  }

  if (stamps.isEmpty) {
    return PassportStampsLayout(
      canvasSize: canvasSize,
      unit: u,
      safeRect: safeRect,
      gridRect: gridRect,
      placements: const [],
      totalStamps: 0,
      shownStamps: 0,
      overflowCount: 0,
      columns: 0,
      rows: 0,
    );
  }

  var slots = stamps.length;
  if (bestFor(stamps.length).radius < minLegible) {
    int? fitted;
    for (var candidate = stamps.length - 1; candidate >= 2; candidate--) {
      if (bestFor(candidate).radius >= minLegible) {
        fitted = candidate;
        break;
      }
    }
    slots = fitted ?? math.min(stamps.length, 2);
  }
  final solution = bestFor(slots);
  final needsOverflow = slots < stamps.length;
  final realCount = needsOverflow ? math.max(1, slots - 1) : stamps.length;
  final overflowCount = stamps.length - realCount;

  final selected = needsOverflow ? _selectImportant(stamps, realCount) : stamps;
  final cellW = gridRect.width / solution.columns;
  final cellH = gridRect.height / solution.rows;
  final rng = math.Random(seed);
  final placements = <PassportStampPlacement>[];
  final visualRadius = solution.radius * PassportStampsLayout._visualMargin;
  final mode = solution.radius >= fullDetail
      ? PassportStampTextMode.full
      : PassportStampTextMode.compact;

  for (var i = 0; i < slots; i++) {
    final row = i ~/ solution.columns;
    final col = i % solution.columns;
    final rowCount = math.min(solution.columns, slots - row * solution.columns);
    final rowWidth = rowCount * cellW;
    final rowLeft = gridRect.left + (gridRect.width - rowWidth) / 2;
    final center = Offset(
      rowLeft + (col + .5) * cellW,
      gridRect.top + (row + .5) * cellH,
    );
    final rotation =
        (rng.nextDouble() * 2 - 1) * PassportStampsLayout.maxRotation;
    final isOverflow = needsOverflow && i == slots - 1;
    placements.add(
      PassportStampPlacement(
        center: center,
        radius: solution.radius,
        visualRadius: visualRadius,
        bounds: Rect.fromCircle(center: center, radius: visualRadius),
        rotation: rotation,
        textMode: isOverflow ? PassportStampTextMode.summary : mode,
        stamp: isOverflow ? null : selected[i],
        overflowCount: isOverflow ? overflowCount : 0,
      ),
    );
  }

  return PassportStampsLayout(
    canvasSize: canvasSize,
    unit: u,
    safeRect: safeRect,
    gridRect: gridRect,
    placements: List.unmodifiable(placements),
    totalStamps: stamps.length,
    shownStamps: realCount,
    overflowCount: overflowCount,
    columns: solution.columns,
    rows: solution.rows,
  );
}

List<PassportStamp> _selectImportant(List<PassportStamp> stamps, int count) {
  final indexed = [
    for (var i = 0; i < stamps.length; i++) (index: i, stamp: stamps[i]),
  ];
  indexed.sort((a, b) {
    final byImportance = b.stamp.importance.compareTo(a.stamp.importance);
    return byImportance != 0 ? byImportance : a.index.compareTo(b.index);
  });
  final chosen = indexed.take(count).toList()
    ..sort((a, b) => a.index.compareTo(b.index));
  return [for (final item in chosen) item.stamp];
}

int passportStampsSeed(TravelWrapped wrapped) {
  var seed = wrapped.year * 7919;
  for (final code in wrapped.id.codeUnits) {
    seed = (seed * 31 + code) & 0x7fffffff;
  }
  return seed;
}

/// Renders the standalone passport stamps summary image.
class PassportStampsRenderer {
  static const int _shortSide = 1080;

  static Size sizeForFormat(WrappedVideoFormat format) => switch (format.id) {
    'square' => const Size(_shortSide * 1.0, _shortSide * 1.0),
    'landscape' => const Size(1920, _shortSide * 1.0),
    _ => const Size(_shortSide * 1.0, 1920),
  };

  static Future<Uint8List> renderPng(
    TravelWrapped wrapped, {
    WrappedVideoOptions options = const WrappedVideoOptions(),
  }) async {
    final size = sizeForFormat(options.format);
    final width = size.width.round();
    final height = size.height.round();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    paint(canvas, Size(width.toDouble(), height.toDouble()), wrapped, options);
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(width, height);
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        if (data == null) {
          throw StateError(tr('No se pudo generar la imagen de sellos.'));
        }
        return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      } finally {
        image.dispose();
      }
    } finally {
      picture.dispose();
    }
  }

  static void paint(
    Canvas canvas,
    Size size,
    TravelWrapped wrapped,
    WrappedVideoOptions options,
  ) {
    final theme = options.theme;
    final stamps = buildPassportStamps(wrapped, options);
    final layout = buildPassportStampsLayout(
      canvasSize: size,
      stamps: stamps,
      options: options,
      seed: passportStampsSeed(wrapped),
    );
    final u = layout.unit;
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;
    final darkTheme = theme.background.computeLuminance() < .35;
    final paper = darkTheme
        ? Color.lerp(const Color(0xFFF6F0E4), theme.background, .12)!
        : theme.background;
    final ink = darkTheme ? const Color(0xFF2B2A26) : theme.textPrimary;
    final muted = darkTheme
        ? Color.lerp(const Color(0xFF7A6C5E), theme.textSecondary, .25)!
        : theme.textSecondary;

    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            paper,
            Color.lerp(paper, theme.accentSoft, .22)!,
            Color.lerp(paper, theme.accent, .10)!,
          ],
        ).createShader(rect),
    );
    // Subtle paper texture and vignette.
    final dotPaint = Paint()..color = ink.withValues(alpha: .035);
    for (var i = 0; i < 140; i++) {
      final x = ((i * 173.1) % w);
      final y = ((i * 97.3) % h);
      canvas.drawCircle(Offset(x, y), (.8 + (i % 3) * .5) * u, dotPaint);
    }
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          colors: [Colors.transparent, Colors.black.withValues(alpha: .12)],
          stops: const [.62, 1],
        ).createShader(rect),
    );
    final borderInset = 28 * u;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          borderInset,
          borderInset,
          w - borderInset * 2,
          h - borderInset * 2,
        ),
        Radius.circular(34 * u),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4 * u
        ..color = theme.accent.withValues(alpha: .55),
    );

    final titleStyle = TextStyle(
      fontFamily: theme.displayFontFamily,
      fontFamilyFallback: [theme.bodyFontFamily],
      fontSize: layout.titleFontSize,
      fontWeight: theme.titleWeight,
      color: ink,
      height: 1.05,
      letterSpacing: -1.4 * u,
    );
    final titlePainter = TextPainter(
      text: TextSpan(text: tr('Pasaporte viajero'), style: titleStyle),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    )..layout(maxWidth: w - 120 * u);
    titlePainter.paint(canvas, Offset((w - titlePainter.width) / 2, 52 * u));
    titlePainter.dispose();

    final subtitleStyle = TextStyle(
      fontFamily: theme.bodyFontFamily,
      fontSize: layout.subtitleFontSize,
      fontWeight: FontWeight.w700,
      color: muted,
      letterSpacing: 3.0 * u,
    );
    final totalTrips = stamps.isEmpty ? wrapped.trips.length : stamps.length;
    final subtitlePainter = TextPainter(
      text: TextSpan(
        text: tr('SELLOS DE {0} · {1} {2}', [
          wrapped.year,
          totalTrips,
          totalTrips == 1 ? tr('DESTINO') : tr('DESTINOS'),
        ]),
        style: subtitleStyle,
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: w - 100 * u);
    subtitlePainter.paint(
      canvas,
      Offset((w - subtitlePainter.width) / 2, 132 * u),
    );
    subtitlePainter.dispose();

    for (final placement in layout.placements) {
      _drawStamp(canvas, placement, theme, ink, u);
    }

    final footerStyle = TextStyle(
      fontFamily: theme.bodyFontFamily,
      fontSize: layout.footerFontSize,
      fontWeight: FontWeight.w800,
      color: muted.withValues(alpha: .85),
      letterSpacing: 4.0 * u,
    );
    final footerPainter = TextPainter(
      text: TextSpan(text: 'TRIPPLY', style: footerStyle),
      textDirection: TextDirection.ltr,
    )..layout();
    footerPainter.paint(
      canvas,
      Offset((w - footerPainter.width) / 2, h - 74 * u),
    );
    footerPainter.dispose();
    canvas.drawCircle(
      Offset(w / 2, h - 94 * u),
      4 * u,
      Paint()..color = theme.accent,
    );
  }

  static void _drawStamp(
    Canvas canvas,
    PassportStampPlacement placement,
    WrappedVideoTheme theme,
    Color ink,
    double u,
  ) {
    final stamp = placement.stamp;
    final accent = stamp?.accent ?? theme.accent;
    final radius = placement.radius;
    final scale = radius / 160.0;
    canvas.save();
    canvas.translate(placement.center.dx, placement.center.dy);
    canvas.rotate(placement.rotation);

    // Soft ink halo.
    canvas.drawCircle(
      Offset.zero,
      radius * 1.02,
      Paint()
        ..color = accent.withValues(alpha: .12)
        ..maskFilter = ui.MaskFilter.blur(
          ui.BlurStyle.normal,
          math.max(1.5, 12 * scale),
        ),
    );
    canvas.drawCircle(
      Offset.zero,
      radius,
      Paint()..color = Colors.white.withValues(alpha: .28),
    );
    // Double outer rings.
    canvas.drawCircle(
      Offset.zero,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = radius * .055
        ..color = accent.withValues(alpha: .9),
    );
    canvas.drawCircle(
      Offset.zero,
      radius * .9,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = radius * .02
        ..color = accent.withValues(alpha: .75),
    );
    // Dashed ring.
    final dashed = Path()
      ..addOval(Rect.fromCircle(center: Offset.zero, radius: radius * .8));
    final metric = dashed.computeMetrics().firstOrNull;
    if (metric != null) {
      final dash = math.max(2.5, radius * .06);
      final gap = math.max(2.2, radius * .05);
      var distance = 0.0;
      final dashPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.1, radius * .016)
        ..color = accent.withValues(alpha: .48);
      while (distance < metric.length) {
        final end = math.min(metric.length, distance + dash);
        canvas.drawPath(metric.extractPath(distance, end), dashPaint);
        distance += dash + gap;
      }
    }

    if (placement.isOverflow) {
      _drawOverflowText(canvas, placement, theme, accent, ink, u);
      canvas.restore();
      return;
    }

    final iconSize = radius * .25;
    final iconPainter = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(Icons.flight_takeoff_rounded.codePoint),
        style: TextStyle(
          fontFamily: Icons.flight_takeoff_rounded.fontFamily,
          package: Icons.flight_takeoff_rounded.fontPackage,
          fontSize: iconSize,
          color: accent,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    iconPainter.paint(
      canvas,
      Offset(-iconPainter.width / 2, -radius * .58 - iconPainter.height / 2),
    );
    iconPainter.dispose();

    final name = stamp!.destination.toUpperCase();
    var nameSize = radius * .25;
    if (name.length > 12) nameSize = radius * .18;
    if (name.length > 20) nameSize = radius * .145;
    final nameStyle = TextStyle(
      fontFamily: theme.displayFontFamily,
      fontFamilyFallback: [theme.bodyFontFamily],
      fontSize: nameSize,
      fontWeight: theme.titleWeight,
      color: accent,
      height: 1.04,
      letterSpacing: -.3 * scale,
    );
    final namePainter = TextPainter(
      text: TextSpan(text: name, style: nameStyle),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      maxLines: 2,
      ellipsis: '…',
    )..layout(minWidth: radius * 1.42, maxWidth: radius * 1.42);
    namePainter.paint(
      canvas,
      Offset(-radius * .71, -radius * .12 - namePainter.height / 2),
    );
    namePainter.dispose();

    final compact = placement.textMode == PassportStampTextMode.compact;
    final dateText = compact ? stamp.shortDates : stamp.dates;
    final dateSize = radius * (compact ? .145 : .12);
    final dateStyle = TextStyle(
      fontFamily: theme.bodyFontFamily,
      fontSize: math.max(dateSize, 12.0 * u),
      fontWeight: FontWeight.w700,
      color: ink.withValues(alpha: .84),
      height: 1.08,
    );
    final datePainter = TextPainter(
      text: TextSpan(text: dateText, style: dateStyle),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      maxLines: compact ? 1 : 2,
      ellipsis: '…',
    )..layout(minWidth: radius * 1.36, maxWidth: radius * 1.36);
    datePainter.paint(
      canvas,
      Offset(-radius * .68, radius * .38 - datePainter.height / 2),
    );
    datePainter.dispose();
    canvas.restore();
  }

  static void _drawOverflowText(
    Canvas canvas,
    PassportStampPlacement placement,
    WrappedVideoTheme theme,
    Color accent,
    Color ink,
    double u,
  ) {
    final radius = placement.radius;
    final countText = '+${placement.overflowCount}';
    final countStyle = TextStyle(
      fontFamily: theme.displayFontFamily,
      fontFamilyFallback: [theme.bodyFontFamily],
      fontSize: math.max(radius * .52, 22 * u),
      fontWeight: FontWeight.w800,
      color: accent,
      height: 1,
      letterSpacing: -.5 * u,
    );
    final countPainter = TextPainter(
      text: TextSpan(text: countText, style: countStyle),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    )..layout(minWidth: radius * 1.36, maxWidth: radius * 1.36);
    countPainter.paint(canvas, Offset(-radius * .68, -radius * .32));
    countPainter.dispose();

    final label = placement.overflowCount == 1
        ? tr('destino más')
        : tr('destinos más');
    final labelStyle = TextStyle(
      fontFamily: theme.bodyFontFamily,
      fontSize: math.max(radius * .145, 11.5 * u),
      fontWeight: FontWeight.w700,
      color: ink.withValues(alpha: .84),
      height: 1.12,
    );
    final labelPainter = TextPainter(
      text: TextSpan(text: label, style: labelStyle),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      maxLines: 2,
      ellipsis: '…',
    )..layout(minWidth: radius * 1.36, maxWidth: radius * 1.36);
    labelPainter.paint(canvas, Offset(-radius * .68, radius * .20));
    labelPainter.dispose();
  }
}
