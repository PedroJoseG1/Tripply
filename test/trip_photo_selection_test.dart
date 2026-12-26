import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/theme/tripply_theme.dart';
import 'package:tripply/trips/trip.dart';
import 'package:tripply/trips/trip_form.dart';
import 'package:tripply/trips/trip_photos_screen.dart';
import 'package:tripply/wrapped/animation/journey_timeline.dart';
import 'package:tripply/wrapped/animation/world_map.dart';
import 'package:tripply/wrapped/travel_wrapped.dart';
import 'package:tripply/wrapped/video/wrapped_video_options.dart';

Trip _sampleTrip({
  List<String> photoIds = const ['a', 'b'],
  List<String> excludedPhotoIds = const [],
  String? coverPhotoId,
}) => Trip(
  id: 'trip-1',
  destination: 'Roma',
  startDate: DateTime(2025, 4, 10),
  endDate: DateTime(2025, 4, 14),
  source: TripSource.gallery,
  stops: const [GeoPoint(41.9028, 12.4964)],
  photoIds: photoIds,
  confirmedPhotos: [
    ConfirmedPhoto(
      id: 'c',
      date: DateTime(2025, 4, 11),
      location: const GeoPoint(41.9028, 12.4964),
      source: ConfirmedPhotoSource.whatsapp,
    ),
  ],
  albumPhotoIds: const ['d', 'a'],
  excludedPhotoIds: excludedPhotoIds,
  coverPhotoId: coverPhotoId,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late WorldMap map;

  setUpAll(() async {
    map = await WorldMap.load();
  });

  test('Trip combines all photo sources and respects exclusions and cover', () {
    final trip = _sampleTrip();
    expect(trip.sourcePhotoIds, ['a', 'b', 'c', 'd']);
    expect(trip.includedPhotoIds, ['a', 'b', 'c', 'd']);
    expect(trip.effectiveCoverPhotoId, 'a');
    expect(trip.allPhotoIds, ['a', 'b', 'c', 'd']);

    final updated = trip.withPhotoSelection(
      photoIds: ['a', 'b', 'e'],
      excludedPhotoIds: ['b', 'not-in-trip'],
      coverPhotoId: 'd',
    );
    expect(updated.sourcePhotoIds, ['a', 'b', 'e', 'c', 'd']);
    expect(updated.excludedPhotoIds, ['b']);
    expect(updated.includedPhotoIds, ['a', 'e', 'c', 'd']);
    expect(updated.effectiveCoverPhotoId, 'd');
    expect(updated.allPhotoIds, ['d', 'a', 'e', 'c']);
    expect(updated.isPhotoIncluded('b'), isFalse);
    expect(updated.isPhotoIncluded('e'), isTrue);

    final excludedCover = trip.withPhotoSelection(
      photoIds: trip.photoIds,
      excludedPhotoIds: ['a'],
      coverPhotoId: 'a',
    );
    expect(excludedCover.coverPhotoId, isNull);
    expect(excludedCover.effectiveCoverPhotoId, 'b');

    final allHidden = trip.withPhotoSelection(
      photoIds: trip.photoIds,
      excludedPhotoIds: ['a', 'b', 'c', 'd'],
      coverPhotoId: null,
    );
    expect(allHidden.allPhotoIds, isEmpty);
    expect(allHidden.effectiveCoverPhotoId, isNull);
  });

  test('Photo selection survives copies, JSON and Wrapped snapshots', () {
    final trip = _sampleTrip(excludedPhotoIds: const ['b'], coverPhotoId: 'd');
    final wrapped = TravelWrapped.create(year: 2025, confirmedTrips: [trip]);
    final saved = wrapped.trips.single;
    expect(saved.excludedPhotoIds, ['b']);
    expect(saved.coverPhotoId, 'd');
    expect(wrapped.photoCount, 3);
    expect(wrappedPhotoIds(wrapped), ['d', 'a', 'c']);
    expect(
      resolveCoverPhotoId(wrapped, 'b'),
      'd',
      reason: 'excluded photos cannot be chosen as Wrapped cover',
    );

    final renamed = saved.withDestination('Roma centro');
    expect(renamed.excludedPhotoIds, ['b']);
    expect(renamed.coverPhotoId, 'd');
    final withAlbum = saved.withAlbum('Álbum', ['e']);
    expect(withAlbum.excludedPhotoIds, ['b']);
    expect(withAlbum.coverPhotoId, 'd');
    final withConfirmed = saved.withConfirmedPhotos(saved.confirmedPhotos);
    expect(withConfirmed.excludedPhotoIds, ['b']);
    expect(withConfirmed.coverPhotoId, 'd');

    final json = saved.toJson();
    json.remove('excludedPhotoIds');
    json.remove('coverPhotoId');
    final legacy = Trip.fromJson(json);
    expect(legacy.excludedPhotoIds, isEmpty);
    expect(legacy.coverPhotoId, isNull);
    expect(legacy.allPhotoIds, ['a', 'b', 'c', 'd']);
  });

  test('Video destination uses cover first and skips excluded photos', () {
    final trip = _sampleTrip(
      photoIds: const ['a', 'b', 'e'],
      excludedPhotoIds: const ['a'],
      coverPhotoId: 'e',
    );
    final timeline = JourneyTimeline(
      wrapped: TravelWrapped.create(year: 2025, confirmedTrips: [trip]),
      map: map,
    );
    final destination = timeline.moments.firstWhere(
      (moment) => moment.kind == JourneyMomentKind.destination,
    );
    expect(destination.photoIds, ['e', 'b', 'c', 'd']);
  });

  testWidgets(
    'Trip photos screen toggles photos, changes cover and adds new ones',
    (tester) async {
      final trip = Trip(
        id: 'trip-widget',
        destination: 'Roma',
        startDate: DateTime(2025, 4, 10),
        endDate: DateTime(2025, 4, 14),
        source: TripSource.gallery,
        photoIds: const ['p1', 'p2', 'p3'],
        excludedPhotoIds: const ['p2'],
        coverPhotoId: 'p1',
      );
      Trip? result;
      await tester.pumpWidget(
        MaterialApp(
          theme: TripplyTheme.light,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  result = await TripPhotosScreen.push(
                    context,
                    trip,
                    pickAdditionalPhotos: () async => ['p4', 'p2', 'p5'],
                  );
                },
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();

      expect(find.text('2 de 3 fotos incluidas'), findsOneWidget);
      expect(find.byKey(const ValueKey('trip-photo-p1')), findsOneWidget);
      expect(find.byKey(const ValueKey('trip-photo-p2')), findsOneWidget);

      // Change cover to p3.
      await tester.tap(find.byKey(const ValueKey('trip-photo-cover-p3')));
      await tester.pumpAndSettle();

      // Exclude p1 and add new photos (re-including p2 too).
      await tester.tap(find.byKey(const ValueKey('trip-photo-p1')));
      await tester.pumpAndSettle();
      expect(find.text('1 de 3 fotos incluidas'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('add-trip-photos')));
      await tester.pumpAndSettle();
      expect(find.text('4 de 5 fotos incluidas'), findsOneWidget);
      expect(find.byKey(const ValueKey('trip-photo-p4')), findsOneWidget);
      expect(find.byKey(const ValueKey('trip-photo-p5')), findsOneWidget);

      await tester.tap(find.text('Guardar fotos'));
      await tester.pumpAndSettle();
      expect(result, isNotNull);
      expect(result!.photoIds, ['p1', 'p2', 'p3', 'p4', 'p5']);
      expect(result!.excludedPhotoIds, ['p1']);
      expect(result!.coverPhotoId, 'p3');
      expect(result!.allPhotoIds, ['p3', 'p2', 'p4', 'p5']);
    },
  );

  testWidgets('Empty trip can add its first photos and pick a cover', (
    tester,
  ) async {
    final trip = Trip(
      id: 'manual-new',
      destination: 'Lisboa',
      startDate: DateTime(2025, 8, 1),
      endDate: DateTime(2025, 8, 3),
      source: TripSource.manual,
    );
    Trip? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: TripplyTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await TripPhotosScreen.push(
                  context,
                  trip,
                  pickAdditionalPhotos: () async => ['n1'],
                );
              },
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Aún no hay fotos en este viaje'), findsOneWidget);

    await tester.tap(find.text('Añadir fotos de la galería'));
    await tester.pumpAndSettle();
    expect(find.text('1 de 1 foto incluida'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('trip-photo-cover-n1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar fotos'));
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    expect(result!.photoIds, ['n1']);
    expect(result!.coverPhotoId, 'n1');
    expect(result!.effectiveCoverPhotoId, 'n1');
  });

  testWidgets('Trip form shows the photo selection entry point', (
    tester,
  ) async {
    final trip = _sampleTrip(excludedPhotoIds: const ['b'], coverPhotoId: 'a');
    await tester.pumpWidget(
      MaterialApp(
        theme: TripplyTheme.light,
        home: TripForm(trip: trip),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Fotos del viaje'), findsOneWidget);
    expect(find.text('3 de 4 fotos incluidas'), findsOneWidget);
  });

  testWidgets('Trip form saves the manual transport override', (tester) async {
    final trip = _sampleTrip();
    Trip? saved;
    await tester.pumpWidget(
      MaterialApp(
        theme: TripplyTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async {
                  saved = await Navigator.of(context).push<Trip>(
                    MaterialPageRoute(builder: (_) => TripForm(trip: trip)),
                  );
                },
                child: const Text('editar'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('editar'));
    await tester.pumpAndSettle();

    final plane = find.byKey(const ValueKey('transport-plane'));
    await tester.ensureVisible(plane);
    await tester.pumpAndSettle();
    await tester.tap(plane);
    await tester.pumpAndSettle();
    final save = find.text('Guardar viaje');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(saved?.transportOverride, TripTransport.plane);
  });
}
