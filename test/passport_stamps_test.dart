import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/trips/trip.dart';
import 'package:tripply/wrapped/animation/passport_stamps_renderer.dart';
import 'package:tripply/wrapped/travel_wrapped.dart';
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

  test('Passport stamps contain one entry per destination', () {
    final stamps = buildPassportStamps(wrapped(), const WrappedVideoOptions());
    expect(stamps, hasLength(2));
    expect(stamps.map((stamp) => stamp.destination), ['Albufeira', 'Mallorca']);
    expect(stamps.first.dates, '1 – 8 jun 2025');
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
      for (final style in ['cinematic', 'polaroid', 'darkMap']) {
        final bytes = await PassportStampsRenderer.renderPng(
          wrapped(),
          options: const WrappedVideoOptions().withStyle(style),
        );
        expect(bytes.length, greaterThan(2000), reason: style);
      }
    });
  });
}
