import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/trips/trip.dart';
import 'package:tripply/wrapped/animation/journey_renderer.dart';
import 'package:tripply/wrapped/animation/journey_timeline.dart';
import 'package:tripply/wrapped/animation/journey_vehicle.dart';
import 'package:tripply/wrapped/animation/world_map.dart';
import 'package:tripply/wrapped/travel_wrapped.dart';
import 'package:tripply/wrapped/video/wrapped_video_options.dart';
import 'package:tripply/wrapped/video/wrapped_video_theme.dart';

Future<ui.Image> _solidImage(Color color) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(const Rect.fromLTWH(0, 0, 90, 120), Paint()..color = color);
  canvas.drawCircle(
    const Offset(45, 60),
    28,
    Paint()..color = Colors.white.withValues(alpha: .6),
  );
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(90, 120);
  } finally {
    picture.dispose();
  }
}

Future<Uint8List> _renderFrame(JourneyRenderer renderer, double time) async {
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
  final first = bytes.buffer.asUint32List(
    bytes.offsetInBytes,
    bytes.lengthInBytes ~/ 4,
  )[0];
  for (var i = 0; i < bytes.length ~/ 4; i += 997) {
    if (bytes.buffer.asUint32List(bytes.offsetInBytes)[i] != first) {
      return true;
    }
  }
  return false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const barcelona = GeoPoint(41.3874, 2.1686);
  const palma = GeoPoint(39.5696, 2.6502);
  late WorldMap map;

  setUpAll(() async {
    map = await WorldMap.load();
  });

  TravelWrapped createWrapped({List<String> photos = const ['p1', 'p2']}) {
    final trip = Trip(
      id: 'trip-fotos',
      destination: 'Mallorca',
      startDate: DateTime(2025, 6, 12),
      endDate: DateTime(2025, 6, 18),
      source: TripSource.gallery,
      originPoint: barcelona,
      stops: const [palma],
      photoIds: photos,
    );
    return TravelWrapped.create(year: 2025, confirmedTrips: [trip]);
  }

  test(
    'Vehicle progress holds at departure and arrival and never reverses',
    () {
      expect(vehicleProgress(0), 0);
      expect(vehicleProgress(.2), 0);
      expect(vehicleProgress(.54), closeTo(.5, .001));
      expect(vehicleProgress(.88), 1);
      expect(vehicleProgress(1), 1);
      for (var i = 1; i <= 100; i++) {
        expect(
          vehicleProgress(i / 100),
          greaterThanOrEqualTo(vehicleProgress((i - 1) / 100)),
        );
      }
    },
  );

  test('Vehicle motion settles at both ends of a leg', () {
    for (final transport in TripTransport.values) {
      for (final progress in [0.0, .2, .88, 1.0]) {
        final motion = VehicleMotion.forLeg(
          transport,
          progress,
          JourneyTimeline.sceneDuration,
          turn: 1,
        );
        expect(motion.speed, 0);
        expect(motion.lift, 0);
        expect(motion.pitch, 0);
        expect(motion.roll, 0);
      }
    }
  });

  test('Car and bus transfer weight on acceleration, braking and bends', () {
    for (final transport in [TripTransport.car, TripTransport.bus]) {
      VehicleMotion sample(double progress, {double turn = 0}) =>
          VehicleMotion.forLeg(
            transport,
            progress,
            JourneyTimeline.sceneDuration,
            turn: turn,
          );
      expect(sample(.37).pitch, greaterThan(0));
      expect(sample(.71).pitch, lessThan(0));
      expect(sample(.54, turn: -1).roll, lessThan(0));
      expect(sample(.54, turn: 1).roll, greaterThan(0));
    }
  });

  test('The boat rises and falls gently and the wake fades before arrival', () {
    final samples = [
      for (var i = 20; i <= 88; i++)
        VehicleMotion.forLeg(
          TripTransport.boat,
          i / 100,
          JourneyTimeline.sceneDuration,
        ),
    ];
    expect(samples.any((motion) => motion.lift > 0), isTrue);
    expect(samples.any((motion) => motion.lift < 0), isTrue);
    expect(samples.every((motion) => motion.roll.abs() <= .105), isTrue);
    expect(samples.last.speed, 0);
    expect(samples[34].speed, closeTo(1, .001));
  });

  testWidgets('Each selected vehicle paints a distinct route frame', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final frames = <Uint8List>[];
      for (final transport in TripTransport.values) {
        final trip = createWrapped().trips.single.withDetails(
          transportOverride: transport,
        );
        final timeline = JourneyTimeline(
          wrapped: TravelWrapped.create(year: 2025, confirmedTrips: [trip]),
          map: map,
        );
        final route = timeline.moments.singleWhere(
          (moment) => moment.kind == JourneyMomentKind.route,
        );
        final renderer = JourneyRenderer(timeline: timeline, map: map);
        try {
          final time =
              (route.start + route.duration ~/ 2).inMicroseconds /
              timeline.duration.inMicroseconds;
          final bytes = await _renderFrame(renderer, time);
          expect(_hasVariation(bytes), isTrue);
          expect(frames.any((other) => listEquals(other, bytes)), isFalse);
          frames.add(bytes);
        } finally {
          renderer.dispose();
        }
      }
    });
  });

  testWidgets('Renderer paints every moment and theme', (tester) async {
    final timeline = JourneyTimeline(wrapped: createWrapped(), map: map);
    await tester.runAsync(() async {
      for (final videoTheme in wrappedVideoThemes) {
        final renderer = JourneyRenderer(
          timeline: timeline,
          map: map,
          options: WrappedVideoOptions(themeId: videoTheme.id),
          photoLoader: (id) async => _solidImage(
            id == 'p1' ? const Color(0xFFCC4422) : const Color(0xFF2277CC),
          ),
        );
        try {
          for (var index = 0; index < timeline.moments.length; index++) {
            await renderer.prepareMoment(index);
            renderer.retainMoments({index});
            final moment = timeline.moments[index];
            final center =
                (moment.start + moment.duration ~/ 2).inMicroseconds /
                timeline.duration.inMicroseconds;
            final bytes = await _renderFrame(renderer, center);
            expect(bytes.length, 720 * 1280 * 4);
            expect(
              _hasVariation(bytes),
              isTrue,
              reason:
                  '${videoTheme.id} ${moment.kind.name} should paint content',
            );
          }
        } finally {
          renderer.dispose();
        }
      }
    });
  });

  testWidgets('Preview JourneyPainter matches the exported frame bytes', (
    tester,
  ) async {
    final timeline = JourneyTimeline(wrapped: createWrapped(), map: map);
    final renderer = JourneyRenderer(
      timeline: timeline,
      map: map,
      photoLoader: (id) async => _solidImage(const Color(0xFFCC4422)),
    );
    try {
      await tester.runAsync(() async {
        await renderer.prepareMoment(0);
        const time = .12;
        final direct = await _renderFrame(renderer, time);
        final painter = JourneyPainter(
          renderer,
          time,
          revision: renderer.revision,
        );
        final recorder = ui.PictureRecorder();
        painter.paint(ui.Canvas(recorder), renderer.size);
        final picture = recorder.endRecording();
        final image = await picture.toImage(renderer.width, renderer.height);
        final bytes = await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        image.dispose();
        picture.dispose();
        expect(
          bytes!.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
          orderedEquals(direct),
        );
        expect(
          JourneyPainter(
            renderer,
            time,
            revision: renderer.revision + 1,
          ).shouldRepaint(painter),
          isTrue,
        );
      });
    } finally {
      renderer.dispose();
    }
  });

  testWidgets('Cover, destination fallbacks and resource lifecycle', (
    tester,
  ) async {
    final timeline = JourneyTimeline(
      wrapped: createWrapped(photos: const []),
      map: map,
    );
    final renderer = JourneyRenderer(timeline: timeline, map: map);
    final photosTimeline = JourneyTimeline(
      wrapped: createWrapped(photos: const ['p1', 'p2']),
      map: map,
    );
    final photosRenderer = JourneyRenderer(
      timeline: photosTimeline,
      map: map,
      photoLoader: (id) async => _solidImage(const Color(0xFFCC4422)),
    );
    try {
      await tester.runAsync(() async {
        expect(renderer.hasMomentResources(0), isFalse);
        await renderer.prepareMoment(0);
        expect(renderer.hasMomentResources(0), isTrue);
        final revision = renderer.revision;
        renderer.updateOptions(const WrappedVideoOptions().withTheme('noche'));
        expect(renderer.revision, greaterThan(revision));
        expect(renderer.hasMomentResources(0), isTrue);

        // Destination without photos still renders a themed fallback card.
        final destinationIndex = timeline.moments.indexWhere(
          (moment) => moment.kind == JourneyMomentKind.destination,
        );
        await renderer.prepareMoment(destinationIndex);
        renderer.retainMoments({destinationIndex});
        expect(renderer.hasMomentResources(0), isFalse);
        expect(renderer.hasMomentResources(destinationIndex), isTrue);
        final moment = timeline.moments[destinationIndex];
        final time =
            (moment.start + moment.duration ~/ 2).inMicroseconds /
            timeline.duration.inMicroseconds;
        final bytes = await _renderFrame(renderer, time);
        expect(_hasVariation(bytes), isTrue);

        await photosRenderer.prepareMoment(0);
        expect(photosRenderer.hasMomentResources(0), isTrue);
        photosRenderer.updateOptions(
          const WrappedVideoOptions().withCoverPhoto('p2'),
        );
        expect(photosRenderer.hasMomentResources(0), isFalse);
        await photosRenderer.prepareMoment(0);
        expect(photosRenderer.hasMomentResources(0), isTrue);
      });
    } finally {
      renderer.dispose();
      photosRenderer.dispose();
    }
  });

  testWidgets('Crossfade between scenes never shows a black cut', (
    tester,
  ) async {
    final timeline = JourneyTimeline(wrapped: createWrapped(), map: map);
    final renderer = JourneyRenderer(
      timeline: timeline,
      map: map,
      photoLoader: (id) async => _solidImage(const Color(0xFFCC4422)),
    );
    try {
      await tester.runAsync(() async {
        final routeIndex = timeline.moments.indexWhere(
          (moment) => moment.kind == JourneyMomentKind.route,
        );
        final destinationIndex = timeline.moments.indexWhere(
          (moment) => moment.kind == JourneyMomentKind.destination,
        );
        await renderer.prepareMoment(0);
        await renderer.prepareMoment(1);
        renderer.retainMoments({0, 1});
        final timelineMoment = timeline.moments[1];
        final timelineFade =
            (timelineMoment.start +
                    JourneyRenderer.sceneTransitionDuration ~/ 2)
                .inMicroseconds /
            timeline.duration.inMicroseconds;
        final timelineFadeBytes = await _renderFrame(renderer, timelineFade);
        expect(timelineFadeBytes.length, 720 * 1280 * 4);
        expect(_hasVariation(timelineFadeBytes), isTrue);

        await renderer.prepareMoment(routeIndex);
        renderer.retainMoments({1, routeIndex});
        final route = timeline.moments[routeIndex];
        final midFade =
            (route.start + JourneyRenderer.sceneTransitionDuration ~/ 2)
                .inMicroseconds /
            timeline.duration.inMicroseconds;
        final routeFade = await _renderFrame(renderer, midFade);
        expect(routeFade.length, 720 * 1280 * 4);
        expect(_hasVariation(routeFade), isTrue);

        await renderer.prepareMoment(destinationIndex);
        renderer.retainMoments({routeIndex, destinationIndex});
        final destination = timeline.moments[destinationIndex];
        final destinationFade =
            (destination.start + JourneyRenderer.sceneTransitionDuration ~/ 2)
                .inMicroseconds /
            timeline.duration.inMicroseconds;
        final photoFade = await _renderFrame(renderer, destinationFade);
        expect(photoFade.length, 720 * 1280 * 4);
        expect(_hasVariation(photoFade), isTrue);

        final statsIndex = timeline.moments.length - 1;
        await renderer.prepareMoment(statsIndex);
        renderer.retainMoments({statsIndex});
        final statsEnd = await _renderFrame(renderer, 1);
        expect(statsEnd.length, 720 * 1280 * 4);
        expect(_hasVariation(statsEnd), isTrue);
      });
    } finally {
      renderer.dispose();
    }
  });

  test('Date ranges are formatted for the destination overlay', () {
    expect(
      formatTripDates(DateTime(2025, 6, 12), DateTime(2025, 6, 12)),
      '12 jun 2025',
    );
    expect(
      formatTripDates(DateTime(2025, 6, 12), DateTime(2025, 6, 18)),
      '12 – 18 jun 2025',
    );
    expect(
      formatTripDates(DateTime(2025, 7, 28), DateTime(2025, 8, 3)),
      '28 jul – 3 ago 2025',
    );
    expect(
      formatTripDates(DateTime(2024, 12, 30), DateTime(2025, 1, 2)),
      '30 dic 2024 – 2 ene 2025',
    );
  });
}
