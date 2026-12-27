import 'package:flutter/material.dart';

import '../theme/tripply_motion.dart';
import '../theme/tripply_theme.dart';
import '../trips/photo_thumbnail.dart';
import '../trips/trip.dart';
import 'local_place_resolver.dart';
import '../l10n/tripply_strings.dart';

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

  void _toggle(String id, bool selected) {
    setState(() {
      if (selected) {
        _selected.add(id);
      } else {
        _selected.remove(id);
      }
    });
  }

  void _selectAll() => setState(() {
    _selected
      ..clear()
      ..addAll(widget.photos.map((photo) => photo.id));
  });

  void _clearAll() => setState(_selected.clear);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Revisar Cronología'))),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              itemCount: widget.photos.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return TripplyReveal(
                    key: const ValueKey('timeline-header'),
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Container(
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          gradient: isDark
                              ? TripplyPalette.warmGradientDark
                              : TripplyPalette.warmGradient,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: TripplyPalette.orange.withValues(alpha: .28),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      gradient: TripplyPalette.heroGradient,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: const Icon(
                                      Icons.history_rounded,
                                      color: Colors.white,
                                      size: 22,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      widget.destination,
                                      style: theme.textTheme.titleLarge
                                          ?.copyWith(
                                            color: isDark
                                                ? colors.onSurface
                                                : TripplyPalette.ink,
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Text(
                                tr(
                                  'Las ubicaciones se han estimado a partir de las fechas de la Cronología. Desmarca cualquier fotografía que no corresponda al lugar propuesto.',
                                ),
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: isDark
                                      ? colors.onSurfaceVariant
                                      : TripplyPalette.cocoa,
                                  height: 1.45,
                                ),
                              ),
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 11,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? Colors.white.withValues(alpha: .12)
                                          : Colors.white.withValues(alpha: .72),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      tr('{0} de {1} {2}', [
                                        _selected.length,
                                        widget.photos.length,
                                        widget.photos.length == 1
                                            ? tr('foto seleccionada')
                                            : tr('fotos seleccionadas'),
                                      ]),
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                            color: isDark
                                                ? colors.primary
                                                : TripplyPalette.deepEmber,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                  const Spacer(),
                                  TextButton(
                                    onPressed:
                                        _selected.length == widget.photos.length
                                        ? null
                                        : _selectAll,
                                    style: TextButton.styleFrom(
                                      foregroundColor: isDark
                                          ? colors.primary
                                          : TripplyPalette.ember,
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    child: Text(tr('Todas')),
                                  ),
                                  TextButton(
                                    onPressed: _selected.isEmpty
                                        ? null
                                        : _clearAll,
                                    style: TextButton.styleFrom(
                                      foregroundColor: isDark
                                          ? colors.primary
                                          : TripplyPalette.ember,
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    child: Text(tr('Ninguna')),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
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
                final selected = _selected.contains(photo.id);
                return TripplyReveal(
                  key: ValueKey('timeline-photo-${photo.id}'),
                  delay: Duration(milliseconds: 40 * (index - 1).clamp(0, 5)),
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Material(
                      color: selected
                          ? colors.surfaceContainerLowest
                          : colors.surfaceContainerLow,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(22),
                        side: BorderSide(
                          color: selected
                              ? colors.primary.withValues(alpha: .55)
                              : colors.outlineVariant,
                          width: selected ? 1.6 : 1,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => _toggle(photo.id, !selected),
                        child: AnimatedPadding(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(16),
                                    child: SizedBox.square(
                                      dimension: 72,
                                      child: PhotoThumbnail(
                                        key: ValueKey(photo.id),
                                        id: photo.id,
                                      ),
                                    ),
                                  ),
                                  if (selected)
                                    Positioned(
                                      top: -5,
                                      left: -5,
                                      child: Container(
                                        width: 24,
                                        height: 24,
                                        decoration: BoxDecoration(
                                          gradient: TripplyPalette.heroGradient,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color:
                                                colors.surfaceContainerLowest,
                                            width: 2,
                                          ),
                                        ),
                                        child: const Icon(
                                          Icons.check_rounded,
                                          color: Colors.white,
                                          size: 14,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      location,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 16,
                                          ),
                                    ),
                                    const SizedBox(height: 5),
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.calendar_today_rounded,
                                          size: 12,
                                          color: colors.onSurfaceVariant,
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          date,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: colors.onSurfaceVariant,
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.my_location_rounded,
                                          size: 12,
                                          color: colors.onSurfaceVariant,
                                        ),
                                        const SizedBox(width: 5),
                                        Expanded(
                                          child: Text(
                                            photo.location.label,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color:
                                                      colors.onSurfaceVariant,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              Checkbox(
                                value: selected,
                                onChanged: (value) =>
                                    _toggle(photo.id, value ?? false),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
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
                onPressed: _selected.isEmpty && !widget.allowEmpty
                    ? null
                    : () => Navigator.pop(
                        context,
                        widget.photos
                            .where((photo) => _selected.contains(photo.id))
                            .toList(),
                      ),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                icon: const Icon(Icons.check_circle_outline_rounded, size: 20),
                label: Text(
                  tr('Confirmar {0} {1}', [
                    _selected.length,
                    _selected.length == 1 ? tr('foto') : tr('fotos'),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
