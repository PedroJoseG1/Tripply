import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/trips/photo_thumbnail.dart';
import 'package:tripply/trips/trip_photo_summary.dart';

void main() {
  testWidgets('A travel summary samples up to four distinct photos', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: TripPhotoSummary(photoIds: ['a', 'b', 'c', 'd', 'e', 'f', 'f']),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PhotoThumbnail), findsNWidgets(4));
    expect(find.text('+2'), findsOneWidget);
    final ids = tester
        .widgetList<PhotoThumbnail>(find.byType(PhotoThumbnail))
        .map((thumbnail) => thumbnail.id);
    expect(ids.first, 'a');
    expect(ids.last, 'f');
  });
}
