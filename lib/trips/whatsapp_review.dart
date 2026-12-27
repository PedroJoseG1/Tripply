import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'photo_thumbnail.dart';

import 'trip.dart';
import 'trip_detector.dart';
import 'whatsapp_correlation.dart';
import '../l10n/tripply_strings.dart';

class WhatsAppReview extends StatefulWidget {
  const WhatsAppReview({
    super.key,
    required this.trip,
    required this.photos,
    required this.records,
  });

  final Trip trip;
  final List<WhatsAppPhoto> photos;
  final List<PhotoMetadata> records;

  @override
  State<WhatsAppReview> createState() => _WhatsAppReviewState();
}

class _WhatsAppReviewState extends State<WhatsAppReview> {
  final _confirmed = <ConfirmedPhoto>[];
  final _selection = <String, GeoPoint>{};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Revisar fotos de WhatsApp'))),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              children: [
                Text(
                  widget.trip.destination,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  tr(
                    'Estas fotos coinciden con las fechas del viaje. La fecha de WhatsApp puede ser la de envío. Confirma la ubicación si reconoces la foto.',
                  ),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 16),
                for (final photo in widget.photos) ...[
                  _photoCard(photo),
                  const SizedBox(height: 12),
                ],
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: FilledButton.icon(
                onPressed: _confirmed.isEmpty
                    ? null
                    : () => Navigator.pop(context, _confirmed),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                ),
                icon: const Icon(Icons.check_circle_outline_rounded, size: 20),
                label: Text(
                  tr('Guardar confirmaciones ({0})', [_confirmed.length]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _photoCard(WhatsAppPhoto photo) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final locations = suggestedLocations(widget.trip, photo, widget.records);
    final selected =
        _selection[photo.id] ??
        (locations.length == 1 ? locations.first : null);
    final confirmed = _confirmed.any((item) => item.id == photo.id);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: _PhotoPreview(key: ValueKey(photo.id), id: photo.id),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    photo.name,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    MaterialLocalizations.of(
                      context,
                    ).formatMediumDate(photo.date),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              locations.length == 1
                  ? tr('Ubicación propuesta')
                  : tr('Selecciona la ubicación'),
              style: theme.textTheme.labelLarge?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: locations.map((point) {
                final chipSelected =
                    identical(selected, point) ||
                    selected?.label == point.label;
                return ChoiceChip(
                  label: Text(point.label),
                  selected: chipSelected,
                  showCheckmark: false,
                  selectedColor: colors.primary,
                  backgroundColor: colors.surfaceContainerLow,
                  side: BorderSide(
                    color: chipSelected
                        ? colors.primary
                        : colors.outlineVariant,
                  ),
                  labelStyle: TextStyle(
                    color: chipSelected
                        ? colors.onPrimary
                        : colors.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                  onSelected: confirmed
                      ? null
                      : (_) => setState(() => _selection[photo.id] = point),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            if (confirmed)
              TextButton.icon(
                onPressed: () => setState(
                  () => _confirmed.removeWhere((item) => item.id == photo.id),
                ),
                icon: const Icon(Icons.undo_rounded, size: 18),
                label: Text(tr('Deshacer confirmación')),
              )
            else
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonalIcon(
                  onPressed: selected == null
                      ? null
                      : () => setState(
                          () => _confirmed.add(
                            ConfirmedPhoto(
                              id: photo.id,
                              date: photo.date,
                              location: selected,
                            ),
                          ),
                        ),
                  icon: const Icon(Icons.check_rounded, size: 19),
                  label: Text(tr('Confirmar ubicación')),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PhotoPreview extends StatefulWidget {
  const _PhotoPreview({super.key, required this.id});
  final String id;

  @override
  State<_PhotoPreview> createState() => _PhotoPreviewState();
}

class _PhotoPreviewState extends State<_PhotoPreview> {
  late final _image = _load();

  Future<Uint8List?> _load() => loadPhotoThumbnail(widget.id, 480);

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
    future: _image,
    builder: (context, snapshot) {
      final bytes = snapshot.data;
      final colors = Theme.of(context).colorScheme;
      if (bytes != null) {
        return SizedBox(
          height: 190,
          width: double.infinity,
          child: Image.memory(bytes, fit: BoxFit.cover),
        );
      }
      return Container(
        height: 120,
        width: double.infinity,
        color: colors.surfaceContainerHigh,
        child: Icon(
          Icons.image_not_supported_outlined,
          color: colors.onSurfaceVariant,
          size: 32,
        ),
      );
    },
  );
}
