import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/main.dart';
import 'package:tripply/onboarding/onboarding_store.dart';
import 'package:tripply/trips/detection_settings.dart';
import 'package:tripply/trips/gallery_service.dart';
import 'package:tripply/trips/trip.dart';
import 'package:tripply/trips/trip_store.dart';
import 'package:tripply/trips/whatsapp_correlation.dart';
import 'package:tripply/wrapped/animation/wrapped_export_dialog.dart';
import 'package:tripply/wrapped/travel_wrapped.dart';
import 'package:tripply/wrapped/wrapped_library_page.dart';
import 'package:tripply/wrapped/wrapped_store.dart';
import 'package:tripply/timeline/timeline_history.dart';
import 'package:tripply/timeline/timeline_store.dart';
import 'package:tripply/trips/trip_detector.dart';

import 'memory_wrapped_video_stores.dart';

class MemoryTripStore implements TripStore {
  List<Trip> trips = [];

  @override
  Future<List<Trip>> load() async => List.of(trips);

  @override
  Future<void> save(List<Trip> trips) async => this.trips = List.of(trips);
}

class MemoryOnboardingStore implements OnboardingStore {
  MemoryOnboardingStore({this.completed = true});
  bool completed;

  @override
  Future<bool> isCompleted() async => completed;

  @override
  Future<void> complete() async {
    completed = true;
  }
}

class MemoryWrappedStore implements WrappedStore {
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

class MemoryTimelineStore implements TimelineStore {
  MemoryTimelineStore({this.selectedFile});
  final TimelineHistory? selectedFile;
  TimelineHistory? history;

  @override
  Future<TimelineHistory?> load() async => history;

  @override
  Future<TimelineHistory?> importFromPicker() async => history = selectedFile;

  @override
  Future<TimelineHistory> importFromSharedFile(String path) async =>
      history = selectedFile!;

  @override
  Future<void> remove() async {
    history = null;
  }
}

class FakeGallery implements GalleryService {
  FakeGallery(this.result);

  final GalleryScan result;
  TimelineHistory? receivedTimeline;
  int scanCount = 0;

  @override
  Future<GalleryScan> scan({
    required void Function(GalleryProgress) onProgress,
    TimelineHistory? timeline,
  }) async {
    scanCount++;
    receivedTimeline = timeline;
    return result;
  }

  @override
  Future<void> openSettings() async {}

  @override
  void configureDetection(DetectionSettings settings) {}

  @override
  void cancelScan() {}
}

class ProgressGallery implements GalleryService {
  final completion = Completer<GalleryScan>();
  late ValueChanged<GalleryProgress> update;

  @override
  Future<GalleryScan> scan({
    required ValueChanged<GalleryProgress> onProgress,
    TimelineHistory? timeline,
  }) {
    update = onProgress;
    return completion.future;
  }

  @override
  Future<void> openSettings() async {}

  @override
  void configureDetection(DetectionSettings settings) {}

  @override
  void cancelScan() {}
}

Future<void> selectWrappedYear(WidgetTester tester, int year) async {
  await tester.tap(find.text('Seleccionar otro año'));
  await tester.pumpAndSettle();
  final yearFinder = find.text('$year');
  await tester.scrollUntilVisible(
    yearFinder,
    -150,
    scrollable: find.descendant(
      of: find.byType(YearPicker),
      matching: find.byType(Scrollable),
    ),
  );
  await tester.ensureVisible(yearFinder);
  await tester.tap(yearFinder);
  await tester.pumpAndSettle();
}

Future<void> tapGalleryAccess(WidgetTester tester) async {
  final access = find.text('Acceder a la galería');
  await tester.scrollUntilVisible(access, 150);
  await tester.ensureVisible(access);
  await tester.pumpAndSettle();
  await tester.tap(access);
}

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const shareChannel = MethodChannel('tripply/timeline_share');
  setUp(() {
    TestWidgetsFlutterBinding.instance.platformDispatcher.localesTestValue =
        const [Locale('es')];
  });
  setUp(
    () => messenger.setMockMethodCallHandler(shareChannel, (_) async => null),
  );

  testWidgets('No free export when the rewarded ad is unavailable', (
    tester,
  ) async {
    bool? create;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                create = await showDialog<bool>(
                  context: context,
                  builder: (_) => const WrappedExportDialog(),
                );
              },
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(
      find.text('No hay anuncios disponibles en este momento.'),
      findsOneWidget,
    );
    expect(find.text('Crear con marca de agua'), findsNothing);
    expect(find.textContaining('Crear sin anuncio'), findsNothing);
    expect(
      tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
      isNull,
    );
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(create, isFalse);
  });

  testWidgets('Tripply uses the preferred supported system language', (
    tester,
  ) async {
    final dispatcher = tester.platformDispatcher;
    addTearDown(dispatcher.clearLocalesTestValue);
    for (final (locale, title) in const [
      (Locale('en', 'US'), 'My Wrappeds'),
      (Locale('pt', 'BR'), 'Os meus Wrappeds'),
      (Locale('fr', 'CA'), 'Mes Wrappeds'),
      (Locale('de', 'AT'), 'Meine Wrappeds'),
      (Locale('ja'), 'Mis Wrappeds'),
    ]) {
      dispatcher.localesTestValue = [locale];
      await tester.pumpWidget(
        TripplyApp(
          timelineStore: MemoryTimelineStore(),
          store: MemoryTripStore(),
          onboardingStore: MemoryOnboardingStore(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
    }
  });

  testWidgets('Timeline export guide opens Google settings on Android', (
    tester,
  ) async {
    var opened = false;
    messenger.setMockMethodCallHandler(shareChannel, (call) async {
      if (call.method == 'openTimelineSettings') {
        opened = true;
        return true;
      }
      return null;
    });
    await tester.pumpWidget(
      TripplyApp(
        timelineStore: MemoryTimelineStore(),
        store: MemoryTripStore(),
        onboardingStore: MemoryOnboardingStore(),
      ),
    );
    await tester.pumpAndSettle();
    final help = find.text('Cómo exportar');
    await tester.scrollUntilVisible(help, 150);
    await tester.ensureVisible(help);
    await tester.pumpAndSettle();
    await tester.tap(help);
    await tester.pumpAndSettle();
    expect(find.text('Descarga tu Cronología'), findsOneWidget);
    expect(
      find.text('2. Pulsa Exportar datos de la Cronología.'),
      findsOneWidget,
    );
    expect(opened, isFalse);
    await tester.tap(find.text('Abrir ajustes de Google'));
    await tester.pumpAndSettle();
    expect(opened, isTrue);
  });

  testWidgets('A shared Timeline asks before analyzing gallery metadata', (
    tester,
  ) async {
    const channel = MethodChannel('tripply/timeline_share');
    final messenger = tester.binding.defaultBinaryMessenger;
    String? pending = '/cache/timeline-share.json';
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'takeSharedTimeline');
      final path = pending;
      pending = null;
      return path;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final date = DateTime(DateTime.now().year, 1, 2);
    final history = TimelineHistory([
      TimelineRecord(start: date, end: date, location: const GeoPoint(40, -3)),
    ]);
    final store = MemoryTimelineStore(selectedFile: history);
    final gallery = FakeGallery(
      const GalleryScan(access: GalleryAccess.denied),
    );
    await tester.pumpWidget(
      TripplyApp(
        timelineStore: store,
        gallery: gallery,
        store: MemoryTripStore(),
        onboardingStore: MemoryOnboardingStore(),
      ),
    );
    await tester.pumpAndSettle();
    expect(store.history, same(history));
    expect(gallery.scanCount, 0);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.textContaining('coordenadas y nombres de álbumes'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Analizar fotos'));
    await tester.pumpAndSettle();
    expect(gallery.receivedTimeline, same(history));
    expect(gallery.scanCount, 1);

    pending = '/cache/timeline-share-next.json';
    await messenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('timelineShared'),
      ),
      (_) {},
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(gallery.scanCount, 1);
  });

  testWidgets(
    'Timeline import triggers a gallery scan and requires confirmation before saving',
    (tester) async {
      final year = DateTime.now().year;
      final date = DateTime(year, 1, 2);
      const point = GeoPoint(40.4168, -3.7038);
      final history = TimelineHistory([
        TimelineRecord(
          start: date,
          end: date.add(const Duration(hours: 2)),
          location: point,
        ),
      ]);
      final timelineStore = MemoryTimelineStore(selectedFile: history);
      final trips = MemoryTripStore();
      final match = PhotoMetadata(
        id: 'camera-no-gps',
        takenAt: date,
        location: point,
        fromTimeline: true,
      );
      final suggestion = Trip(
        id: 'suggestion-madrid',
        destination: 'Madrid',
        startDate: date,
        endDate: date.add(const Duration(hours: 2)),
        source: TripSource.gallery,
        stops: const [point],
        confidence: TripConfidence.medium,
      );
      final gallery = FakeGallery(
        GalleryScan(
          access: GalleryAccess.full,
          totalPhotos: 1,
          oldestPhotoDate: date,
          timelineMatches: [match],
          geotaggedRecords: [match],
          trips: [suggestion],
        ),
      );
      await tester.pumpWidget(
        TripplyApp(
          timelineStore: timelineStore,
          store: trips,
          gallery: gallery,
          onboardingStore: MemoryOnboardingStore(),
        ),
      );
      await tester.pumpAndSettle();
      final import = find.text('Importar Cronología');
      await tester.scrollUntilVisible(import, 150);
      await tester.ensureVisible(import);
      await tester.pumpAndSettle();
      await tester.tap(import);
      await tester.pumpAndSettle();
      expect(gallery.scanCount, 0);
      await tester.tap(find.text('Analizar fotos'));
      await tester.pumpAndSettle();
      expect(gallery.receivedTimeline, same(history));
      await tester.tap(find.text('Año actual ($year)'));
      await tester.pumpAndSettle();
      final review = find.text('Añadir fotos sugeridas (1)');
      await tester.scrollUntilVisible(review, 150);
      await tester.ensureVisible(review);
      await tester.pumpAndSettle();
      expect(trips.trips, isEmpty);
      await tester.tap(review);
      await tester.pumpAndSettle();
      expect(find.text('Revisar Cronología'), findsOneWidget);
      expect(trips.trips, isEmpty);
      await tester.tap(find.text('Confirmar 1 foto'));
      await tester.pumpAndSettle();
      expect(trips.trips.single.timelinePhotoCount, 1);
      expect(trips.trips.single.photoIds, isEmpty);
    },
  );
  testWidgets(
    'Photos without valid coordinates are distinguished from denied permission',
    (tester) async {
      final year = DateTime.now().year;
      await tester.pumpWidget(
        TripplyApp(
          timelineStore: MemoryTimelineStore(),
          store: MemoryTripStore(),
          onboardingStore: MemoryOnboardingStore(),
          gallery: FakeGallery(
            GalleryScan(
              access: GalleryAccess.full,
              totalPhotos: 5,
              hasMediaLocationAccess: true,
              oldestPhotoDate: DateTime(year),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapGalleryAccess(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Año actual ($year)'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('5 fotos con el permiso de ubicación concedido'),
        findsOneWidget,
      );
      expect(find.text('Abrir Ajustes'), findsNothing);
    },
  );
  testWidgets('Gallery access and original GPS permission are distinguished', (
    tester,
  ) async {
    final year = DateTime.now().year;
    await tester.pumpWidget(
      TripplyApp(
        timelineStore: MemoryTimelineStore(),
        store: MemoryTripStore(),
        onboardingStore: MemoryOnboardingStore(),
        gallery: FakeGallery(
          GalleryScan(
            access: GalleryAccess.full,
            totalPhotos: 5,
            hasMediaLocationAccess: false,
            oldestPhotoDate: DateTime(year),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tapGalleryAccess(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Año actual ($year)'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Android ha denegado la ubicación original'),
      findsOneWidget,
    );
    expect(find.text('Abrir Ajustes'), findsOneWidget);
  });
  testWidgets(
    'Gallery analysis displays determinate progress and photo counts',
    (tester) async {
      final gallery = ProgressGallery();
      await tester.pumpWidget(
        TripplyApp(
          timelineStore: MemoryTimelineStore(),
          store: MemoryTripStore(),
          gallery: gallery,
          onboardingStore: MemoryOnboardingStore(),
        ),
      );
      await tester.pumpAndSettle();
      await tapGalleryAccess(tester);
      await tester.pump();
      gallery.update(const GalleryProgress('Analizando fotos: 50 de 100', .4));
      await tester.pumpAndSettle();
      final bar = find.byType(LinearProgressIndicator);
      expect(tester.widget<LinearProgressIndicator>(bar).value, .4);
      expect(find.text('Analizando fotos: 50 de 100'), findsOneWidget);
      expect(find.text('40 %'), findsOneWidget);
      gallery.update(const GalleryProgress('Revisando álbumes: 1 de 2', .86));
      await tester.pumpAndSettle();
      expect(tester.widget<LinearProgressIndicator>(bar).value, .86);
      expect(find.text('86 %'), findsOneWidget);
      gallery.completion.complete(
        const GalleryScan(access: GalleryAccess.denied),
      );
      await tester.pumpAndSettle();
      expect(bar, findsNothing);
    },
  );
  testWidgets(
    'A new Wrapped is saved from confirmed trips only and can be reopened',
    (tester) async {
      final year = DateTime.now().year;
      final trips = MemoryTripStore()
        ..trips = [
          Trip(
            id: 'confirmed',
            destination: 'París confirmado',
            transportOverride: TripTransport.train,
            startDate: DateTime(year, 1, 1),
            endDate: DateTime(year, 1, 1),
            source: TripSource.manual,
          ),
          Trip(
            id: 'older',
            destination: 'Viaje de otro año',
            startDate: DateTime(year - 1),
            endDate: DateTime(year - 1),
            source: TripSource.manual,
          ),
        ];
      final store = MemoryWrappedStore();
      final videoPreferences = MemoryWrappedVideoPreferencesStore();
      final videoOptions = MemoryWrappedVideoOptionsStore();
      final suggestion = Trip(
        id: 'suggestion',
        destination: 'Viaje sin confirmar',
        startDate: DateTime(year, 1, 1),
        endDate: DateTime(year, 1, 1),
        source: TripSource.gallery,
      );
      await tester.pumpWidget(
        TripplyApp(
          timelineStore: MemoryTimelineStore(),
          store: trips,
          onboardingStore: MemoryOnboardingStore(),
          wrappedStore: store,
          videoPreferencesStore: videoPreferences,
          videoOptionsStore: videoOptions,
          gallery: FakeGallery(
            GalleryScan(
              access: GalleryAccess.full,
              totalPhotos: 2,
              oldestPhotoDate: DateTime(year - 1),
              trips: [suggestion],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapGalleryAccess(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Año actual ($year)'));
      await tester.pumpAndSettle();
      final generate = find.text('Generar Wrapped');
      await tester.scrollUntilVisible(generate, -150);
      await tester.ensureVisible(generate);
      await tester.pumpAndSettle();
      await tester.tap(generate);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Prepara tu Wrapped'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('style-generate-confirm')));
      await tester.pumpAndSettle();
      expect(find.text('Tu año en viajes'), findsOneWidget);
      expect(find.text('París confirmado'), findsOneWidget);
      expect(find.text('Viaje sin confirmar'), findsNothing);
      expect(find.text('Viaje de otro año'), findsNothing);
      expect(store.saved, isEmpty);
      await tester.tap(find.text('Guardar Wrapped'));
      await tester.pumpAndSettle();
      expect(store.saved.single.trips.single.id, 'confirmed');
      await tester.tap(find.text('Volver'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mis Wrappeds'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wrapped $year'));
      await tester.pumpAndSettle();
      expect(find.text('París confirmado'), findsOneWidget);
      expect(find.text('Guardar Wrapped'), findsNothing);
    },
  );
  testWidgets('Saved Wrappeds can be deleted from Mis Wrappeds', (
    tester,
  ) async {
    final year = DateTime.now().year;
    final store = MemoryWrappedStore();
    await store.save(
      TravelWrapped.create(
        year: year,
        confirmedTrips: [
          Trip(
            id: 'delete-me',
            destination: 'París',
            startDate: DateTime(year, 1, 1),
            endDate: DateTime(year, 1, 2),
            source: TripSource.manual,
          ),
        ],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(home: WrappedLibraryPage(store: store)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Wrapped $year'), findsOneWidget);

    await tester.tap(find.byTooltip('Eliminar Wrapped'));
    await tester.pumpAndSettle();
    expect(find.text('¿Eliminar este Wrapped?'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(store.saved, hasLength(1));

    await tester.tap(find.byTooltip('Eliminar Wrapped'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    expect(store.saved, isEmpty);
    expect(find.text('Aún no tienes Wrappeds guardados'), findsOneWidget);
  });

  testWidgets('Stories advance automatically and can be skipped', (
    tester,
  ) async {
    final onboarding = MemoryOnboardingStore(completed: false);
    await tester.pumpWidget(
      TripplyApp(
        timelineStore: MemoryTimelineStore(),
        store: MemoryTripStore(),
        onboardingStore: onboarding,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(seconds: 13));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Tus fotos cuentan la historia'), findsOneWidget);
    await tester.tap(find.text('Omitir'));
    await tester.pumpAndSettle();
    expect(onboarding.completed, isTrue);
    expect(find.text('Tus recuerdos de viaje'), findsOneWidget);
  });
  testWidgets('First launch shows the stories and remembers completion', (
    tester,
  ) async {
    final onboarding = MemoryOnboardingStore(completed: false);
    await tester.pumpWidget(
      TripplyApp(
        timelineStore: MemoryTimelineStore(),
        store: MemoryTripStore(),
        onboardingStore: onboarding,
      ),
    );
    await tester.pump();
    expect(find.text('Tu año, en un viaje'), findsOneWidget);
    for (final title in [
      'Tus fotos cuentan la historia',
      'Elige tu Wrapped',
      'Tus recuerdos se quedan contigo',
    ]) {
      await tester.tap(find.text('Siguiente'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text(title), findsOneWidget);
    }
    await tester.tap(find.text('Empezar'));
    await tester.pumpAndSettle();
    expect(onboarding.completed, isTrue);
    expect(find.text('Tus recuerdos de viaje'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      TripplyApp(
        timelineStore: MemoryTimelineStore(),
        store: MemoryTripStore(),
        onboardingStore: onboarding,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tu año, en un viaje'), findsNothing);
    expect(find.text('Tus recuerdos de viaje'), findsOneWidget);
  });
  testWidgets(
    'Wrapped switches between current and older years without deleting trips',
    (tester) async {
      final year = DateTime.now().year;
      final past = Trip(
        id: 'past',
        destination: 'Viaje anterior',
        startDate: DateTime(year - 1, 1, 1),
        endDate: DateTime(year - 1, 1, 2),
        source: TripSource.gallery,
      );
      final present = Trip(
        id: 'present',
        destination: 'Viaje actual',
        startDate: DateTime(year, 1, 1),
        endDate: DateTime(year, 1, 1),
        source: TripSource.gallery,
      );
      final store = MemoryTripStore()..trips = [past, present];
      await tester.pumpWidget(
        TripplyApp(
          timelineStore: MemoryTimelineStore(),
          onboardingStore: MemoryOnboardingStore(),
          store: store,
          gallery: FakeGallery(
            GalleryScan(
              access: GalleryAccess.full,
              totalPhotos: 2,
              oldestPhotoDate: DateTime(year - 3),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapGalleryAccess(tester);
      await tester.pumpAndSettle();
      expect(find.textContaining('desde ${year - 3}'), findsOneWidget);
      await tester.tap(find.text('Año actual ($year)'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Wrapped $year'), -150);
      expect(find.text('Wrapped $year'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Viaje actual'), 150);
      expect(find.text('Viaje anterior'), findsNothing);
      final change = find.text('Cambiar año');
      await tester.scrollUntilVisible(change, -150);
      await tester.ensureVisible(change);
      await tester.tap(change);
      await tester.pumpAndSettle();
      await selectWrappedYear(tester, year - 1);
      expect(find.text('Wrapped ${year - 1}'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Viaje anterior'), 150);
      expect(find.text('Viaje actual'), findsNothing);
      expect(store.trips, hasLength(2));
    },
  );
  testWidgets('WhatsApp photos are saved only after explicit confirmation', (
    tester,
  ) async {
    final trip = Trip(
      id: 'gallery-1',
      destination: 'París',
      startDate: DateTime(2025, 5, 1),
      endDate: DateTime(2025, 5, 3),
      source: TripSource.gallery,
      stops: const [GeoPoint(48.85, 2.35)],
      photoIds: const ['gps'],
    );
    final store = MemoryTripStore()..trips = [trip];
    await tester.pumpWidget(
      TripplyApp(
        timelineStore: MemoryTimelineStore(),
        onboardingStore: MemoryOnboardingStore(),
        store: store,
        gallery: FakeGallery(
          GalleryScan(
            access: GalleryAccess.full,
            totalPhotos: 2,
            geotaggedPhotos: 1,
            oldestPhotoDate: DateTime(2025, 5, 1),
            trips: [trip],
            whatsappPhotos: [
              WhatsAppPhoto(
                id: 'wa',
                name: 'IMG-20250502-WA0001.jpg',
                date: DateTime(2025, 5, 2),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tapGalleryAccess(tester);
    await tester.pumpAndSettle();
    await selectWrappedYear(tester, 2025);
    expect(store.trips.single.confirmedPhotos, isEmpty);
    final review = find.text('Revisar WhatsApp (1)');
    await tester.scrollUntilVisible(review, 150);
    await tester.ensureVisible(review);
    await tester.pumpAndSettle();
    await tester.tap(review);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmar ubicación'));
    await tester.pumpAndSettle();
    expect(store.trips.single.confirmedPhotos, isEmpty);
    await tester.tap(find.text('Guardar confirmaciones (1)'));
    await tester.pumpAndSettle();
    expect(store.trips.single.confirmedPhotos.single.id, 'wa');
    expect(find.text('Revisar WhatsApp (1)'), findsNothing);
  });
  testWidgets('Tripply shows its home screen', (WidgetTester tester) async {
    await tester.pumpWidget(
      TripplyApp(
        timelineStore: MemoryTimelineStore(),
        store: MemoryTripStore(),
        onboardingStore: MemoryOnboardingStore(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Tripply'), findsOneWidget);
    expect(find.text('Tus recuerdos de viaje'), findsOneWidget);
  });

  testWidgets('Manual entry works after gallery access is denied', (
    tester,
  ) async {
    final store = MemoryTripStore();
    await tester.pumpWidget(
      TripplyApp(
        timelineStore: MemoryTimelineStore(),
        onboardingStore: MemoryOnboardingStore(),
        store: store,
        gallery: FakeGallery(const GalleryScan(access: GalleryAccess.denied)),
      ),
    );
    await tester.pumpAndSettle();
    await tapGalleryAccess(tester);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('El acceso a la galería está denegado'),
      findsOneWidget,
    );
    final manual = find.text('Añadir viaje manualmente');
    await tester.scrollUntilVisible(manual, 150);
    await tester.tap(manual);
    await tester.pumpAndSettle();

    final save = find.text('Guardar viaje');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Introduce el destino de tu viaje.'), findsOneWidget);

    await tester.enterText(
      find.byType(TextFormField).first,
      'Lisboa, Portugal',
    );
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(store.trips, hasLength(1));
    expect(store.trips.single.destination, 'Lisboa, Portugal');
    expect(store.trips.single.source, TripSource.manual);
  });

  testWidgets('Gallery suggestions can be saved without duplicate reimports', (
    tester,
  ) async {
    final store = MemoryTripStore();
    final trip = Trip(
      id: 'gallery-1',
      destination: 'Lisboa',
      source: TripSource.gallery,
      startDate: DateTime(2025, 5, 1),
      endDate: DateTime(2025, 5, 3),
      photoIds: const ['1', '2'],
      stops: const [GeoPoint(38.72, -9.14)],
    );
    await tester.pumpWidget(
      TripplyApp(
        timelineStore: MemoryTimelineStore(),
        onboardingStore: MemoryOnboardingStore(),
        store: store,
        gallery: FakeGallery(
          GalleryScan(
            access: GalleryAccess.limited,
            totalPhotos: 2,
            geotaggedPhotos: 2,
            oldestPhotoDate: DateTime(2024),
            trips: [trip],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tapGalleryAccess(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('desde 2024'), findsOneWidget);
    await selectWrappedYear(tester, 2025);
    await tester.scrollUntilVisible(find.text('Wrapped 2025'), -150);
    expect(find.text('Wrapped 2025'), findsOneWidget);
    final save = find.text('Guardar todos los detectados');
    await tester.scrollUntilVisible(save, 150);
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(store.trips, hasLength(1));

    final rescan = find.text('Volver a analizar');
    await tester.scrollUntilVisible(rescan, -150);
    await tester.ensureVisible(rescan);
    await tester.pumpAndSettle();
    await tester.tap(rescan);
    await tester.pumpAndSettle();
    expect(find.text('Viajes detectados (1)'), findsNothing);
    expect(store.trips, hasLength(1));
  });

  testWidgets('Home menu opens the legal and privacy page', (tester) async {
    await tester.pumpWidget(
      TripplyApp(
        timelineStore: MemoryTimelineStore(),
        store: MemoryTripStore(),
        onboardingStore: MemoryOnboardingStore(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('home-more-menu')));
    await tester.pumpAndSettle();
    final legalItem = find.descendant(
      of: find.byType(PopupMenuItem<String>),
      matching: find.text('Legal y privacidad'),
    );
    expect(legalItem, findsOneWidget);
    await tester.tap(legalItem);
    await tester.pumpAndSettle();

    expect(find.text('Sobre Pibardos Labs'), findsOneWidget);
  });
}
