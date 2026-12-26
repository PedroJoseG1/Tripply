import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/trips/trip.dart';
import 'package:tripply/wrapped/animation/journey_renderer.dart';
import 'package:tripply/wrapped/animation/journey_timeline.dart';
import 'package:tripply/wrapped/animation/world_map.dart';
import 'package:tripply/wrapped/travel_wrapped.dart';
import 'package:tripply/wrapped/video/wrapped_video_format.dart';
import 'package:tripply/wrapped/video/wrapped_video_options.dart';
import 'package:tripply/wrapped/video/wrapped_video_style.dart';

Future<ui.Image> _solidImage(Color color) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(const Rect.fromLTWH(0, 0, 120, 160), Paint()..color = color);
  canvas.drawCircle(
    const Offset(60, 80),
    34,
    Paint()..color = Colors.white.withValues(alpha: .55),
  );
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(120, 160);
  } finally {
    picture.dispose();
  }
}

Future<Uint8List> _render(JourneyRenderer renderer, double time) async {
  final recorder = ui.PictureRecorder();
  renderer.paint(ui.Canvas(recorder), renderer.size, time);
  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(renderer.width, renderer.height);
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      return bytes!.buffer.asUint8List(
        bytes.offsetInBytes,
        bytes.lengthInBytes,
      );
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}

bool _hasVariation(Uint8List bytes) {
  final data = bytes.buffer.asUint32List(
    bytes.offsetInBytes,
    bytes.lengthInBytes ~/ 4,
  );
  final first = data[0];
  for (var i = 0; i < data.length; i += 991) {
    if (data[i] != first) return true;
  }
  return false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late WorldMap map;

  setUpAll(() async {
    map = await WorldMap.load();
  });

  TravelWrapped wrapped() => TravelWrapped.create(
    year: 2025,
    confirmedTrips: [
      Trip(
        id: 'local',
        destination: 'Mallorca',
        startDate: DateTime(2025, 6, 12),
        endDate: DateTime(2025, 6, 18),
        source: TripSource.gallery,
        originPoint: const GeoPoint(41.3874, 2.1686),
        stops: const [GeoPoint(39.5696, 2.6502)],
        photoIds: const ['p1', 'p2', 'p3'],
      ),
      Trip(
        id: 'long',
        destination: 'Nueva York',
        startDate: DateTime(2025, 9, 1),
        endDate: DateTime(2025, 9, 7),
        source: TripSource.gallery,
        originPoint: const GeoPoint(40.4168, -3.7038),
        stops: const [GeoPoint(40.7128, -74.0060)],
        photoIds: const ['p4', 'p5'],
      ),
    ],
  );

  testWidgets('Every style paints every format and scene type', (tester) async {
    final timeline = JourneyTimeline(wrapped: wrapped(), map: map);
    await tester.runAsync(() async {
      for (final style in wrappedVideoStyles) {
        for (final format in wrappedVideoFormats) {
          final renderer = JourneyRenderer(
            timeline: timeline,
            map: map,
            options: const WrappedVideoOptions()
                .withStyle(style.id)
                .withFormat(format.id),
            photoLoader: (id) async => _solidImage(
              id.endsWith('1') || id.endsWith('4')
                  ? const Color(0xFFCC4422)
                  : const Color(0xFF2277CC),
            ),
          );
          try {
            for (var index = 0; index < timeline.moments.length; index++) {
              await renderer.prepareMoment(index);
              renderer.retainMoments({index});
              final moment = timeline.moments[index];
              final time =
                  (moment.start + moment.duration ~/ 2).inMicroseconds /
                  timeline.duration.inMicroseconds;
              final bytes = await _render(renderer, time);
              expect(
                bytes.length,
                format.width * format.height * 4,
                reason: '${style.id} ${format.id} ${moment.kind.name}',
              );
              expect(
                _hasVariation(bytes),
                isTrue,
                reason: '${style.id} ${format.id} ${moment.kind.name}',
              );
            }
          } finally {
            renderer.dispose();
          }
        }
      }
    });
  });

  testWidgets('Map styles change the route rendering', (tester) async {
    final timeline = JourneyTimeline(wrapped: wrapped(), map: map);
    final routeIndex = timeline.moments.indexWhere(
      (moment) => moment.kind == JourneyMomentKind.route,
    );
    final route = timeline.moments[routeIndex];
    final time =
        (route.start + route.duration ~/ 2).inMicroseconds /
        timeline.duration.inMicroseconds;
    await tester.runAsync(() async {
      final frames = <List<int>>[];
      for (final mapStyle in wrappedVideoMapStyles) {
        final renderer = JourneyRenderer(
          timeline: timeline,
          map: map,
          options: const WrappedVideoOptions().withMapStyle(mapStyle.id),
          photoLoader: (id) async => _solidImage(const Color(0xFFCC4422)),
        );
        try {
          await renderer.prepareMoment(routeIndex);
          renderer.retainMoments({routeIndex});
          final bytes = await _render(renderer, time);
          frames.add(bytes);
        } finally {
          renderer.dispose();
        }
      }
      expect(frames[0], isNot(orderedEquals(frames[1])));
      expect(frames[1], isNot(orderedEquals(frames[2])));
    });
  });
}
