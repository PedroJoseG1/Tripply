import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/main.dart';
import 'package:tripply/onboarding/onboarding_store.dart';
import 'package:tripply/theme/tripply_theme.dart';
import 'package:tripply/timeline/timeline_history.dart';
import 'package:tripply/timeline/timeline_store.dart';
import 'package:tripply/trips/detection_settings.dart';
import 'package:tripply/trips/gallery_service.dart';
import 'package:tripply/trips/trip.dart';
import 'package:tripply/trips/trip_store.dart';
import 'package:tripply/wrapped/generic_style_preview.dart';
import 'package:tripply/wrapped/travel_wrapped.dart';
import 'package:tripply/wrapped/video/wrapped_video_preferences.dart';
import 'package:tripply/wrapped/wrapped_setup_page.dart';
import 'package:tripply/wrapped/wrapped_store.dart';

import 'memory_wrapped_video_stores.dart';

class _MemoryTripStore implements TripStore {
  List<Trip> trips = [];

  @override
  Future<List<Trip>> load() async => List.of(trips);

  @override
  Future<void> save(List<Trip> trips) async => this.trips = List.of(trips);
}

class _MemoryOnboardingStore implements OnboardingStore {
  @override
  Future<bool> isCompleted() async => true;

  @override
  Future<void> complete() async {}
}

class _MemoryWrappedStore implements WrappedStore {
  final List<TravelWrapped> saved = [];

  @override
  Future<List<TravelWrapped>> load() async => List.of(saved);

  @override
  Future<void> save(TravelWrapped wrapped) async {
    saved.removeWhere((item) => item.id == wrapped.id);
    saved.add(wrapped);
  }

  @override
  Future<void> delete(String id) async {
    saved.removeWhere((item) => item.id == id);
  }
}

class _MemoryTimelineStore implements TimelineStore {
  _MemoryTimelineStore([this.history]);
  final TimelineHistory? history;

  @override
  Future<TimelineHistory?> load() async => history;

  @override
  Future<TimelineHistory?> importFromPicker() async => null;

  @override
  Future<TimelineHistory> importFromSharedFile(String path) async =>
      throw UnimplementedError();

  @override
  Future<void> remove() async {}
}

class _FakeGallery implements GalleryService {
  @override
  Future<GalleryScan> scan({
    required void Function(GalleryProgress) onProgress,
    TimelineHistory? timeline,
  }) async => const GalleryScan(access: GalleryAccess.denied);

  @override
  Future<void> openSettings() async {}

  @override
  void configureDetection(DetectionSettings settings) {}

  @override
  void cancelScan() {}
}

class _SetupTestEnv {
  _SetupTestEnv({
    required this.preferences,
    required this.options,
    required this.wrapped,
  });

  final MemoryWrappedVideoPreferencesStore preferences;
  final MemoryWrappedVideoOptionsStore options;
  final _MemoryWrappedStore wrapped;
}

List<Trip> _threeTrips() {
  final year = DateTime.now().year;
  return [
    Trip(
      id: 'roma',
      destination: 'Roma',
      transportOverride: TripTransport.car,
      startDate: DateTime(year, 4, 10),
      endDate: DateTime(year, 4, 14),
      source: TripSource.manual,
      photoIds: const ['r1', 'r2', 'r3'],
    ),
    Trip(
      id: 'paris',
      destination: 'París',
      transportOverride: TripTransport.plane,
      startDate: DateTime(year, 6, 2),
      endDate: DateTime(year, 6, 6),
      source: TripSource.manual,
      photoIds: const ['p1', 'p2', 'p3'],
    ),
    Trip(
      id: 'lisboa',
      destination: 'Lisboa',
      transportOverride: TripTransport.boat,
      startDate: DateTime(year, 8, 15),
      endDate: DateTime(year, 8, 19),
      source: TripSource.manual,
      photoIds: const ['l1', 'l2', 'l3'],
    ),
  ];
}

Future<_SetupTestEnv> _pumpHome(
  WidgetTester tester, {
  WrappedVideoPreferences preferences = const WrappedVideoPreferences(),
  List<Trip>? trips,
  TimelineHistory? history,
}) async {
  _useTallSurface(tester);
  final tripStore = _MemoryTripStore()..trips = trips ?? _threeTrips();
  final preferencesStore = MemoryWrappedVideoPreferencesStore(preferences);
  final optionsStore = MemoryWrappedVideoOptionsStore();
  final wrappedStore = _MemoryWrappedStore();
  await tester.pumpWidget(
    TripplyApp(
      timelineStore: _MemoryTimelineStore(history),
      store: tripStore,
      onboardingStore: _MemoryOnboardingStore(),
      wrappedStore: wrappedStore,
      videoPreferencesStore: preferencesStore,
      videoOptionsStore: optionsStore,
      gallery: _FakeGallery(),
    ),
  );
  await tester.pumpAndSettle();
  return _SetupTestEnv(
    preferences: preferencesStore,
    options: optionsStore,
    wrapped: wrappedStore,
  );
}

void _useTallSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _openSetup(WidgetTester tester) async {
  final generate = find.text('Generar Wrapped');
  await tester.ensureVisible(generate);
  await tester.tap(generate);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  expect(find.byKey(const ValueKey('wrapped-setup-page')), findsOneWidget);
}

Future<void> _selectStyle(WidgetTester tester, String styleId) async {
  final card = find.byKey(ValueKey('style-card-$styleId'));
  await tester.ensureVisible(card);
  await tester.pump();
  await tester.tap(card);
  await tester.pump(const Duration(milliseconds: 200));
}

Future<void> _toggleDestination(WidgetTester tester, String tripId) async {
  final toggle = find.byKey(ValueKey('destination-toggle-$tripId'));
  await tester.ensureVisible(toggle);
  await tester.pump();
  await tester.tap(toggle);
  await tester.pump();
}

Future<void> _selectTransport(
  WidgetTester tester,
  String tripId,
  TripTransport transport,
) async {
  final menu = find.byKey(ValueKey('destination-transport-$tripId'));
  await tester.ensureVisible(menu);
  await tester.pump();
  await tester.tap(menu);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
  await tester.tap(
    find.descendant(
      of: find.byType(PopupMenuItem<TripTransport>),
      matching: find.text(transport.label),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    TestWidgetsFlutterBinding.instance.platformDispatcher.localesTestValue =
        const [Locale('es')];
  });
  setUp(
    () => TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('tripply/timeline_share'),
          (_) async => null,
        ),
  );

  testWidgets(
    'Opening setup shows destinations, styles and summary instantly',
    (tester) async {
      final env = await _pumpHome(tester);
      await _openSetup(tester);

      expect(find.text('Prepara tu Wrapped'), findsOneWidget);
      expect(find.text('Destinos'), findsOneWidget);
      expect(find.text('Estilo'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('destination-toggle-roma')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('destination-toggle-paris')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('destination-toggle-lisboa')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('style-card-cinematic')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('style-card-polaroid')), findsOneWidget);
      expect(find.byKey(const ValueKey('style-card-darkMap')), findsOneWidget);
      expect(find.byType(GenericStylePreview), findsNWidgets(3));
      expect(
        find.text('3 destinos · Estilo Cinematográfico · unos 35 segundos'),
        findsOneWidget,
      );
      expect(find.text('Generar mi vídeo'), findsOneWidget);
      expect(find.text('Volver sin generar'), findsOneWidget);
      expect(env.wrapped.saved, isEmpty);
      expect(env.options.values, isEmpty);
      expect(env.preferences.preferences, const WrappedVideoPreferences());
      expect(env.preferences.saveCount, 0);

      await tester.tap(find.byKey(const ValueKey('style-generate-cancel')));
      await tester.pumpAndSettle();
    },
  );

  testWidgets('Excluding a destination leaves it out of the generated video', (
    tester,
  ) async {
    final env = await _pumpHome(tester);
    await _openSetup(tester);
    await _toggleDestination(tester, 'paris');
    await _selectTransport(tester, 'roma', TripTransport.bus);
    await _selectTransport(tester, 'lisboa', TripTransport.train);

    expect(
      find.textContaining('2 destinos · Estilo Cinematográfico'),
      findsOneWidget,
    );
    expect(env.wrapped.saved, isEmpty);
    expect(env.options.values, isEmpty);

    await tester.tap(find.byKey(const ValueKey('style-generate-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('Tu año en viajes'), findsOneWidget);
    expect(find.text('Roma'), findsWidgets);
    expect(find.text('París'), findsNothing);
    expect(find.text('Lisboa'), findsWidgets);

    expect(env.wrapped.saved, isEmpty);
    await tester.tap(find.text('Guardar Wrapped'));
    await tester.pumpAndSettle();
    expect(env.wrapped.saved.single.trips.map((trip) => trip.id), [
      'roma',
      'lisboa',
    ]);
    expect(
      env.wrapped.saved.single.trips.map((trip) => trip.transportOverride),
      [TripTransport.bus, TripTransport.train],
    );
    expect(env.options.values.values.single.styleId, 'cinematic');
  });

  testWidgets('A Timeline stop allows independent choices for both legs', (
    tester,
  ) async {
    final date = DateTime(DateTime.now().year, 6, 1);
    const madrid = GeoPoint(40.4168, -3.7038);
    const barcelona = GeoPoint(41.3874, 2.1686);
    const palma = GeoPoint(39.5696, 2.6502);
    final trip = Trip(
      id: 'islands',
      origin: 'Madrid',
      originPoint: madrid,
      destination: 'Palma',
      stops: const [palma],
      source: TripSource.manual,
      startDate: date,
      endDate: date,
    );
    final env = await _pumpHome(
      tester,
      trips: [trip],
      history: TimelineHistory([
        TimelineRecord(start: date, end: date, location: madrid),
        TimelineRecord(
          start: date.add(const Duration(hours: 3)),
          end: date.add(const Duration(hours: 4)),
          location: barcelona,
        ),
        TimelineRecord(
          start: date.add(const Duration(hours: 6)),
          end: date.add(const Duration(hours: 6)),
          location: palma,
        ),
      ]),
    );
    await _openSetup(tester);
    expect(find.textContaining('Tramo 1'), findsOneWidget);
    expect(find.textContaining('Tramo 2'), findsOneWidget);
    final generate = find.byKey(const ValueKey('style-generate-confirm'));
    await _selectTransport(tester, 'islands-1', TripTransport.train);
    expect(tester.widget<FilledButton>(generate).onPressed, isNull);
    await _selectTransport(tester, 'islands-2', TripTransport.plane);
    expect(tester.widget<FilledButton>(generate).onPressed, isNotNull);
    await tester.tap(generate);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar Wrapped'));
    await tester.pumpAndSettle();
    final saved = TravelWrapped.fromJson(env.wrapped.saved.single.toJson());
    expect(saved.legTransports['islands'], [
      TripTransport.train,
      TripTransport.plane,
    ]);
    expect(saved.recordedPaths['islands']!.stops, hasLength(3));
    expect(saved.routedLegs['islands'], hasLength(2));
    expect(saved.hasNetworkRoutes, isTrue);
    final railway = saved.routedLegs['islands']!.first;
    expect(railway.points.length, greaterThanOrEqualTo(2));
    expect(railway.points.last.distanceTo(barcelona), lessThan(1));
    expect(
      saved.routedLegs['islands']!.last.points.first.label,
      barcelona.label,
    );
    expect(trip.transportOverride, isNull);
  });

  testWidgets('Only included trips require a transport choice', (tester) async {
    final date = DateTime(DateTime.now().year, 3);
    await _pumpHome(
      tester,
      trips: [
        ..._threeTrips(),
        Trip(
          id: 'madrid',
          destination: 'Madrid',
          startDate: date,
          endDate: date,
          source: TripSource.manual,
        ),
      ],
    );
    await _openSetup(tester);
    final generate = find.byKey(const ValueKey('style-generate-confirm'));
    expect(tester.widget<FilledButton>(generate).onPressed, isNull);
    await _toggleDestination(tester, 'madrid');
    expect(tester.widget<FilledButton>(generate).onPressed, isNotNull);
    await _toggleDestination(tester, 'madrid');
    await _selectTransport(tester, 'madrid', TripTransport.train);
    expect(tester.widget<FilledButton>(generate).onPressed, isNotNull);
    await tester.tap(find.byKey(const ValueKey('style-generate-cancel')));
    await tester.pumpAndSettle();
  });

  testWidgets('Excluding all destinations disables generation with a reason', (
    tester,
  ) async {
    final env = await _pumpHome(tester);
    await _openSetup(tester);

    await tester.tap(find.byKey(const ValueKey('destinations-none')));
    await tester.pump();
    expect(find.textContaining('0 destinos'), findsOneWidget);
    expect(
      find.text('Elige al menos un destino para generar tu vídeo.'),
      findsOneWidget,
    );
    final disabledButton = tester.widget<FilledButton>(
      find.byKey(const ValueKey('style-generate-confirm')),
    );
    expect(disabledButton.onPressed, isNull);

    await tester.tap(find.byKey(const ValueKey('destinations-all')));
    await tester.pump();
    expect(find.textContaining('3 destinos'), findsOneWidget);
    expect(
      find.text('Elige al menos un destino para generar tu vídeo.'),
      findsNothing,
    );
    final enabledButton = tester.widget<FilledButton>(
      find.byKey(const ValueKey('style-generate-confirm')),
    );
    expect(enabledButton.onPressed, isNotNull);
    expect(env.wrapped.saved, isEmpty);
    expect(env.options.values, isEmpty);

    await tester.tap(find.byKey(const ValueKey('style-generate-cancel')));
    await tester.pumpAndSettle();
  });

  testWidgets('Choosing a style generates the Wrapped with that style', (
    tester,
  ) async {
    final env = await _pumpHome(tester);
    await _openSetup(tester);
    await _selectStyle(tester, 'polaroid');

    expect(
      find.text('3 destinos · Estilo Polaroid · unos 35 segundos'),
      findsOneWidget,
    );
    expect(env.wrapped.saved, isEmpty);
    expect(env.options.values, isEmpty);

    await tester.tap(find.byKey(const ValueKey('style-generate-confirm')));
    await tester.pumpAndSettle();

    expect(find.text('Tu año en viajes'), findsOneWidget);
    expect(env.wrapped.saved, isEmpty);
    expect(env.options.values, hasLength(1));
    final saved = env.options.values.values.single;
    expect(saved.styleId, 'polaroid');
    expect(saved.themeId, 'postal');
    expect(saved.mapStyleId, 'light');
    expect(env.preferences.preferences, const WrappedVideoPreferences());
    expect(env.preferences.saveCount, 0);
  });

  testWidgets('Going back from setup creates nothing', (tester) async {
    final env = await _pumpHome(tester);
    await _openSetup(tester);
    await _selectStyle(tester, 'darkMap');
    await _toggleDestination(tester, 'paris');

    await tester.tap(find.byKey(const ValueKey('style-generate-cancel')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('wrapped-setup-page')), findsNothing);
    expect(find.text('Tu año en viajes'), findsNothing);
    expect(find.text('Tus recuerdos de viaje'), findsOneWidget);
    expect(env.wrapped.saved, isEmpty);
    expect(env.options.values, isEmpty);
    expect(env.preferences.preferences, const WrappedVideoPreferences());
    expect(env.preferences.saveCount, 0);
  });

  testWidgets('Remembering a style still opens the transport review', (
    tester,
  ) async {
    final env = await _pumpHome(tester);
    await _openSetup(tester);
    await _selectStyle(tester, 'darkMap');
    await tester.tap(find.byKey(const ValueKey('remember-style-choice')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('style-generate-confirm')));
    await tester.pumpAndSettle();

    expect(find.text('Tu año en viajes'), findsOneWidget);
    expect(env.preferences.preferences.defaultStyleId, 'darkMap');
    expect(env.preferences.preferences.askStyleOnGenerate, isFalse);
    expect(env.preferences.saveCount, 1);
    expect(env.options.values.values.single.styleId, 'darkMap');

    Navigator.of(tester.element(find.text('Tu año en viajes'))).pop();
    await tester.pumpAndSettle();
    final generate = find.text('Generar Wrapped');
    await tester.ensureVisible(generate);
    await tester.tap(generate);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('wrapped-setup-page')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('destination-transport-roma')),
      findsOneWidget,
    );
    expect(find.byType(GenericStylePreview), findsNothing);
    await tester.tap(find.byKey(const ValueKey('style-generate-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('Tu año en viajes'), findsOneWidget);
    expect(env.preferences.saveCount, 1);
    expect(env.options.values, hasLength(2));
    for (final options in env.options.values.values) {
      expect(options.styleId, 'darkMap');
      expect(options.themeId, 'noche');
      expect(options.mapStyleId, 'dark');
    }

    await tester.tap(find.text('Guardar Wrapped'));
    await tester.pumpAndSettle();
    expect(env.wrapped.saved.single.trips, hasLength(3));
  });

  testWidgets('Habitual style is preselected and labelled as such', (
    tester,
  ) async {
    final env = await _pumpHome(
      tester,
      preferences: const WrappedVideoPreferences(defaultStyleId: 'darkMap'),
    );
    await _openSetup(tester);

    expect(
      find.text('3 destinos · Estilo Mapa oscuro · unos 35 segundos'),
      findsOneWidget,
    );
    final card = find.byKey(const ValueKey('style-card-darkMap'));
    await tester.ensureVisible(card);
    await tester.pump();
    expect(
      find.descendant(of: card, matching: find.text('Tu estilo habitual')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('style-generate-cancel')));
    await tester.pumpAndSettle();

    expect(env.wrapped.saved, isEmpty);
    expect(env.options.values, isEmpty);
    expect(env.preferences.saveCount, 0);
  });

  testWidgets('Only the selected generic preview animates', (tester) async {
    _useTallSurface(tester);
    final trips = _threeTrips();
    await tester.pumpWidget(
      MaterialApp(
        theme: TripplyTheme.light,
        home: WrappedSetupPage(
          year: DateTime.now().year,
          trips: trips,
          defaultStyleId: 'cinematic',
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    Map<String, double> progressByStyle() => {
      for (final preview in tester.widgetList<GenericStylePreview>(
        find.byType(GenericStylePreview),
      ))
        preview.styleId: preview.progress,
    };

    final initial = progressByStyle();
    expect(initial['cinematic'], greaterThan(0));
    expect(initial['polaroid'], .35);
    expect(initial['darkMap'], .35);
    await tester.pump(const Duration(milliseconds: 600));
    final later = progressByStyle();
    expect(later['cinematic'], isNot(initial['cinematic']));
    expect(later['polaroid'], .35);
    expect(later['darkMap'], .35);

    await tester.ensureVisible(
      find.byKey(const ValueKey('style-card-polaroid')),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('style-card-polaroid')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final switchedBefore = progressByStyle();
    await tester.pump(const Duration(milliseconds: 600));
    final switchedAfter = progressByStyle();
    expect(switchedAfter['polaroid'], isNot(switchedBefore['polaroid']));
    expect(switchedAfter['cinematic'], .35);
    expect(switchedAfter['darkMap'], .35);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('Reduce motion pauses previews and describes them accessibly', (
    tester,
  ) async {
    _useTallSurface(tester);
    final handle = tester.ensureSemantics();
    final trips = _threeTrips();
    await tester.pumpWidget(
      MaterialApp(
        theme: TripplyTheme.light,
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(800, 915),
            disableAnimations: true,
          ),
          child: WrappedSetupPage(
            year: DateTime.now().year,
            trips: trips,
            defaultStyleId: 'polaroid',
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(
      find.bySemanticsLabel(RegExp('Vista previa pausada')),
      findsOneWidget,
    );
    for (final preview in tester.widgetList<GenericStylePreview>(
      find.byType(GenericStylePreview),
    )) {
      expect(preview.progress, .35);
    }
    expect(
      find.text('3 destinos · Estilo Polaroid · unos 35 segundos'),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    handle.dispose();
  });
}
