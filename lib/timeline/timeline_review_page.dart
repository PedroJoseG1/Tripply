import 'package:flutter/material.dart';

import '../trips/photo_thumbnail.dart';
import '../trips/trip.dart';
import 'local_place_resolver.dart';

class TimelineReviewPage extends StatefulWidget {
  const TimelineReviewPage({
    super.key,
    required this.destination,
    required this.photos,
    this.allowEmpty = false,
  });

  final String destination;
  final List<ConfirmedPhoto> photos;
  final bool allowEmpty;

  @override
  State<TimelineReviewPage> createState() => _TimelineReviewPageState();
}

class _TimelineReviewPageState extends State<TimelineReviewPage> {
  late final _selected = widget.photos.map((photo) => photo.id).toSet();
  final _names = <String, String>{};
  LocalPlaceResolver? _places;

  @override
  void initState() {
    super.initState();
    _loadPlaces();
  }

  Future<void> _loadPlaces() async {
    try {
      final places = await LocalPlaceResolver.load();
      if (mounted) setState(() => _places = places);
    } catch (_) {
      // Coordinates are sufficient to review a match if the catalog is unavailable.
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Revisar Cronología')),
    body: SafeArea(
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: widget.photos.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.destination,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Las ubicaciones se han estimado a partir de las fechas de la Cronología. Desmarca cualquier fotografía que no corresponda al lugar propuesto.',
                  ),
                ],
              ),
            );
          }
          final photo = widget.photos[index - 1];
          final location = _places == null
              ? photo.location.label
              : _names.putIfAbsent(
                  photo.location.label,
                  () => _places!.nameFor(photo.location),
                );
          final date = MaterialLocalizations.of(
            context,
          ).formatCompactDate(photo.date);
          return Card(
            child: CheckboxListTile(
              value: _selected.contains(photo.id),
              onChanged: (value) => setState(() {
                if (value == true) {
                  _selected.add(photo.id);
                } else {
                  _selected.remove(photo.id);
                }
              }),
              title: Text(location),
              subtitle: Text('$date\n${photo.location.label}'),
              secondary: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox.square(
                  dimension: 64,
                  child: PhotoThumbnail(key: ValueKey(photo.id), id: photo.id),
                ),
              ),
            ),
          );
        },
      ),
    ),
    bottomNavigationBar: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: FilledButton(
          onPressed: _selected.isEmpty && !widget.allowEmpty
              ? null
              : () => Navigator.pop(
                  context,
                  widget.photos
                      .where((photo) => _selected.contains(photo.id))
                      .toList(),
                ),
          child: Text(
            'Confirmar ${_selected.length} ${_selected.length == 1 ? 'foto' : 'fotos'}',
          ),
        ),
      ),
    ),
  );
}
