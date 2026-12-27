import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'video/wrapped_video_style.dart';
import 'video/wrapped_video_theme.dart';

/// Lightweight vector preview for a style. It never touches gallery photos,
/// the world map or a video renderer: just a few shapes animated from a single
/// externally owned progress value.
class GenericStylePreview extends StatelessWidget {
  const GenericStylePreview({
    super.key,
    required this.styleId,
    required this.progress,
  });

  final String styleId;
  final double progress;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: CustomPaint(
          painter: _GenericStylePainter(
            styleId: wrappedVideoStyleById(styleId).id,
            progress: progress,
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _GenericStylePainter extends CustomPainter {
  const _GenericStylePainter({required this.styleId, required this.progress});

  final String styleId;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final style = wrappedVideoStyleById(styleId);
    final theme = wrappedVideoThemeById(style.recommendedThemeId);
    final map = wrappedVideoMapStyleById(style.recommendedMapStyleId);
    final angle = progress.clamp(0.0, 1.0) * 2 * math.pi;
    switch (style.id) {
      case 'polaroid':
        _paintPolaroid(canvas, size, theme, map, angle);
      case 'darkMap':
        _paintDarkMap(canvas, size, theme, map, angle);
      default:
        _paintCinematic(canvas, size, theme, map, angle);
    }
  }

  void _paintCinematic(
    Canvas canvas,
    Size size,
    WrappedVideoTheme theme,
    WrappedVideoMapStyle map,
    double angle,
  ) {
    final w = size.width;
    final h = size.height;
    final wave = math.sin(angle);
    canvas.save();
    canvas.clipRect(Offset.zero & size);

    final scale = 1.06 + .04 * wave;
    canvas.save();
    canvas.translate(w / 2, h / 2);
    canvas.scale(scale);
    canvas.translate(-w / 2, -h / 2);
    canvas.translate(wave * w * .025, 0);

    final sky = Rect.fromLTWH(-w * .1, -h * .1, w * 1.2, h * 1.1);
    canvas.drawRect(
      sky,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(theme.accentSoft, Colors.white, .25)!,
            theme.accent,
            theme.background,
          ],
        ).createShader(sky),
    );
    canvas.drawCircle(
      Offset(w * .67, h * .30),
      w * .30,
      Paint()..color = theme.accentSoft.withValues(alpha: .20),
    );
    canvas.drawCircle(
      Offset(w * .67, h * .30),
      w * .14,
      Paint()..color = Color.lerp(theme.accentSoft, Colors.white, .4)!,
    );

    final far = Path()
      ..moveTo(-w * .1, h * .64)
      ..lineTo(w * .18, h * .46)
      ..lineTo(w * .38, h * .60)
      ..lineTo(w * .57, h * .49)
      ..lineTo(w * .85, h * .64)
      ..lineTo(w * 1.1, h * .55)
      ..lineTo(w * 1.1, h * .82)
      ..lineTo(-w * .1, h * .82)
      ..close();
    canvas.drawPath(
      far,
      Paint()..color = Color.lerp(theme.background, theme.land, .35)!,
    );

    final water = Rect.fromLTWH(-w * .1, h * .62, w * 1.2, h * .5);
    canvas.drawRect(
      water,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [map.ocean, theme.backgroundDeep],
        ).createShader(water),
    );
    for (var i = 0; i < 4; i++) {
      final y = h * (.67 + i * .045);
      final width = w * (.28 - i * .04) * (1 + .08 * wave);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(w * .67 + wave * w * .01, y),
            width: width,
            height: h * .008,
          ),
          const Radius.circular(2),
        ),
        Paint()..color = theme.accentSoft.withValues(alpha: .5 - i * .09),
      );
    }

    final near = Path()
      ..moveTo(-w * .1, h * .78)
      ..quadraticBezierTo(w * .2, h * .67, w * .45, h * .79)
      ..quadraticBezierTo(w * .72, h * .70, w * 1.1, h * .80)
      ..lineTo(w * 1.1, h * 1.1)
      ..lineTo(-w * .1, h * 1.1)
      ..close();
    canvas.drawPath(
      near,
      Paint()..color = theme.backgroundDeep.withValues(alpha: .92),
    );
    canvas.restore();

    final overlay = Rect.fromLTWH(0, h * .55, w, h * .45);
    canvas.drawRect(
      overlay,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black.withValues(alpha: .62)],
        ).createShader(overlay),
    );
    _drawBar(
      canvas,
      Rect.fromLTWH(w * .12, h * .86, w * .50, h * .045),
      Colors.white.withValues(alpha: .92),
    );
    _drawBar(
      canvas,
      Rect.fromLTWH(w * .12, h * .925, w * .33, h * .028),
      Colors.white.withValues(alpha: .65),
    );
    _drawStoryProgress(canvas, w, h, theme.accentSoft);
    canvas.restore();
  }

  void _paintPolaroid(
    Canvas canvas,
    Size size,
    WrappedVideoTheme theme,
    WrappedVideoMapStyle map,
    double angle,
  ) {
    final w = size.width;
    final h = size.height;
    final wave = math.sin(angle);
    final lift = math.cos(angle);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final background = Rect.fromLTWH(0, 0, w, h);
    canvas.drawRect(
      background,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(map.land, theme.background, .22)!,
            Color.lerp(theme.backgroundDeep, map.shore, .18)!,
          ],
        ).createShader(background),
    );
    final dotPaint = Paint()..color = theme.shore.withValues(alpha: .16);
    for (var i = 0; i < 18; i++) {
      canvas.drawCircle(
        Offset((((i * 37) % 100) / 100) * w, (((i * 61) % 100) / 100) * h),
        1.1,
        dotPaint,
      );
    }

    _drawPolaroidCard(
      canvas,
      center: Offset(w * (.40 + .015 * wave), h * (.37 - .012 * lift)),
      width: w * .62,
      height: h * .50,
      rotation: -.12 + .03 * wave,
      theme: theme,
      map: map,
      variant: 0,
    );
    _drawPolaroidCard(
      canvas,
      center: Offset(w * (.58 - .015 * wave), h * (.64 + .012 * lift)),
      width: w * .62,
      height: h * .50,
      rotation: .10 - .03 * wave,
      theme: theme,
      map: map,
      variant: 1,
    );
    _drawStoryProgress(canvas, w, h, theme.accent);
    canvas.restore();
  }

  void _drawPolaroidCard(
    Canvas canvas, {
    required Offset center,
    required double width,
    required double height,
    required double rotation,
    required WrappedVideoTheme theme,
    required WrappedVideoMapStyle map,
    required int variant,
  }) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(rotation);
    final card = Rect.fromCenter(
      center: Offset.zero,
      width: width,
      height: height,
    );
    final cardRRect = RRect.fromRectAndRadius(
      card,
      Radius.circular(width * .08),
    );
    canvas.drawRRect(
      cardRRect.shift(Offset(width * .03, height * .025)),
      Paint()..color = Colors.black.withValues(alpha: .18),
    );
    canvas.drawRRect(cardRRect, Paint()..color = const Color(0xFFFFFBF4));
    final pad = width * .09;
    final photo = Rect.fromLTWH(
      -width / 2 + pad,
      -height / 2 + pad,
      width - pad * 2,
      height * .66,
    );
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(photo, Radius.circular(width * .04)),
    );
    canvas.drawRect(
      photo,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: variant == 0
              ? [
                  Color.lerp(theme.accentSoft, Colors.white, .25)!,
                  theme.accent,
                  theme.ocean,
                ]
              : [map.ocean, map.shore, map.land],
        ).createShader(photo),
    );
    canvas.drawCircle(
      Offset(photo.right - photo.width * .25, photo.top + photo.height * .24),
      photo.width * .12,
      Paint()..color = Colors.white.withValues(alpha: .88),
    );
    final hill = Path()
      ..moveTo(photo.left, photo.bottom)
      ..lineTo(photo.left + photo.width * .30, photo.top + photo.height * .54)
      ..lineTo(photo.left + photo.width * .55, photo.bottom)
      ..lineTo(photo.left + photo.width * .76, photo.top + photo.height * .62)
      ..lineTo(photo.right, photo.bottom)
      ..close();
    canvas.drawPath(
      hill,
      Paint()
        ..color = (variant == 0 ? theme.land : map.ocean).withValues(alpha: .9),
    );
    canvas.restore();
    _drawBar(
      canvas,
      Rect.fromLTWH(
        -width / 2 + pad,
        height / 2 - pad - height * .11,
        width * .52,
        height * .035,
      ),
      theme.textSecondary.withValues(alpha: .55),
    );
    _drawBar(
      canvas,
      Rect.fromLTWH(
        -width / 2 + pad,
        height / 2 - pad - height * .055,
        width * .34,
        height * .025,
      ),
      theme.textSecondary.withValues(alpha: .35),
    );
    canvas.drawRect(
      Rect.fromCenter(
        center: Offset(0, -height / 2 + pad * .2),
        width: width * .28,
        height: height * .055,
      ),
      Paint()..color = theme.accentSoft.withValues(alpha: .75),
    );
    canvas.restore();
  }

  void _paintDarkMap(
    Canvas canvas,
    Size size,
    WrappedVideoTheme theme,
    WrappedVideoMapStyle map,
    double angle,
  ) {
    final w = size.width;
    final h = size.height;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final background = Rect.fromLTWH(0, 0, w, h);
    canvas.drawRect(
      background,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [theme.background, theme.backgroundDeep],
        ).createShader(background),
    );

    final mapRect = Rect.fromLTWH(w * .07, h * .07, w * .86, h * .58);
    final mapRRect = RRect.fromRectAndRadius(mapRect, Radius.circular(w * .10));
    canvas.save();
    canvas.clipRRect(mapRRect);
    canvas.drawRect(
      mapRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [map.ocean, Color.lerp(map.ocean, Colors.black, .35)!],
        ).createShader(mapRect),
    );
    final gridPaint = Paint()
      ..color = map.grid
      ..strokeWidth = .8;
    for (var i = 1; i < 4; i++) {
      final x = mapRect.left + mapRect.width * i / 4;
      canvas.drawLine(
        Offset(x, mapRect.top),
        Offset(x, mapRect.bottom),
        gridPaint,
      );
      final y = mapRect.top + mapRect.height * i / 4;
      canvas.drawLine(
        Offset(mapRect.left, y),
        Offset(mapRect.right, y),
        gridPaint,
      );
    }
    final landPaint = Paint()..color = map.land;
    final landLeft = Path()
      ..moveTo(mapRect.left - 4, mapRect.top + mapRect.height * .25)
      ..cubicTo(
        mapRect.left + mapRect.width * .18,
        mapRect.top + mapRect.height * .12,
        mapRect.left + mapRect.width * .30,
        mapRect.top + mapRect.height * .34,
        mapRect.left + mapRect.width * .22,
        mapRect.top + mapRect.height * .53,
      )
      ..cubicTo(
        mapRect.left + mapRect.width * .14,
        mapRect.top + mapRect.height * .68,
        mapRect.left - 2,
        mapRect.top + mapRect.height * .62,
        mapRect.left - 4,
        mapRect.top + mapRect.height * .25,
      )
      ..close();
    canvas.drawPath(landLeft, landPaint);
    final landRight = Path()
      ..moveTo(mapRect.right + 4, mapRect.top + mapRect.height * .42)
      ..cubicTo(
        mapRect.left + mapRect.width * .76,
        mapRect.top + mapRect.height * .38,
        mapRect.left + mapRect.width * .62,
        mapRect.top + mapRect.height * .62,
        mapRect.left + mapRect.width * .74,
        mapRect.top + mapRect.height * .80,
      )
      ..cubicTo(
        mapRect.left + mapRect.width * .86,
        mapRect.top + mapRect.height * .90,
        mapRect.right + 4,
        mapRect.top + mapRect.height * .82,
        mapRect.right + 4,
        mapRect.top + mapRect.height * .42,
      )
      ..close();
    canvas.drawPath(landRight, landPaint);

    final start = Offset(
      mapRect.left + mapRect.width * .28,
      mapRect.top + mapRect.height * .62,
    );
    final end = Offset(
      mapRect.left + mapRect.width * .72,
      mapRect.top + mapRect.height * .30,
    );
    final route = Path()
      ..moveTo(start.dx, start.dy)
      ..cubicTo(
        mapRect.left + mapRect.width * .40,
        mapRect.top + mapRect.height * .28,
        mapRect.left + mapRect.width * .58,
        mapRect.top + mapRect.height * .68,
        end.dx,
        end.dy,
      );
    final metric = route.computeMetrics().first;
    canvas.drawPath(
      route,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * .025
        ..strokeCap = StrokeCap.round
        ..color = map.routeBase,
    );
    final reveal = (.5 - .5 * math.cos(angle)).clamp(.05, .95);
    final drawn = metric.extractPath(0, metric.length * (.18 + .82 * reveal));
    canvas.drawPath(
      drawn,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * .020
        ..strokeCap = StrokeCap.round
        ..color = theme.accent,
    );
    final tangent = metric.getTangentForOffset(metric.length * reveal);
    if (tangent != null) {
      canvas.drawCircle(
        tangent.position,
        w * .065,
        Paint()..color = theme.accent.withValues(alpha: .28),
      );
      canvas.drawCircle(
        tangent.position,
        w * .030,
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(
        tangent.position,
        w * .018,
        Paint()..color = theme.accent,
      );
    }
    canvas.drawCircle(start, w * .035, Paint()..color = Colors.white);
    canvas.drawCircle(start, w * .018, Paint()..color = theme.accent);
    canvas.drawCircle(end, w * .040, Paint()..color = Colors.white);
    canvas.drawCircle(end, w * .022, Paint()..color = theme.accent);
    canvas.restore();
    canvas.drawRRect(
      mapRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = map.shore.withValues(alpha: .5),
    );

    final cardRect = Rect.fromLTWH(w * .12, h * .72, w * .76, h * .19);
    final cardRRect = RRect.fromRectAndRadius(
      cardRect,
      Radius.circular(w * .08),
    );
    canvas.save();
    canvas.clipRRect(cardRRect);
    canvas.drawRect(
      cardRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(theme.accent, Colors.white, .35)!,
            theme.accent,
            theme.background,
          ],
        ).createShader(cardRect),
    );
    canvas.drawCircle(
      Offset(
        cardRect.left + cardRect.width * .72,
        cardRect.top + cardRect.height * .34,
      ),
      cardRect.height * .22,
      Paint()..color = Colors.white.withValues(alpha: .85),
    );
    final hill = Path()
      ..moveTo(cardRect.left, cardRect.bottom)
      ..lineTo(
        cardRect.left + cardRect.width * .28,
        cardRect.top + cardRect.height * .55,
      )
      ..lineTo(cardRect.left + cardRect.width * .52, cardRect.bottom)
      ..close();
    canvas.drawPath(
      hill,
      Paint()..color = theme.backgroundDeep.withValues(alpha: .80),
    );
    canvas.restore();
    canvas.drawRRect(
      cardRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Colors.white.withValues(alpha: .7),
    );
    _drawStoryProgress(canvas, w, h, theme.accentSoft);
    canvas.restore();
  }

  void _drawBar(Canvas canvas, Rect rect, Color color) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(rect.height / 2)),
      Paint()..color = color,
    );
  }

  void _drawStoryProgress(Canvas canvas, double w, double h, Color accent) {
    final top = h * .035;
    final left = w * .08;
    final width = w * .84;
    final height = math.max(1.5, h * .009);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(left, top, width, height),
        Radius.circular(height),
      ),
      Paint()..color = Colors.white.withValues(alpha: .28),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(left, top, width * .68, height),
        Radius.circular(height),
      ),
      Paint()..color = accent,
    );
  }

  @override
  bool shouldRepaint(covariant _GenericStylePainter oldDelegate) =>
      oldDelegate.styleId != styleId || oldDelegate.progress != progress;
}
