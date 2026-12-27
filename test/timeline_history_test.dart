import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/timeline/timeline_history.dart';
import 'package:tripply/timeline/timeline_route.dart';
import 'package:tripply/trips/trip_route_cleaner.dart';
import 'package:tripply/wrapped/travel_wrapped.dart';
import 'package:tripply/timeline/timeline_photo_association.dart';
import 'package:tripply/timeline/local_place_resolver.dart';
import 'package:tripply/trips/trip.dart';
import 'package:tripply/trips/trip_detector.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const madrid = GeoPoint(40.4168, -3.7038);
  const paris = GeoPoint(48.8566, 2.3522);

  test(
    'A Wrapped saves only the recorded section between the matched stops',
    () {
      final date = DateTime(2025, 6, 1);
      const bend = GeoPoint(41, -3);
      const stop = GeoPoint(42, -2);
      const end = GeoPoint(43, -1);
      final trip = Trip(
        id: 'travel',
        destination: 'Destino',
        startDate: date,
        endDate: date,
        source: TripSource.manual,
        originPoint: madrid,
        stops: const [end],
      );
      final history = TimelineHistory([
        for (final (index, point) in [
          paris,
          madrid,
          bend,
          stop,
          end,
          paris,
        ].indexed)
          TimelineRecord(
            start: date.add(Duration(hours: index + 7)),
            end: date.add(
              Duration(hours: index + 7, minutes: index == 3 ? 15 : 0),
            ),
            location: point,
          ),
      ]);
      final original = TravelWrapped.create(year: 2025, confirmedTrips: [trip]);
      final saved = snapshotTimelineRoutes(original, history);
      final route = buildTripRoutes(
        TravelWrapped.fromJson(saved.toJson()),
      ).single;
      expect(route.path.points.map((point) => point.label), [
        madrid.label,
        bend.label,
        stop.label,
        end.label,
      ]);
      expect(route.path.stopIndices, {0, 2, 3});
      expect(
        route.distanceKm,
        closeTo(
          madrid.distanceTo(bend) +
              bend.distanceTo(stop) +
              stop.distanceTo(end),
          .01,
        ),
      );
      expect(original.recordedPaths, isEmpty);
      final unrelated = TimelineHistory([
        TimelineRecord(start: date, end: date, location: paris),
      ]);
      expect(
        snapshotTimelineRoutes(original, unrelated).recordedPaths,
        isEmpty,
      );
    },
  );

  test(
    'Android device export supports visits, path points and raw signals',
    () {
      final history = parseTimeline('''{
      "semanticSegments": [
        {"startTime":"2025-06-01T10:00:00+02:00","endTime":"2025-06-01T14:00:00+02:00","visit":{"topCandidate":{"placeLocation":{"latLng":"40.4168°, -3.7038°"}}}},
        {"startTime":"2025-06-02T10:00:00Z","endTime":"2025-06-02T12:00:00Z","timelinePath":[{"point":"48.8566°, 2.3522°","time":"2025-06-02T10:30:00Z"}]}
      ], "rawSignals":[{"position":{"LatLng":"48.8566°, 2.3522°","timestamp":"2025-06-03T08:00:00Z","accuracyMeters":20}}]
    }''');
      expect(history.records, hasLength(3));
      expect(
        history.locationAt(DateTime.utc(2025, 6, 1, 10))?.label,
        madrid.label,
      );
      expect(
        history.locationAt(DateTime.utc(2025, 6, 2, 10, 35))?.label,
        paris.label,
      );
      expect(
        history.locationAt(DateTime.utc(2025, 6, 3, 8))?.label,
        paris.label,
      );
      expect(history.locationAt(DateTime.utc(2025, 6, 3, 10)), isNull);
      expect(
        TimelineHistory.decode(
          history.encode(),
        ).locationAt(DateTime.utc(2025, 6, 1, 10))?.label,
        madrid.label,
      );
    },
  );

  test('iOS array export uses geo URIs and path offsets', () {
    final history = parseTimeline('''[
      {"startTime":"2025-08-03T10:00:00Z","endTime":"2025-08-03T12:00:00Z","visit":{"topCandidate":{"placeLocation":"geo:48.8566,2.3522"}}},
      {"startTime":"2025-08-04T10:00:00Z","timelinePath":[{"point":"geo:40.4168,-3.7038","durationMinutesOffsetFromStartTime":"45"}]}
    ]''');
    expect(
      history.locationAt(DateTime.utc(2025, 8, 3, 11))?.label,
      paris.label,
    );
    expect(
      history.locationAt(DateTime.utc(2025, 8, 4, 10, 45))?.label,
      madrid.label,
    );
  });

  test('Older Takeout files support E7 positions and semantic visits', () {
    final raw = parseTimeline(
      '''{"locations":[{"latitudeE7":404168000,"longitudeE7":-37038000,"timestamp":"2025-06-05T12:00:00Z"}]}''',
    );
    expect(raw.locationAt(DateTime.utc(2025, 6, 5, 12))?.label, madrid.label);
    final semantic = parseTimeline(
      '''{"timelineObjects":[{"placeVisit":{"location":{"latitudeE7":488566000,"longitudeE7":23522000},"duration":{"startTimestamp":"2025-06-05T09:00:00Z","endTimestamp":"2025-06-05T15:00:00Z"}}}]}''',
    );
    expect(
      semantic.locationAt(DateTime.utc(2025, 6, 5, 12))?.label,
      paris.label,
    );
    expect(() => parseTimeline('{"other":[]}'), throwsFormatException);
  });

  test(
    'Ambiguous travel positions and dates without data are not inferred',
    () {
      final start = DateTime(2025, 5, 5, 10);
      final history = TimelineHistory([
        TimelineRecord(start: start, end: start, location: madrid),
        TimelineRecord(
          start: start.add(const Duration(minutes: 10)),
          end: start.add(const Duration(minutes: 10)),
          location: paris,
        ),
      ]);
      expect(history.locationAt(start.add(const Duration(minutes: 5))), isNull);
      expect(history.locationOnDay(start), isNull);
      expect(
        history.locationAt(start.subtract(const Duration(hours: 2))),
        isNull,
      );
    },
  );

  test(
    'Inferred photo locations remain separate from EXIF GPS and can be rejected',
    () {
      final date = DateTime(2025, 6, 1);
      final direct = PhotoMetadata(id: 'gps', takenAt: date, location: madrid);
      final inferred = PhotoMetadata(
        id: 'timeline',
        takenAt: date.add(const Duration(days: 1)),
        location: paris,
        fromTimeline: true,
      );
      final trip = const TripDetector().detect([direct, inferred]).single;
      expect(trip.photoIds, ['gps']);
      expect(trip.timelinePhotoCount, 1);
      expect(
        Trip.fromJson(trip.toJson()).confirmedPhotos.single.source,
        ConfirmedPhotoSource.timeline,
      );
      final revised = reviseTimelineSuggestion(trip, [], [direct, inferred])!;
      expect(revised.allPhotoIds, ['gps']);
      expect(revised.stops.single.label, madrid.label);
      expect(revised.endDate, date);
    },
  );

  test('Conflicting points with identical capture times are discarded', () {
    final date = DateTime.utc(2025, 6, 1, 10);
    final history = TimelineHistory([
      TimelineRecord(start: date, end: date, location: madrid),
      TimelineRecord(start: date, end: date, location: paris),
    ]);
    expect(history.locationAt(date), isNull);
    expect(
      () => TimelineHistory.decode('{"version":1,"records":[]}'),
      throwsFormatException,
    );
  });

  test(
    'Existing confirmed trips can receive unique inferred photos without duplicates',
    () {
      final date = DateTime(2025, 6, 1);
      final trip = Trip(
        id: 'existing',
        destination: 'Madrid',
        startDate: date,
        endDate: date,
        source: TripSource.manual,
        stops: const [madrid],
      );
      final match = PhotoMetadata(
        id: 'new',
        takenAt: date,
        location: madrid,
        fromTimeline: true,
      );
      final wrong = PhotoMetadata(
        id: 'far',
        takenAt: date,
        location: paris,
        fromTimeline: true,
      );
      final proposed = timelinePhotosForTrip(trip, [trip], [match, wrong]);
      expect(proposed.single.id, 'new');
      final updated = trip.withConfirmedPhotos(proposed);
      expect(timelinePhotosForTrip(updated, [updated], [match]), isEmpty);
    },
  );

  test('Imported destinations use the local city catalog', () async {
    final resolver = await LocalPlaceResolver.load();
    expect(resolver.nameFor(madrid).toLowerCase(), contains('madrid'));
  });
}
