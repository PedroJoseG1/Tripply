import 'package:flutter/material.dart';

import '../theme/tripply_empty_state.dart';
import 'gallery_photo_picker.dart';
import 'photo_thumbnail.dart';
import 'trip.dart';
import '../l10n/tripply_strings.dart';

typedef TripPhotoPicker = Future<List<String>?> Function();

/// Lets the user choose which trip photos are included, add extra gallery
/// photos and pick the trip cover.
class TripPhotosScreen extends StatefulWidget {
  const TripPhotosScreen({
    super.key,
    required this.trip,
    this.pickAdditionalPhotos,
  });

  final Trip trip;
  final TripPhotoPicker? pickAdditionalPhotos;

  static Future<Trip?> push(
    BuildContext context,
    Trip trip, {
    TripPhotoPicker? pickAdditionalPhotos,
  }) => Navigator.of(context).push<Trip>(
    MaterialPageRoute(
      builder: (_) => TripPhotosScreen(
        trip: trip,
        pickAdditionalPhotos: pickAdditionalPhotos,
      ),
    ),
  );

  @override
  State<TripPhotosScreen> createState() => _TripPhotosScreenState();
}

class _TripPhotosScreenState extends State<TripPhotosScreen> {
  late final List<String> _photoIds = List.of(widget.trip.photoIds);
  late final Set<String> _excluded = widget.trip.excludedPhotoIds.toSet();
  late String? _coverPhotoId = widget.trip.coverPhotoId;
  bool _adding = false;

  List<String> get _sourceIds {
    final seen = <String>{};
    final ids = <String>[];
    void add(String id) {
      if (seen.add(id)) ids.add(id);
    }

    for (final id in _photoIds) {
      add(id);
    }
    for (final photo in widget.trip.confirmedPhotos) {
      add(photo.id);
    }
    for (final id in widget.trip.albumPhotoIds) {
      add(id);
    }
    return ids;
  }

  List<String> get _includedIds => [
    for (final id in _sourceIds)
      if (!_excluded.contains(id)) id,
  ];

  String? get _effectiveCoverId {
    final included = _includedIds;
    if (included.isEmpty) return null;
    final cover = _coverPhotoId;
    if (cover != null && included.contains(cover)) return cover;
    return included.first;
  }

  void _toggle(String id) {
    setState(() {
      if (!_excluded.remove(id)) {
        _excluded.add(id);
        if (_coverPhotoId == id) _coverPhotoId = null;
      }
    });
  }

  void _setCover(String id) {
    if (_excluded.contains(id)) return;
    setState(() => _coverPhotoId = id);
  }

  Future<void> _addPhotos() async {
    if (_adding) return;
    setState(() => _adding = true);
    try {
      final picker =
          widget.pickAdditionalPhotos ??
          () => pickGalleryPhotos(context, alreadyInTrip: _sourceIds.toSet());
      final picked = await picker();
      if (!mounted || picked == null || picked.isEmpty) return;
      setState(() {
        for (final id in picked) {
          if (id.isEmpty) continue;
          if (!_photoIds.contains(id)) _photoIds.add(id);
          _excluded.remove(id);
        }
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr('No se pudieron añadir las fotos. Inténtalo de nuevo.'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  void _save() {
    Navigator.of(context).pop(
      widget.trip.withPhotoSelection(
        photoIds: _photoIds,
        excludedPhotoIds: _excluded.toList(growable: false),
        coverPhotoId: _coverPhotoId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final sourceIds = _sourceIds;
    final included = _includedIds;
    final coverId = _effectiveCoverId;
    final countLabel = sourceIds.length == 1 ? tr('foto') : tr('fotos');
    final includedLabel = sourceIds.length == 1
        ? tr('incluida')
        : tr('incluidas');
    return Scaffold(
      appBar: AppBar(title: Text(tr('Fotos del viaje'))),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: colors.primaryContainer,
                            borderRadius: BorderRadius.circular(15),
                          ),
                          child: Icon(
                            Icons.photo_library_rounded,
                            color: colors.onPrimaryContainer,
                            size: 23,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tr('{0} de {1} {2} {3}', [
                                  included.length,
                                  sourceIds.length,
                                  countLabel,
                                  includedLabel,
                                ]),
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                tr(
                                  'Toca una foto para incluirla o quitarla. Pulsa la estrella para elegir la portada del viaje.',
                                ),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (sourceIds.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: FilledButton.tonalIcon(
                      key: const ValueKey('add-trip-photos'),
                      onPressed: _adding ? null : _addPhotos,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                      ),
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      label: Text(
                        _adding ? tr('Abriendo galería…') : tr('Añadir fotos'),
                      ),
                    ),
                  ),
                Expanded(
                  child: sourceIds.isEmpty
                      ? SingleChildScrollView(
                          padding: const EdgeInsets.all(20),
                          child: TripplyEmptyState(
                            icon: Icons.photo_library_outlined,
                            title: tr('Aún no hay fotos en este viaje'),
                            message: tr(
                              'Añade fotos de tu galería para elegirlas como recuerdo y portada del viaje.',
                            ),
                            actionLabel: _adding
                                ? tr('Abriendo galería…')
                                : tr('Añadir fotos de la galería'),
                            onAction: _adding ? null : _addPhotos,
                          ),
                        )
                      : GridView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 3,
                                mainAxisSpacing: 10,
                                crossAxisSpacing: 10,
                              ),
                          itemCount: sourceIds.length,
                          itemBuilder: (context, index) {
                            final id = sourceIds[index];
                            final isIncluded = !_excluded.contains(id);
                            return _TripPhotoTile(
                              key: ValueKey('trip-photo-$id'),
                              id: id,
                              included: isIncluded,
                              isCover: id == coverId,
                              onToggle: () => _toggle(id),
                              onSetCover: () => _setCover(id),
                            );
                          },
                        ),
                ),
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
                onPressed: _save,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                ),
                icon: const Icon(Icons.check_rounded),
                label: Text(tr('Guardar fotos')),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TripPhotoTile extends StatelessWidget {
  const _TripPhotoTile({
    super.key,
    required this.id,
    required this.included,
    required this.isCover,
    required this.onToggle,
    required this.onSetCover,
  });

  final String id;
  final bool included;
  final bool isCover;
  final VoidCallback onToggle;
  final VoidCallback onSetCover;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onToggle,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          color: colors.surfaceContainerHigh,
          border: Border.all(
            color: isCover ? colors.primary : colors.outlineVariant,
            width: isCover ? 3 : 1.4,
          ),
        ),
        padding: const EdgeInsets.all(2),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Stack(
            fit: StackFit.expand,
            children: [
              AnimatedOpacity(
                duration: const Duration(milliseconds: 160),
                opacity: included ? 1 : .35,
                child: PhotoThumbnail(id: id, size: 320),
              ),
              Positioned(
                top: 6,
                left: 6,
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: included
                        ? colors.primary
                        : colors.surfaceContainerHighest.withValues(alpha: .9),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1.6),
                  ),
                  child: Icon(
                    included ? Icons.check_rounded : Icons.remove_rounded,
                    color: included
                        ? colors.onPrimary
                        : colors.onSurfaceVariant,
                    size: 16,
                  ),
                ),
              ),
              if (included)
                Positioned(
                  top: 4,
                  right: 4,
                  child: Material(
                    color: Colors.black.withValues(alpha: .42),
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: IconButton(
                      key: ValueKey('trip-photo-cover-$id'),
                      onPressed: onSetCover,
                      tooltip: isCover
                          ? tr('Portada del viaje')
                          : tr('Usar como portada'),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: 34,
                        height: 34,
                      ),
                      icon: Icon(
                        isCover
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        color: isCover ? Colors.amber : Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                ),
              if (isCover)
                Positioned(
                  left: 6,
                  bottom: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: colors.primary,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      tr('Portada'),
                      style: TextStyle(
                        color: colors.onPrimary,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
