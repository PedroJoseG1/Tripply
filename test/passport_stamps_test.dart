import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/trips/trip.dart';
import 'package:tripply/wrapped/animation/passport_stamps_renderer.dart';
import 'package:tripply/wrapped/travel_wrapped.dart';
import 'package:tripply/wrapped/video/wrapped_video_format.dart';
import 'package:tripply/wrapped/video/wrapped_video_options.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const madrid = GeoPoint(40.4168, -3.7038);
  const albufeira = GeoPoint(37.0891, -8.2470);
  const sevilla = GeoPoint(37.3891, -5.9845);
  const palma = GeoPoint(39.5696, 2.6502);
  const barcelona = GeoPoint(41.3874, 2.1686);

  TravelWrapped wrapped() => TravelWrapped.create(
    year: 2025,
    confirmedTrips: [
      Trip(
        id: 'albufeira',
        destination: 'Albufeira',
        startDate: DateTime(2025, 6, 1),
        endDate: DateTime(2025, 6, 8),
        source: TripSource.gallery,
        originPoint: madrid,
        stops: const [albufeira, sevilla],
      ),
      Trip(
        id: 'mallorca',
        destination: 'Mallorca',
        startDate: DateTime(2025, 8, 12),
        endDate: DateTime(2025, 8, 18),
        source: TripSource.gallery,
        originPoint: barcelona,
        stops: const [palma],
      ),
    ],
  );

  TravelWrapped wrappedWithTrips(int count) => TravelWrapped.create(
    year: 2025,
    confirmedTrips: [
      for (var i = 0; i < count; i++)
        () {
          final start = DateTime(2025, 1, 1).add(Duration(days: i * 10));
          final end = start.add(Duration(days: 2 + (i % 5)));
          return Trip(
            id: 'trip-$i',
            destination: 'Destino ${i + 1}${i % 7 == 0 ? ' Largo' : ''}',
            startDate: start,
            endDate: end,
            source: i.isEven ? TripSource.gallery : TripSource.manual,
            stops: [GeoPoint(40.0 + (i % 10) * .1, -3.0 + (i ~/ 10) * .1)],
            photoIds: [for (var p = 0; p < 1 + (i % 4); p++) 'photo-$i-$p'],
          );
        }(),
    ],
  );

  test('Passport stamps contain one entry per destination', () {
    final stamps = buildPassportStamps(wrapped(), const WrappedVideoOptions());
    expect(stamps, hasLength(2));
    expect(stamps.map((stamp) => stamp.destination), ['Albufeira', 'Mallorca']);
    expect(stamps.first.dates, '1 – 8 jun 2025');
    expect(stamps.first.shortDates, 'jun 2025');
    expect(stamps[1].dates, '12 – 18 ago 2025');
    expect(stamps.map((stamp) => stamp.accent).toSet(), hasLength(2));
  });

  testWidgets('Passport stamps render a shareable PNG', (tester) async {
    await tester.runAsync(() async {
      final bytes = await PassportStampsRenderer.renderPng(wrapped());
      expect(bytes.length, greaterThan(2000));
      expect(bytes.take(8).toList(), [137, 80, 78, 71, 13, 10, 26, 10]);
    });
  });

  testWidgets('Passport stamps render for all video styles', (tester) async {
    await tester.runAsync(() async {
      final rendered = <String, List<int>>{};
      for (final style in ['cinematic', 'polaroid', 'darkMap']) {
        final bytes = await PassportStampsRenderer.renderPng(
          wrapped(),
          options: const WrappedVideoOptions().withStyle(style),
        );
        expect(bytes.length, greaterThan(2000), reason: style);
        rendered[style] = bytes;
      }
      expect(rendered['cinematic'], isNot(orderedEquals(rendered['darkMap']!)));
    });
  });

  test('Output sizes match 9:16, 1:1 and 16:9 formats', () {
    expect(
      PassportStampsRenderer.sizeForFormat(wrappedVideoFormatById('vertical')),
      const Size(1080, 1920),
    );
    expect(
      PassportStampsRenderer.sizeForFormat(wrappedVideoFormatById('square')),
      const Size(1080, 1080),
    );
    expect(
      PassportStampsRenderer.sizeForFormat(wrappedVideoFormatById('landscape')),
      const Size(1920, 1080),
    );
  });

  test(
    'Layout fits 1, 3, 6, 12 and 30 trips in every format without overlap or clipping',
    () {
      const counts = [1, 3, 6, 12, 30];
      for (final format in wrappedVideoFormats) {
        final options = const WrappedVideoOptions().withFormat(format.id);
        final size = PassportStampsRenderer.sizeForFormat(format);
        expect(
          size.width / size.height,
          closeTo(format.aspectRatio, .001),
          reason: format.id,
        );
        final radii = <int, double>{};
        for (final count in counts) {
          final tripWrap = wrappedWithTrips(count);
          final stamps = buildPassportStamps(tripWrap, options);
          final layout = buildPassportStampsLayout(
            canvasSize: size,
            stamps: stamps,
            options: options,
            seed: 1000 + count,
          );
          final reason = '$count trips in ${format.id}';
          expect(layout.placements, isNotEmpty, reason: reason);
          expect(layout.totalStamps, count, reason: reason);
          expect(
            layout.shownStamps + layout.overflowCount,
            count,
            reason: reason,
          );
          expect(layout.safeRect.width, greaterThan(0), reason: reason);
          expect(layout.gridRect.width, greaterThan(0), reason: reason);
          expect(
            layout.placements,
            hasLength(layout.shownStamps + (layout.overflowCount > 0 ? 1 : 0)),
          );

          if (count <= 12) {
            expect(layout.overflowCount, 0, reason: reason);
            expect(layout.placements, hasLength(count), reason: reason);
            expect(
              layout.placements.where((placement) => placement.isOverflow),
              isEmpty,
              reason: reason,
            );
          }
          if (count == 30) {
            expect(layout.overflowCount, greaterThan(0), reason: reason);
            final summary = layout.placements.last;
            expect(summary.isOverflow, isTrue, reason: reason);
            expect(summary.stamp, isNull, reason: reason);
            expect(summary.overflowCount, layout.overflowCount, reason: reason);
            expect(summary.overflowLabel, contains('destinos más'));
            expect(
              summary.overflowLabel,
              '+${layout.overflowCount} destinos más',
              reason: reason,
            );
            expect(layout.placements.where((p) => !p.isOverflow), isNotEmpty);
          }

          final stampRadius = layout.placements
              .where((placement) => !placement.isOverflow)
              .map((placement) => placement.radius)
              .fold<double>(
                double.infinity,
                (min, value) => value < min ? value : min,
              );
          radii[count] = stampRadius;

          for (final placement in layout.placements) {
            final bounds = placement.bounds;
            expect(bounds.left, greaterThanOrEqualTo(0), reason: reason);
            expect(bounds.top, greaterThanOrEqualTo(0), reason: reason);
            expect(bounds.right, lessThanOrEqualTo(size.width), reason: reason);
            expect(
              bounds.bottom,
              lessThanOrEqualTo(size.height),
              reason: reason,
            );
            expect(
              bounds.left,
              greaterThanOrEqualTo(layout.safeRect.left - .001),
              reason: reason,
            );
            expect(
              bounds.top,
              greaterThanOrEqualTo(layout.safeRect.top - .001),
              reason: reason,
            );
            expect(
              bounds.right,
              lessThanOrEqualTo(layout.safeRect.right + .001),
              reason: reason,
            );
            expect(
              bounds.bottom,
              lessThanOrEqualTo(layout.safeRect.bottom + .001),
              reason: reason,
            );
            expect(
              bounds.left,
              greaterThanOrEqualTo(layout.gridRect.left - .001),
              reason: reason,
            );
            expect(
              bounds.top,
              greaterThanOrEqualTo(layout.gridRect.top - .001),
              reason: reason,
            );
            expect(
              bounds.right,
              lessThanOrEqualTo(layout.gridRect.right + .001),
              reason: reason,
            );
            expect(
              bounds.bottom,
              lessThanOrEqualTo(layout.gridRect.bottom + .001),
              reason: reason,
            );
            expect(
              placement.rotation.abs(),
              lessThanOrEqualTo(PassportStampsLayout.maxRotation + 1e-9),
              reason: reason,
            );
            expect(placement.radius, greaterThan(0), reason: reason);
            if (placement.isOverflow) {
              expect(
                placement.textMode,
                PassportStampTextMode.summary,
                reason: reason,
              );
            } else {
              expect(
                placement.textMode == PassportStampTextMode.full ||
                    placement.textMode == PassportStampTextMode.compact,
                isTrue,
                reason: reason,
              );
            }
          }

          for (var i = 0; i < layout.placements.length; i++) {
            for (var j = i + 1; j < layout.placements.length; j++) {
              final a = layout.placements[i];
              final b = layout.placements[j];
              expect(
                a.bounds.overlaps(b.bounds),
                isFalse,
                reason: '$reason stamps $i and $j overlap',
              );
              final centerDistance = (a.center - b.center).distance;
              expect(
                centerDistance,
                greaterThanOrEqualTo(a.visualRadius + b.visualRadius - .001),
                reason: '$reason stamps $i and $j overlap',
              );
            }
          }

          if (count >= 3) {
            final angles = layout.placements
                .map((placement) => placement.rotation)
                .toSet();
            expect(angles.length, greaterThan(1), reason: reason);
          }
        }
        expect(radii[1]!, greaterThan(radii[3]!));
        expect(radii[3]!, greaterThan(radii[6]!));
        expect(radii[6]!, greaterThanOrEqualTo(radii[12]!));
      }
    },
  );

  test('Small stamps fall back to destination and month/year text', () {
    final options = const WrappedVideoOptions().withFormat('square');
    final layout = buildPassportStampsLayout(
      canvasSize: PassportStampsRenderer.sizeForFormat(options.format),
      stamps: buildPassportStamps(wrappedWithTrips(12), options),
      options: options,
      seed: 4,
    );
    final compact = layout.placements.where(
      (placement) =>
          !placement.isOverflow &&
          placement.textMode == PassportStampTextMode.compact,
    );
    expect(compact, isNotEmpty);
    for (final placement in compact) {
      expect(placement.stamp!.shortDates, matches(RegExp(r'^[a-z]{3} 2025$')));
    }
  });

  test('Overflow keeps the most important trips and counts the rest', () {
    final options = const WrappedVideoOptions().withFormat('vertical');
    final stamps = [
      for (var i = 0; i < 30; i++)
        PassportStamp(
          destination: 'Destino ${i + 1}',
          dates: '1 – 3 jun 2025',
          shortDates: 'jun 2025',
          accent: const Color(0xFFFF6B2C),
          importance: i,
        ),
    ];
    final layout = buildPassportStampsLayout(
      canvasSize: PassportStampsRenderer.sizeForFormat(options.format),
      stamps: stamps,
      options: options,
      seed: 9,
    );
    expect(layout.overflowCount, greaterThan(2));
    final shown = layout.placements
        .where((placement) => !placement.isOverflow)
        .map((placement) => placement.stamp!.destination)
        .toList();
    expect(shown.length, layout.shownStamps);
    // Highest importance stamps are kept, in their original order.
    expect(shown, contains('Destino 30'));
    expect(shown, isNot(contains('Destino 1')));
    expect(
      shown,
      orderedEquals([
        for (var i = 0; i < 30; i++)
          if (i >= 30 - layout.shownStamps) 'Destino ${i + 1}',
      ]),
    );
    expect(layout.placements.last.overflowCount, 30 - shown.length);
    expect(
      layout.placements.last.overflowLabel,
      '+${30 - shown.length} destinos más',
    );
  });

  test('Layout scales with the export resolution', () {
    final options = const WrappedVideoOptions().withFormat('vertical');
    final stamps = buildPassportStamps(wrappedWithTrips(12), options);
    final normal = buildPassportStampsLayout(
      canvasSize: const Size(1080, 1920),
      stamps: stamps,
      options: options,
      seed: 2,
    );
    final doubleSize = buildPassportStampsLayout(
      canvasSize: const Size(2160, 3840),
      stamps: stamps,
      options: options,
      seed: 2,
    );
    expect(doubleSize.unit, closeTo(normal.unit * 2, .0001));
    expect(
      doubleSize.placements.first.radius,
      closeTo(normal.placements.first.radius * 2, .001),
    );
    for (final placement in doubleSize.placements) {
      expect(placement.bounds.left, greaterThanOrEqualTo(0));
      expect(placement.bounds.top, greaterThanOrEqualTo(0));
      expect(placement.bounds.right, lessThanOrEqualTo(2160));
      expect(placement.bounds.bottom, lessThanOrEqualTo(3840));
    }
  });

  testWidgets('Passport stamps render at each format resolution', (
    tester,
  ) async {
    await tester.runAsync(() async {
      for (final format in wrappedVideoFormats) {
        final options = const WrappedVideoOptions().withFormat(format.id);
        final size = PassportStampsRenderer.sizeForFormat(format);
        final bytes = await PassportStampsRenderer.renderPng(
          wrappedWithTrips(12),
          options: options,
        );
        expect(bytes.take(8).toList(), [137, 80, 78, 71, 13, 10, 26, 10]);
        final codec = await ui.instantiateImageCodec(bytes);
        final frame = await codec.getNextFrame();
        expect(frame.image.width, size.width.round(), reason: format.id);
        expect(frame.image.height, size.height.round(), reason: format.id);
        frame.image.dispose();
        codec.dispose();
      }
    });
  });
}
