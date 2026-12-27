import 'package:flutter/material.dart';

import '../photo_thumbnail.dart';
import '../trip.dart';
import '../trip_photo_summary.dart';
import '../../l10n/tripply_strings.dart';

class HomeTripCard extends StatelessWidget {
  const HomeTripCard({required this.trip, required this.actions});

  final Trip trip;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final localizations = MaterialLocalizations.of(context);
    final date = localizations.formatCompactDate(trip.startDate);
    final end = localizations.formatCompactDate(trip.endDate);
    final dates = date == end ? date : '$date – $end';
    final source = [
      if (trip.source == TripSource.manual) tr('Viaje manual'),
      if (trip.isDayTrip) tr('Escapada de un día'),
      if (trip.isTimelineDerived) tr('Fechas y lugares de Cronología'),
      if (trip.source == TripSource.gallery || trip.allPhotoIds.isNotEmpty)
        tr('{0} fotos · {1} ubicaciones', [
          trip.allPhotoIds.length,
          trip.stops.length,
        ]),
      if (trip.albumName != null) tr('Álbum: {0}', [trip.albumName]),
      if (trip.whatsappPhotoCount > 0)
        tr('{0} de WhatsApp confirmadas', [trip.whatsappPhotoCount]),
      if (trip.timelinePhotoCount > 0)
        tr('{0} ubicaciones estimadas mediante Cronología', [
          trip.timelinePhotoCount,
        ]),
    ].join('\n');
    final isGallery = trip.source == TripSource.gallery;
    final coverId = trip.effectiveCoverPhotoId;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  child: SizedBox(
                    width: 46,
                    height: 46,
                    child: coverId == null
                        ? ColoredBox(
                            color: colors.primaryContainer,
                            child: Icon(
                              isGallery
                                  ? Icons.photo_camera_rounded
                                  : Icons.location_on_rounded,
                              color: colors.onPrimaryContainer,
                              size: 23,
                            ),
                          )
                        : PhotoThumbnail(id: coverId, size: 180),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        trip.destination,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: 17,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.calendar_today_rounded,
                            size: 13,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              dates,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${trip.origin.isEmpty ? '' : tr('Desde {0}\n', [trip.origin])}$source',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (trip.allPhotoIds.isNotEmpty) ...[
              const SizedBox(height: 14),
              TripPhotoSummary(photoIds: trip.allPhotoIds),
              const SizedBox(height: 10),
            ],
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 4,
                runSpacing: 4,
                children: actions,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
