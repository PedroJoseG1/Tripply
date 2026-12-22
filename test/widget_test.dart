import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/main.dart';
import 'package:tripply/onboarding/onboarding_store.dart';
import 'package:tripply/trips/gallery_service.dart';
import 'package:tripply/trips/trip.dart';
import 'package:tripply/trips/trip_store.dart';
import 'package:tripply/trips/whatsapp_correlation.dart';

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

class FakeGallery implements GalleryService {
  FakeGallery(this.result);

  final GalleryScan result;

  @override
  Future<GalleryScan> scan({required void Function(String) onProgress}) async =>
      result;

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

void main() {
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
      await tester.tap(find.text('Acceder a la galería'));
      await tester.pumpAndSettle();
      expect(find.textContaining('desde ${year - 3}'), findsOneWidget);
      await tester.tap(find.text('Año actual ($year)'));
      await tester.pumpAndSettle();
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
    await tester.tap(find.text('Acceder a la galería'));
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
    await tester.tap(find.text('Acceder a la galería'));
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
    await tester.tap(find.text('Acceder a la galería'));
    await tester.pumpAndSettle();
    expect(find.textContaining('desde 2024'), findsOneWidget);
    await selectWrappedYear(tester, 2025);
    expect(find.text('Wrapped 2025'), findsOneWidget);
    final save = find.text('Guardar todos los detectados');
    await tester.scrollUntilVisible(save, 150);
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
