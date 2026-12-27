import 'dart:convert';
import 'dart:typed_data';

import '../trips/trip.dart';
import '../l10n/tripply_strings.dart';

class TimelineRecord {
  const TimelineRecord({
    required this.start,
    required this.end,
    required this.location,
  });

  final DateTime start;
  final DateTime end;
  final GeoPoint location;

  bool get isVisit => end.isAfter(start);

  List<num> toJson() => [
    start.millisecondsSinceEpoch,
    end.millisecondsSinceEpoch,
    location.latitude,
    location.longitude,
  ];
}

class TimelineHistory {
  TimelineHistory(Iterable<TimelineRecord> records)
    : records = List.unmodifiable(
        [...records]..sort((a, b) => a.start.compareTo(b.start)),
      ) {
    if (this.records.isEmpty) {
      throw FormatException(tr('La Cronología no contiene ubicaciones.'));
    }
    _visits = this.records.where((record) => record.isVisit).toList();
    _points = this.records.where((record) => !record.isVisit).toList();
    DateTime? latest;
    for (final visit in _visits) {
      if (latest == null || visit.end.isAfter(latest)) latest = visit.end;
      _visitMaxEnds.add(latest);
    }
  }

  final List<TimelineRecord> records;
  late final List<TimelineRecord> _visits;
  late final List<TimelineRecord> _points;
  final List<DateTime> _visitMaxEnds = [];

  DateTime get firstDate => records.first.start;
  late final DateTime lastDate = records.fold(
    records.last.end,
    (latest, record) => record.end.isAfter(latest) ? record.end : latest,
  );

  /// Local calendar dates are inclusive, including a visit already in progress.
  List<TimelineRecord> recordsForDates(DateTime start, DateTime end) {
    final first = start.toLocal();
    final last = end.toLocal();
    final from = DateTime(first.year, first.month, first.day);
    final until = DateTime(last.year, last.month, last.day + 1);
    final result = _visitsOverlapping(
      from,
      until.subtract(const Duration(microseconds: 1)),
    );
    var index = _lowerBound(_points, from);
    while (index < _points.length && _points[index].start.isBefore(until)) {
      result.add(_points[index++]);
    }
    return result..sort((a, b) => a.start.compareTo(b.start));
  }

  /// A visit provides a stronger match than a nearby timestamped position.
  /// Never extrapolate a route when the nearby observations disagree.
  GeoPoint? locationAt(DateTime time) {
    final visits = _visitsOverlapping(time, time);
    if (visits.isNotEmpty) {
      return _consistentLocation(visits, maxDistanceKm: 3);
    }

    const tolerance = Duration(minutes: 20);
    final candidates = <TimelineRecord>[];
    var index = _lowerBound(_points, time.subtract(tolerance));
    while (index < _points.length &&
        !_points[index].start.isAfter(time.add(tolerance))) {
      candidates.add(_points[index++]);
    }
    candidates.sort(
      (a, b) => a.start
          .difference(time)
          .abs()
          .compareTo(b.start.difference(time).abs()),
    );
    if (candidates.isEmpty) return null;
    final first = candidates.first;
    final nearest = first.start.difference(time).abs();
    for (final candidate in candidates.skip(1)) {
      if (first.location.distanceTo(candidate.location) > 5 &&
          (nearest > const Duration(minutes: 2) ||
              nearest == candidate.start.difference(time).abs())) {
        return null;
      }
    }
    return first.location;
  }

  /// Photos with an approximate date (e.g. WhatsApp) are only linked when
  /// the recorded locations across the entire day identify a single area.
  GeoPoint? locationOnDay(DateTime date) {
    final day = DateTime(date.year, date.month, date.day);
    final nextDay = DateTime(date.year, date.month, date.day + 1);
    final candidates = _visitsOverlapping(
      day,
      nextDay.subtract(const Duration(microseconds: 1)),
    );
    var index = _lowerBound(_points, day);
    while (index < _points.length && _points[index].start.isBefore(nextDay)) {
      candidates.add(_points[index++]);
    }
    return _consistentLocation(candidates, maxDistanceKm: 15);
  }

  List<TimelineRecord> _visitsOverlapping(DateTime from, DateTime to) {
    final matches = <TimelineRecord>[];
    var index =
        _lowerBound(_visits, to.add(const Duration(microseconds: 1))) - 1;
    while (index >= 0 && !_visitMaxEnds[index].isBefore(from)) {
      if (!_visits[index].end.isBefore(from)) matches.add(_visits[index]);
      index--;
    }
    return matches;
  }

  int _lowerBound(List<TimelineRecord> sorted, DateTime value) {
    var low = 0;
    var high = sorted.length;
    while (low < high) {
      final middle = (low + high) ~/ 2;
      if (sorted[middle].start.isBefore(value)) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low;
  }

  GeoPoint? _consistentLocation(
    List<TimelineRecord> candidates, {
    required double maxDistanceKm,
  }) {
    if (candidates.isEmpty) return null;
    final point = candidates.first.location;
    if (candidates.any(
      (record) => point.distanceTo(record.location) > maxDistanceKm,
    )) {
      return null;
    }
    return point;
  }

  String encode() => jsonEncode({
    'version': 1,
    'records': records.map((record) => record.toJson()).toList(),
  });

  factory TimelineHistory.decode(String value) {
    final json = jsonDecode(value) as Map<String, dynamic>;
    final records = (json['records'] as List).map((value) {
      final row = value as List;
      return TimelineRecord(
        start: DateTime.fromMillisecondsSinceEpoch(row[0] as int, isUtc: true),
        end: DateTime.fromMillisecondsSinceEpoch(row[1] as int, isUtc: true),
        location: GeoPoint(
          (row[2] as num).toDouble(),
          (row[3] as num).toDouble(),
        ),
      );
    });
    return TimelineHistory(records);
  }
}

/// Parses the Android and iOS on-device exports and older Google Takeout files.
TimelineHistory parseTimelineBytes(Uint8List bytes) =>
    parseTimeline(utf8.decode(bytes));

TimelineHistory parseTimeline(String text) =>
    _TimelineParser().parse(jsonDecode(text));

class _TimelineParser {
  final records = <TimelineRecord>[];

  TimelineHistory parse(dynamic json) {
    if (json is List) {
      for (final segment in json) {
        _semanticSegment(segment);
      }
    } else if (json is Map) {
      for (final segment in _list(json['semanticSegments'])) {
        _semanticSegment(segment);
      }
      for (final signal in _list(json['rawSignals'])) {
        final position = _map(_map(signal)['position']);
        _sample(position, _date(position['timestamp'] ?? position['time']));
      }
      for (final location in _list(json['locations'])) {
        final data = _map(location);
        _sample(data, _date(data['timestamp'] ?? data['timestampMs']));
      }
      for (final object in _list(json['timelineObjects'])) {
        _legacySegment(object);
      }
    } else {
      throw FormatException(
        tr('El archivo no tiene el formato de Cronología de Google Maps.'),
      );
    }
    if (records.isEmpty) {
      throw FormatException(
        tr('El archivo no contiene ubicaciones con fecha reconocibles.'),
      );
    }
    return TimelineHistory(records);
  }

  void _semanticSegment(dynamic value) {
    final segment = _map(value);
    final start = _date(segment['startTime']);
    final end = _date(segment['endTime']);
    final visit = _map(segment['visit']);
    final candidate = _map(visit['topCandidate']);
    _add(
      _point(candidate['placeLocation'] ?? visit['placeLocation']),
      start,
      end,
    );
    final activity = _map(segment['activity']);
    _add(_point(activity['start']), start);
    _add(_point(activity['end']), end);
    for (final item in _list(segment['timelinePath'])) {
      final path = _map(item);
      final minutes = _number(path['durationMinutesOffsetFromStartTime']);
      final time =
          _date(path['time'] ?? path['timestamp']) ??
          (start != null && minutes != null && minutes.isFinite
              ? start.add(Duration(milliseconds: (minutes * 60000).round()))
              : null);
      _sample(path, time);
    }
  }

  void _legacySegment(dynamic value) {
    final segment = _map(value);
    final visit = _map(segment['placeVisit']);
    final duration = _map(visit['duration']);
    _add(
      _point(visit['location']),
      _date(duration['startTimestamp'] ?? duration['startTimestampMs']),
      _date(duration['endTimestamp'] ?? duration['endTimestampMs']),
    );
    final activity = _map(segment['activitySegment']);
    final activityDuration = _map(activity['duration']);
    _add(
      _point(activity['startLocation']),
      _date(
        activityDuration['startTimestamp'] ??
            activityDuration['startTimestampMs'],
      ),
    );
    _add(
      _point(activity['endLocation']),
      _date(
        activityDuration['endTimestamp'] ?? activityDuration['endTimestampMs'],
      ),
    );
    for (final item in _list(_map(activity['simplifiedRawPath'])['points'])) {
      final point = _map(item);
      _sample(point, _date(point['timestamp'] ?? point['timestampMs']));
    }
  }

  void _sample(Map<dynamic, dynamic> data, DateTime? time) {
    final accuracy = _number(data['accuracyMeters'] ?? data['accuracy']);
    if (accuracy != null && accuracy > 1000) return;
    _add(_point(data), time);
  }

  void _add(GeoPoint? point, DateTime? start, [DateTime? end]) {
    if (point == null || start == null || !point.isValid) return;
    if (end != null && end.isBefore(start)) return;
    records.add(
      TimelineRecord(
        start: start.toUtc(),
        end: (end ?? start).toUtc(),
        location: point,
      ),
    );
  }

  GeoPoint? _point(dynamic value) {
    if (value is String) {
      final match = RegExp(
        r'^\s*(?:geo:)?\s*(-?\d+(?:\.\d+)?)\s*°?\s*,\s*(-?\d+(?:\.\d+)?)\s*°?\s*$',
      ).firstMatch(value);
      return match == null
          ? null
          : GeoPoint(double.parse(match[1]!), double.parse(match[2]!));
    }
    if (value is Map) {
      final nested =
          value['latLng'] ??
          value['LatLng'] ??
          value['point'] ??
          value['location'];
      if (nested != null) return _point(nested);
      final latitudeE7 = _number(value['latitudeE7'] ?? value['latE7']);
      final longitudeE7 = _number(value['longitudeE7'] ?? value['lngE7']);
      if (latitudeE7 != null && longitudeE7 != null) {
        return GeoPoint(latitudeE7 / 1e7, longitudeE7 / 1e7);
      }
      final latitude = _number(value['latitude'] ?? value['lat']);
      final longitude = _number(value['longitude'] ?? value['lng']);
      if (latitude != null && longitude != null) {
        return GeoPoint(latitude, longitude);
      }
    }
    return null;
  }

  DateTime? _date(dynamic value) {
    if (value is String) {
      final milliseconds = int.tryParse(value);
      if (milliseconds != null) return _epoch(milliseconds);
      return DateTime.tryParse(value);
    }
    if (value is int) return _epoch(value);
    return null;
  }

  DateTime? _epoch(int value) => value > 0 && value <= 8640000000000000
      ? DateTime.fromMillisecondsSinceEpoch(value, isUtc: true)
      : null;

  double? _number(dynamic value) => value is num
      ? value.toDouble()
      : value is String
      ? double.tryParse(value)
      : null;
  Map<dynamic, dynamic> _map(dynamic value) => value is Map ? value : const {};
  List<dynamic> _list(dynamic value) => value is List ? value : const [];
}
