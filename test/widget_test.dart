import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/main.dart';
import 'package:tripply/onboarding/onboarding_store.dart';
import 'package:tripply/trips/gallery_service.dart';
import 'package:tripply/trips/trip.dart';
import 'package:tripply/trips/trip_store.dart';
import 'package:tripply/trips/whatsapp_correlation.dart';
import 'package:tripply/wrapped/travel_wrapped.dart';
import 'package:tripply/wrapped/wrapped_store.dart';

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
}

class FakeGallery implements GalleryService {
  FakeGallery(this.result);

  final GalleryScan result;

  @override
  Future<GalleryScan> scan({
    required void Function(GalleryProgress) onProgress,
  }) async => result;

  @override
  Future<void> openSettings() async {}
}

class ProgressGallery implements GalleryService {
  final completion = Completer<GalleryScan>();
  late ValueChanged<GalleryProgress> update;

  @override
  Future<GalleryScan> scan({
    required ValueChanged<GalleryProgress> onProgress,
  }) {
    update = onProgress;
    return completion.future;
  }

  @override
  Future<void> openSettings() async {}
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
  testWidgets('Gallery access and original GPS permission are distinguished', (
    tester,
  ) async {
    final year = DateTime.now().year;
    await tester.pumpWidget(
      TripplyApp(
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
      final suggestion = Trip(
        id: 'suggestion',
        destination: 'Viaje sin confirmar',
        startDate: DateTime(year, 1, 1),
        endDate: DateTime(year, 1, 1),
        source: TripSource.gallery,
      );
      await tester.pumpWidget(
        TripplyApp(
          store: trips,
          onboardingStore: MemoryOnboardingStore(),
          wrappedStore: store,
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
  testWidgets('Stories advance automatically and can be skipped', (
    tester,
  ) async {
    final onboarding = MemoryOnboardingStore(completed: false);
    await tester.pumpWidget(
      TripplyApp(store: MemoryTripStore(), onboardingStore: onboarding),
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
      TripplyApp(store: MemoryTripStore(), onboardingStore: onboarding),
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
      TripplyApp(store: MemoryTripStore(), onboardingStore: onboarding),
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

    await tester.tap(find.text('Guardar viaje'));
    await tester.pumpAndSettle();
    expect(find.text('Introduce el destino de tu viaje.'), findsOneWidget);

    await tester.enterText(
      find.byType(TextFormField).first,
      'Lisboa, Portugal',
    );
    await tester.tap(find.text('Guardar viaje'));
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
}
