import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/onboarding/onboarding_stories.dart';
import 'package:tripply/onboarding/wrapped_example.dart';
import 'package:tripply/theme/tripply_empty_state.dart';
import 'package:tripply/theme/tripply_theme.dart';
import 'package:tripply/trips/gallery_service.dart';
import 'package:tripply/trips/home/home_scan_status.dart';
import 'package:tripply/wrapped/animation/journey_timeline.dart';
import 'package:tripply/wrapped/animation/world_map.dart';
import 'package:tripply/wrapped/travel_wrapped.dart';
import 'package:tripply/wrapped/video/wrapped_stats.dart';
import 'package:tripply/wrapped/wrapped_library_page.dart';
import 'package:tripply/wrapped/wrapped_store.dart';

class _EmptyWrappedStore implements WrappedStore {
  @override
  Future<List<TravelWrapped>> load() async => [];

  @override
  Future<void> save(TravelWrapped wrapped) async {}

  @override
  Future<void> delete(String id) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late WorldMap map;

  setUpAll(() async {
    map = await WorldMap.load();
  });

  test('Dark theme keeps Tripply tokens and overlay styles', () {
    final light = TripplyTheme.light;
    final dark = TripplyTheme.dark;
    expect(light.brightness, Brightness.light);
    expect(dark.brightness, Brightness.dark);
    expect(dark.colorScheme.surface, isNot(light.colorScheme.surface));
    expect(dark.textTheme.bodyMedium?.fontFamily, TripplyTheme.fontFamily);
    expect(dark.appBarTheme.systemOverlayStyle, isNotNull);
    expect(light.appBarTheme.systemOverlayStyle, isNotNull);
    expect(dark.radioTheme.fillColor, isNotNull);
    expect(dark.switchTheme.thumbColor, isNotNull);
  });

  test('Scan states explain permissions and missing GPS clearly', () {
    final denied = const GalleryScan(access: GalleryAccess.denied);
    expect(
      scanResultState(denied, hasNewSuggestions: false).title,
      'Permiso de galería necesario',
    );
    expect(
      scanSummary(denied, hasNewSuggestions: false, wrappedYear: 2025),
      contains('El acceso a la galería está denegado'),
    );
    const noGps = GalleryScan(
      access: GalleryAccess.full,
      totalPhotos: 12,
      geotaggedPhotos: 0,
      hasMediaLocationAccess: true,
    );
    expect(
      scanResultState(noGps, hasNewSuggestions: false).title,
      'Sin fotos con ubicación',
    );
    expect(
      scanSummary(noGps, hasNewSuggestions: false, wrappedYear: 2025),
      contains('No se encontraron coordenadas GPS'),
    );
    const noPhotos = GalleryScan(access: GalleryAccess.full);
    expect(
      scanSummary(noPhotos, hasNewSuggestions: false, wrappedYear: 2025),
      contains('No hay fotos accesibles'),
    );
    const limited = GalleryScan(
      access: GalleryAccess.limited,
      totalPhotos: 2,
      geotaggedPhotos: 1,
      hasMediaLocationAccess: true,
    );
    expect(
      scanResultState(limited, hasNewSuggestions: false).title,
      'Sin viajes detectados',
    );
  });

  test('Example Wrapped is offline, realistic and uses no real photos', () {
    final wrapped = buildExampleWrapped(year: 2025);
    expect(wrapped.year, 2025);
    expect(wrapped.trips, hasLength(3));
    expect(wrapped.trips.map((trip) => trip.destination), [
      'Lisboa',
      'Roma',
      'París',
    ]);
    expect(wrapped.trips.every((trip) => trip.allPhotoIds.isEmpty), isTrue);
    final stats = WrappedStats.fromWrapped(wrapped);
    expect(stats.trips, 3);
    expect(stats.destinations, 3);
    expect(stats.kilometers, greaterThan(0));
    expect(stats.days, greaterThan(0));
  });

  testWidgets(
    'Example Wrapped timeline has cover, routes, destinations and stats',
    (tester) async {
      final timeline = JourneyTimeline(
        wrapped: buildExampleWrapped(year: 2025),
        map: map,
      );
      expect(timeline.moments.first.kind, JourneyMomentKind.cover);
      expect(timeline.moments.last.kind, JourneyMomentKind.stats);
      expect(
        timeline.moments
            .where((moment) => moment.kind == JourneyMomentKind.destination)
            .length,
        3,
      );
      expect(timeline.duration, greaterThan(const Duration(seconds: 20)));
    },
  );

  testWidgets('Empty state explains what to do and runs its action', (
    tester,
  ) async {
    var action = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: TripplyTheme.dark,
        home: Scaffold(
          body: TripplyEmptyState(
            icon: Icons.luggage_rounded,
            title: 'Sin viajes todavía',
            message: 'Añade tu primer viaje para empezar.',
            actionLabel: 'Añadir viaje',
            onAction: () => action++,
          ),
        ),
      ),
    );
    expect(find.text('Sin viajes todavía'), findsOneWidget);
    expect(find.text('Añade tu primer viaje para empezar.'), findsOneWidget);
    await tester.tap(find.text('Añadir viaje'));
    expect(action, 1);
  });

  testWidgets('Onboarding offers the sample Wrapped without permissions', (
    tester,
  ) async {
    var shown = false;
    await tester.pumpWidget(
      MaterialApp(
        home: OnboardingStories(
          onFinish: () {},
          saving: false,
          onShowExample: () => shown = true,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('Siguiente'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
    }
    expect(find.text('Elige tu Wrapped'), findsOneWidget);
    final example = find.text('Ver un Wrapped de ejemplo');
    expect(example, findsOneWidget);
    await tester.ensureVisible(example);
    await tester.tap(example);
    await tester.pump();
    expect(shown, isTrue);
  });

  testWidgets(
    'Empty Wrapped library uses the friendly empty state in dark mode',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: TripplyTheme.dark,
          home: WrappedLibraryPage(store: _EmptyWrappedStore()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Aún no tienes Wrappeds guardados'), findsOneWidget);
      expect(find.textContaining('pulsa «Generar Wrapped»'), findsOneWidget);
    },
  );
}
