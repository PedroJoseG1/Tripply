import 'package:flutter/material.dart';

import 'place_resolver.dart';
import 'trip.dart';
import 'trip_photos_screen.dart';
import 'trip_route_cleaner.dart';
import '../l10n/tripply_strings.dart';

class TripForm extends StatefulWidget {
  const TripForm({super.key, this.trip, this.wrappedYear});

  final Trip? trip;
  final int? wrappedYear;

  @override
  State<TripForm> createState() => _TripFormState();
}

class _TripFormState extends State<TripForm> {
  final _formKey = GlobalKey<FormState>();
  late final _destination = TextEditingController(
    text: widget.trip?.destination,
  );
  late final _origin = TextEditingController(text: widget.trip?.origin);
  late DateTime _start = DateUtils.dateOnly(
    widget.trip?.startDate ??
        (widget.wrappedYear != null && widget.wrappedYear != DateTime.now().year
            ? DateTime(widget.wrappedYear!)
            : DateTime.now()),
  );
  late DateTime _end = DateUtils.dateOnly(widget.trip?.endDate ?? _start);
  late List<String> _photoIds = List.of(widget.trip?.photoIds ?? const []);
  late Set<String> _excludedPhotoIds =
      widget.trip?.excludedPhotoIds.toSet() ?? <String>{};
  late String? _coverPhotoId = widget.trip?.coverPhotoId;
  late TripTransport? _transportOverride = widget.trip?.transportOverride;
  bool _saving = false;

  @override
  void dispose() {
    _destination.dispose();
    _origin.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool start}) async {
    final selected = await showDatePicker(
      context: context,
      initialDate: start ? _start : _end,
      firstDate: start ? DateTime(1900) : _start,
      lastDate: DateTime.now(),
    );
    if (selected == null || !mounted) return;
    setState(() {
      if (start) {
        _start = selected;
        if (_end.isBefore(_start)) _end = _start;
      } else {
        _end = selected;
      }
    });
  }

  Trip _currentTrip() {
    final previous = widget.trip;
    return Trip(
      id: previous?.id ?? 'manual-draft',
      destination: _destination.text.trim(),
      origin: _origin.text.trim(),
      startDate: _start,
      endDate: _end,
      source: previous?.source ?? TripSource.manual,
      originPoint: previous?.originPoint,
      stops: previous?.stops ?? const [],
      itinerary: previous?.itinerary ?? const [],
      photoIds: _photoIds,
      photoPositions: previous?.photoPositions ?? const [],
      confirmedPhotos: previous?.confirmedPhotos ?? const [],
      albumName: previous?.albumName,
      albumPhotoIds: previous?.albumPhotoIds ?? const [],
      excludedPhotoIds: _excludedPhotoIds.toList(growable: false),
      coverPhotoId: _coverPhotoId,
      transportOverride: _transportOverride,
    );
  }

  Future<void> _editPhotos() async {
    if (_saving) return;
    final updated = await TripPhotosScreen.push(context, _currentTrip());
    if (!mounted || updated == null) return;
    setState(() {
      _photoIds = List.of(updated.photoIds);
      _excludedPhotoIds = updated.excludedPhotoIds.toSet();
      _coverPhotoId = updated.coverPhotoId;
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() => _saving = true);

    final destination = _destination.text.trim();
    final origin = _origin.text.trim();
    final previous = widget.trip;
    var stops = previous?.stops ?? <GeoPoint>[];
    var originPoint = previous?.originPoint;
    final resolver = PlaceResolver();

    if ((previous?.source != TripSource.gallery ||
            (previous?.photoIds.isEmpty == true &&
                previous?.timelinePhotoCount == 0)) &&
        (stops.isEmpty || previous?.destination != destination)) {
      final point = await resolver.coordinatesFor(destination);
      stops = point == null ? [] : [point];
    }
    if (previous?.origin != origin ||
        (origin.isNotEmpty && originPoint == null)) {
      originPoint = await resolver.coordinatesFor(origin);
    }

    if (!mounted) return;
    Navigator.of(context).pop(
      Trip(
        id: previous?.id ?? 'manual-${DateTime.now().microsecondsSinceEpoch}',
        destination: destination,
        origin: origin,
        startDate: _start,
        endDate: _end,
        source: previous?.source ?? TripSource.manual,
        originPoint: originPoint,
        stops: stops,
        itinerary: identical(stops, previous?.stops)
            ? previous!.itinerary
            : const [],
        photoIds: _photoIds,
        photoPositions: previous?.photoPositions ?? const [],
        confirmedPhotos: previous?.confirmedPhotos ?? [],
        albumName: previous?.albumName,
        albumPhotoIds: previous?.albumPhotoIds ?? [],
        excludedPhotoIds: _excludedPhotoIds.toList(growable: false),
        coverPhotoId: _coverPhotoId,
        transportOverride: _transportOverride,
        isTimelineDerived: previous?.isTimelineDerived ?? false,
        isDayTrip: previous?.isDayTrip ?? false,
        confidence: previous?.confidence,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final localizations = MaterialLocalizations.of(context);
    final discardedStops = cleanTripStops(
      widget.trip?.stops ?? const [],
    ).discarded.length;
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.trip == null ? tr('Nuevo viaje') : tr('Editar viaje'),
          ),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                  children: [
                    TextFormField(
                      controller: _destination,
                      enabled: !_saving,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: tr('Destino'),
                        hintText: tr('Ej. Lisboa, Portugal'),
                        prefixIcon: Icon(Icons.location_on_outlined),
                      ),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? tr('Introduce el destino de tu viaje.')
                          : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _origin,
                      enabled: !_saving,
                      textCapitalization: TextCapitalization.words,
                      decoration: InputDecoration(
                        labelText: tr('Origen (opcional)'),
                        hintText: tr('Ej. Madrid, España'),
                        prefixIcon: Icon(Icons.my_location_outlined),
                      ),
                    ),
                    const SizedBox(height: 24),
                    _DateTile(
                      icon: Icons.calendar_today_rounded,
                      title: tr('Fecha de inicio'),
                      value: localizations.formatMediumDate(_start),
                      enabled: !_saving,
                      onTap: () => _pickDate(start: true),
                    ),
                    const SizedBox(height: 12),
                    _DateTile(
                      icon: Icons.event_rounded,
                      title: tr('Fecha de fin'),
                      value: localizations.formatMediumDate(_end),
                      enabled: !_saving,
                      onTap: () => _pickDate(start: false),
                    ),
                    const SizedBox(height: 12),
                    Builder(
                      builder: (context) {
                        final draft = _currentTrip();
                        final total = draft.sourcePhotoIds.length;
                        final included = draft.includedPhotoIds.length;
                        final summary = total == 0
                            ? tr('Añade fotos y elige la portada')
                            : tr('{0} de {1} {2}', [
                                included,
                                total,
                                total == 1
                                    ? tr('foto incluida')
                                    : tr('fotos incluidas'),
                              ]);
                        return _DateTile(
                          icon: Icons.photo_library_outlined,
                          title: tr('Fotos del viaje'),
                          value: summary,
                          enabled: !_saving,
                          onTap: _editPhotos,
                        );
                      },
                    ),
                    const SizedBox(height: 14),
                    Text(
                      tr('Transporte'),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        ChoiceChip(
                          key: const ValueKey('transport-auto'),
                          label: Text(tr('Automático')),
                          selected: _transportOverride == null,
                          onSelected: _saving
                              ? null
                              : (_) =>
                                    setState(() => _transportOverride = null),
                        ),
                        for (final option in TripTransport.values)
                          ChoiceChip(
                            key: ValueKey('transport-${option.name}'),
                            label: Text(option.label),
                            selected: _transportOverride == option,
                            onSelected: _saving
                                ? null
                                : (_) => setState(
                                    () => _transportOverride = option,
                                  ),
                          ),
                      ],
                    ),
                    if (discardedStops > 0) ...[
                      const SizedBox(height: 8),
                      Text(
                        discardedStops == 1
                            ? tr(
                                'Se ignorará 1 ubicación dudosa en la ruta y las estadísticas. Tus fotos no se borran.',
                              )
                            : tr(
                                'Se ignorarán {0} ubicaciones dudosas en la ruta y las estadísticas. Tus fotos no se borran.',
                                [discardedStops],
                              ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: _saving ? null : _save,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(54),
                      ),
                      icon: _saving
                          ? SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colors.primary,
                              ),
                            )
                          : const Icon(Icons.check_rounded),
                      label: Text(
                        _saving ? tr('Guardando…') : tr('Guardar viaje'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DateTile extends StatelessWidget {
  const _DateTile({
    required this.icon,
    required this.title,
    required this.value,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String value;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: colors.onPrimaryContainer, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: colors.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
