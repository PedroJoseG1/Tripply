import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'photo_thumbnail.dart';

import 'trip.dart';
import 'trip_detector.dart';
import 'whatsapp_correlation.dart';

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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Revisar fotos de WhatsApp')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            widget.trip.destination,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const Text(
            'Estas fotos coinciden con las fechas del viaje. La fecha de WhatsApp puede ser la de envío. Confirma la ubicación si reconoces la foto.',
          ),
          for (final photo in widget.photos) _photoCard(photo),
        ],
      ),
    ),
    bottomNavigationBar: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: FilledButton(
          onPressed: _confirmed.isEmpty
              ? null
              : () => Navigator.pop(context, _confirmed),
          child: Text('Guardar confirmaciones (${_confirmed.length})'),
        ),
      ),
    ),
  );

  Widget _photoCard(WhatsAppPhoto photo) {
    final locations = suggestedLocations(widget.trip, photo, widget.records);
    final selected =
        _selection[photo.id] ??
        (locations.length == 1 ? locations.first : null);
    final confirmed = _confirmed.any((item) => item.id == photo.id);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _PhotoPreview(key: ValueKey(photo.id), id: photo.id),
            Text(photo.name, style: Theme.of(context).textTheme.titleSmall),
            Text(
              MaterialLocalizations.of(context).formatMediumDate(photo.date),
            ),
            const SizedBox(height: 8),
            Text(
              locations.length == 1
                  ? 'Ubicación propuesta'
                  : 'Selecciona la ubicación',
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final point in locations)
                  ChoiceChip(
                    label: Text(point.label),
                    selected:
                        identical(selected, point) ||
                        selected?.label == point.label,
                    onSelected: confirmed
                        ? null
                        : (_) => setState(() => _selection[photo.id] = point),
                  ),
              ],
            ),
            if (confirmed)
              TextButton(
                onPressed: () => setState(
                  () => _confirmed.removeWhere((item) => item.id == photo.id),
                ),
                child: const Text('Deshacer confirmación'),
              )
            else
              FilledButton.tonal(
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
                child: const Text('Confirmar ubicación'),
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
      if (bytes != null) {
        return SizedBox(
          height: 180,
          width: double.infinity,
          child: Image.memory(bytes, fit: BoxFit.contain),
        );
      }
      return const SizedBox(
        height: 80,
        child: Center(child: Icon(Icons.image_not_supported_outlined)),
      );
    },
  );
}
