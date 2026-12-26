import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../trips/trip_route_cleaner.dart';
import '../travel_wrapped.dart';
import '../video/wrapped_video_options.dart';
import '../video/wrapped_video_theme.dart';
import 'journey_renderer.dart';

class PassportStamp {
  const PassportStamp({
    required this.destination,
    required this.dates,
    required this.accent,
  });

  final String destination;
  final String dates;
  final Color accent;
}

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
      PassportStamp(
        destination: routes[i].destinationLabel,
        dates: formatTripDates(
          routes[i].trip.startDate,
          routes[i].trip.endDate,
        ),
        accent: palette[i % palette.length],
      ),
  ];
}

/// Renders the standalone passport stamps summary image (1080x1350 PNG).
class PassportStampsRenderer {
  static const width = 1080;
  static const height = 1350;

  static Future<Uint8List> renderPng(
    TravelWrapped wrapped, {
    WrappedVideoOptions options = const WrappedVideoOptions(),
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    paint(canvas, const Size(width * 1.0, height * 1.0), wrapped, options);
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(width, height);
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        if (data == null) {
          throw StateError('No se pudo generar la imagen de sellos.');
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
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;
    final darkTheme = theme.background.computeLuminance() < .35;
    final paper = darkTheme ? const Color(0xFFF6F0E4) : theme.background;
    final ink = darkTheme ? const Color(0xFF2B2A26) : theme.textPrimary;
    final muted = darkTheme ? const Color(0xFF7A6C5E) : theme.textSecondary;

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
    for (var i = 0; i < 140; i++) {
      final x = ((i * 173.1) % w);
      final y = ((i * 97.3) % h);
      canvas.drawCircle(
        Offset(x, y),
        .8 + (i % 3) * .5,
        Paint()..color = ink.withValues(alpha: .035),
      );
    }
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          colors: [Colors.transparent, Colors.black.withValues(alpha: .12)],
          stops: const [.62, 1],
        ).createShader(rect),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(32, 32, width - 64, height - 64),
        const Radius.circular(34),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..color = theme.accent.withValues(alpha: .55),
    );

    final titleStyle = TextStyle(
      fontFamily: theme.displayFontFamily,
      fontFamilyFallback: [theme.bodyFontFamily],
      fontSize: 62,
      fontWeight: theme.titleWeight,
      color: ink,
      height: 1.05,
      letterSpacing: -1.4,
    );
    final titlePainter = TextPainter(
      text: TextSpan(text: 'Pasaporte viajero', style: titleStyle),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    )..layout(maxWidth: w - 120);
    titlePainter.paint(canvas, Offset((w - titlePainter.width) / 2, 76));
    titlePainter.dispose();

    final subtitleStyle = TextStyle(
      fontFamily: theme.bodyFontFamily,
      fontSize: 21,
      fontWeight: FontWeight.w700,
      color: muted,
      letterSpacing: 3.0,
    );
    final subtitlePainter = TextPainter(
      text: TextSpan(
        text:
            'SELLOS DE ${wrapped.year} · ${wrapped.trips.length} ${wrapped.trips.length == 1 ? 'DESTINO' : 'DESTINOS'}',
        style: subtitleStyle,
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: w - 100);
    subtitlePainter.paint(canvas, Offset((w - subtitlePainter.width) / 2, 158));
    subtitlePainter.dispose();

    final stamps = buildPassportStamps(wrapped, options);
    if (stamps.isNotEmpty) {
      final count = stamps.length;
      final columns = count == 1
          ? 1
          : count <= 4
          ? 2
          : count <= 9
          ? 3
          : 4;
      final rows = (count / columns).ceil();
      const gridLeft = 76.0;
      const gridRight = width - 76.0;
      const gridTop = 232.0;
      const gridBottom = height - 156.0;
      final cellW = (gridRight - gridLeft) / columns;
      final cellH = (gridBottom - gridTop) / rows;
      final maxRadius = math.min(cellW, cellH) * .43;
      for (var i = 0; i < count; i++) {
        final col = i % columns;
        final row = i ~/ columns;
        final cellCenter = Offset(
          gridLeft + cellW * (col + .5),
          gridTop + cellH * (row + .5),
        );
        final rowCount = row == rows - 1
            ? (count - row * columns).clamp(1, columns)
            : columns;
        final rowOffset = (columns - rowCount) * cellW / 2;
        final center = cellCenter + Offset(rowOffset, 0);
        _drawStamp(
          canvas,
          center,
          math.min(maxRadius, 160.0),
          stamps[i],
          theme,
          ink,
          muted,
          angle: (i.isEven ? -1 : 1) * (.085 + (i % 3) * .018),
          index: i,
        );
      }
    }

    final footerStyle = TextStyle(
      fontFamily: theme.bodyFontFamily,
      fontSize: 17,
      fontWeight: FontWeight.w800,
      color: muted.withValues(alpha: .85),
      letterSpacing: 4.0,
    );
    final footerPainter = TextPainter(
      text: TextSpan(text: 'TRIPPLY', style: footerStyle),
      textDirection: TextDirection.ltr,
    )..layout();
    footerPainter.paint(
      canvas,
      Offset((w - footerPainter.width) / 2, height - 92),
    );
    footerPainter.dispose();
    canvas.drawCircle(
      Offset(w / 2, height - 116),
      4,
      Paint()..color = theme.accent,
    );
  }

  static void _drawStamp(
    Canvas canvas,
    Offset center,
    double radius,
    PassportStamp stamp,
    WrappedVideoTheme theme,
    Color ink,
    Color muted, {
    required double angle,
    required int index,
  }) {
    final accent = stamp.accent;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle + (index.isEven ? -.02 : .02));

    // Soft ink halo.
    canvas.drawCircle(
      Offset.zero,
      radius * 1.02,
      Paint()
        ..color = accent.withValues(alpha: .12)
        ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, 12),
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
      const dash = 9.0;
      const gap = 8.0;
      var distance = 0.0;
      final dashPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..color = accent.withValues(alpha: .48);
      while (distance < metric.length) {
        final end = math.min(metric.length, distance + dash);
        canvas.drawPath(metric.extractPath(distance, end), dashPaint);
        distance += dash + gap;
      }
    }

    final iconPainter = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(Icons.flight_takeoff_rounded.codePoint),
        style: TextStyle(
          fontFamily: Icons.flight_takeoff_rounded.fontFamily,
          package: Icons.flight_takeoff_rounded.fontPackage,
          fontSize: radius * .28,
          color: accent,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    iconPainter.paint(canvas, Offset(-iconPainter.width / 2, -radius * .63));
    iconPainter.dispose();

    final topStyle = TextStyle(
      fontFamily: theme.bodyFontFamily,
      fontSize: radius * .105,
      fontWeight: FontWeight.w800,
      color: accent.withValues(alpha: .88),
      letterSpacing: 2.2,
    );
    final topPainter = TextPainter(
      text: TextSpan(text: 'TRIPPLY · ENTRADA', style: topStyle),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: radius * 1.4);
    topPainter.paint(canvas, Offset(-topPainter.width / 2, -radius * .35));
    topPainter.dispose();

    final name = stamp.destination.toUpperCase();
    var nameSize = radius * .24;
    if (name.length > 12) nameSize = radius * .18;
    if (name.length > 20) nameSize = radius * .145;
    final nameStyle = TextStyle(
      fontFamily: theme.displayFontFamily,
      fontFamilyFallback: [theme.bodyFontFamily],
      fontSize: nameSize,
      fontWeight: theme.titleWeight,
      color: accent,
      height: 1.05,
      letterSpacing: -.4,
    );
    final namePainter = TextPainter(
      text: TextSpan(text: name, style: nameStyle),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      maxLines: 2,
      ellipsis: '…',
    )..layout(minWidth: radius * 1.44, maxWidth: radius * 1.44);
    namePainter.paint(canvas, Offset(-radius * .72, -radius * .24));
    namePainter.dispose();

    final dateStyle = TextStyle(
      fontFamily: theme.bodyFontFamily,
      fontSize: radius * .115,
      fontWeight: FontWeight.w700,
      color: ink.withValues(alpha: .82),
    );
    final datePainter = TextPainter(
      text: TextSpan(text: stamp.dates, style: dateStyle),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      maxLines: 2,
      ellipsis: '…',
    )..layout(minWidth: radius * 1.4, maxWidth: radius * 1.4);
    datePainter.paint(canvas, Offset(-radius * .7, radius * .34));
    datePainter.dispose();

    final bottomStyle = TextStyle(
      fontFamily: theme.bodyFontFamily,
      fontSize: radius * .085,
      fontWeight: FontWeight.w800,
      color: muted.withValues(alpha: .78),
      letterSpacing: 2.0,
    );
    final bottomPainter = TextPainter(
      text: TextSpan(text: 'RECUERDO OFICIAL', style: bottomStyle),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: radius * 1.3);
    bottomPainter.paint(canvas, Offset(-bottomPainter.width / 2, radius * .56));
    bottomPainter.dispose();
    canvas.restore();
  }
}
