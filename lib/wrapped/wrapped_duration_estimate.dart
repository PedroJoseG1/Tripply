import 'dart:math' as math;

import '../trips/trip.dart';

/// Cheap duration estimate for the pre-generation screen. Mirrors the scene
/// plan in JourneyTimeline without loading the map or touching any photo.
Duration estimateWrappedDuration(Iterable<Trip> trips) {
  final list = trips.toList(growable: false);
  if (list.isEmpty) return Duration.zero;
  final tripCount = list.length;
  final photoLimit = tripCount <= 2
      ? 4
      : tripCount <= 3
      ? 3
      : tripCount <= 6
      ? 2
      : 1;

  final drafts = <_EstimatedDraft>[
    _EstimatedDraft(baseMs: 2000, floorMs: 1200),
    _EstimatedDraft(baseMs: 2200, floorMs: 1000),
  ];
  for (final trip in list) {
    drafts.add(_EstimatedDraft(baseMs: 1500, floorMs: 900));
    final photos = math.min(trip.allPhotoIds.length, photoLimit);
    drafts.add(
      _EstimatedDraft(
        baseMs: photos == 0 ? 2600 : 2250 * photos,
        floorMs: 1200,
      ),
    );
  }
  drafts.add(_EstimatedDraft(baseMs: 5500, floorMs: 2200));

  const maxUs = 40 * 1000 * 1000;
  int totalUs() => drafts.fold(0, (sum, draft) => sum + draft.durationUs);
  var total = totalUs();
  var guard = 0;
  while (total > maxUs && guard++ < 10) {
    final reducible = drafts
        .where((draft) => draft.durationUs > draft.floorUs)
        .toList(growable: false);
    if (reducible.isEmpty) break;
    final excess = total - maxUs;
    final capacity = reducible.fold<int>(
      0,
      (sum, draft) => sum + (draft.durationUs - draft.floorUs),
    );
    if (capacity <= 0) break;
    final fraction = math.min(1.0, excess / capacity);
    for (final draft in reducible) {
      final current = draft.durationUs;
      final reduction = ((current - draft.floorUs) * fraction).round();
      draft.durationUs = math.max(draft.floorUs, current - reduction);
    }
    total = totalUs();
  }
  return Duration(microseconds: total);
}

/// Rounded summary used in the confirmation bar, e.g. "unos 35 segundos".
int estimatedWrappedSeconds(Iterable<Trip> trips) {
  final duration = estimateWrappedDuration(trips);
  if (duration <= Duration.zero) return 0;
  final rounded = ((duration.inMilliseconds / 1000) / 5).round() * 5;
  return math.max(5, rounded);
}

class _EstimatedDraft {
  _EstimatedDraft({required int baseMs, required int floorMs})
    : durationUs = baseMs * 1000,
      floorUs = floorMs * 1000;

  int durationUs;
  final int floorUs;
}
