import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/theme/tripply_theme.dart';
import 'package:tripply/trips/trip.dart';
import 'package:tripply/wrapped/animation/wrapped_video_settings_sheet.dart';
import 'package:tripply/wrapped/travel_wrapped.dart';
import 'package:tripply/wrapped/video/wrapped_video_options.dart';
import 'package:tripply/wrapped/video/wrapped_video_theme.dart';

void main() {
  TravelWrapped wrapped() => TravelWrapped.create(
    year: 2025,
    confirmedTrips: [
      Trip(
        id: 'trip',
        destination: 'Roma',
        startDate: DateTime(2025, 4, 10),
        endDate: DateTime(2025, 4, 14),
        source: TripSource.gallery,
        photoIds: const ['p1', 'p2'],
      ),
    ],
  );

  Future<List<WrappedVideoOptions>> openSheet(WidgetTester tester) async {
    final changes = <WrappedVideoOptions>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: TripplyTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                builder: (_) => WrappedVideoSettingsSheet(
                  wrapped: wrapped(),
                  initialOptions: const WrappedVideoOptions(),
                  onChanged: changes.add,
                ),
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    return changes;
  }

  testWidgets('Edit title, cover photo and theme with live callbacks', (
    tester,
  ) async {
    final changes = await openSheet(tester);
    final titleField = find.byKey(const ValueKey('video-title-field'));
    expect(tester.widget<TextField>(titleField).controller!.text, 'Mi 2025');

    await tester.enterText(titleField, 'Verano 2025');
    await tester.pump();
    expect(changes.last.title, 'Verano 2025');

    await tester.enterText(titleField, '   ');
    await tester.pump();
    expect(changes.last.title, isNull);

    await tester.tap(find.byKey(const ValueKey('cover-photo-p2')));
    await tester.pumpAndSettle();
    expect(changes.last.coverPhotoId, 'p2');

    await tester.ensureVisible(find.byKey(const ValueKey('cover-photo-auto')));
    await tester.tap(find.byKey(const ValueKey('cover-photo-auto')));
    await tester.pumpAndSettle();
    expect(changes.last.coverPhotoId, isNull);

    final night = find.byKey(const ValueKey('video-theme-noche'));
    await tester.ensureVisible(night);
    await tester.tap(night);
    await tester.pumpAndSettle();
    expect(changes.last.themeId, 'noche');
    expect(
      find.text(wrappedVideoThemeById('noche').description),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('video-theme-postal')));
    await tester.pumpAndSettle();
    expect(changes.last.themeId, 'postal');

    final landscape = find.byKey(const ValueKey('video-format-landscape'));
    await tester.ensureVisible(landscape);
    await tester.tap(landscape);
    await tester.pumpAndSettle();
    expect(changes.last.formatId, 'landscape');
    expect(changes.last.themeId, 'postal');

    final square = find.byKey(const ValueKey('video-format-square'));
    await tester.ensureVisible(square);
    await tester.tap(square);
    await tester.pumpAndSettle();
    expect(changes.last.formatId, 'square');
  });

  testWidgets('Sheet explains missing photos and shows automatic cover', (
    tester,
  ) async {
    final wrappedNoPhotos = TravelWrapped.create(
      year: 2025,
      confirmedTrips: [
        Trip(
          id: 'manual',
          destination: 'Lisboa',
          startDate: DateTime(2025, 8, 1),
          endDate: DateTime(2025, 8, 3),
          source: TripSource.manual,
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: TripplyTheme.light,
        home: Scaffold(
          body: WrappedVideoSettingsSheet(
            wrapped: wrappedNoPhotos,
            initialOptions: const WrappedVideoOptions(),
            onChanged: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('no tiene fotos disponibles'), findsOneWidget);
    expect(find.byKey(const ValueKey('cover-photo-auto')), findsNothing);
    expect(find.text('Atardecer'), findsWidgets);
    expect(find.text('Noche'), findsWidgets);
    expect(find.text('Postal'), findsWidgets);
  });
}
