import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../trips/photo_thumbnail.dart';
import '../trips/trip.dart';
import '../trips/trip_transport_icon.dart';
import 'generic_style_preview.dart';
import 'video/wrapped_video_style.dart';
import 'wrapped_duration_estimate.dart';

class WrappedSetupSelection {
  const WrappedSetupSelection({
    required this.trips,
    required this.styleId,
    required this.remember,
  });

  final List<Trip> trips;
  final String styleId;
  final bool remember;
}

/// Review the trips, their transport and the video style before generation.
/// It is completely local and synchronous: no gallery photos
/// (beyond small cached list thumbnails), no map and no video renderer are
/// loaded here. Nothing is persisted until the user confirms.
class WrappedSetupPage extends StatefulWidget {
  const WrappedSetupPage({
    super.key,
    required this.year,
    required this.trips,
    required this.defaultStyleId,
    this.showStyle = true,
    this.initialRemember = false,
  });

  final int year;
  final List<Trip> trips;
  final String defaultStyleId;
  final bool showStyle;
  final bool initialRemember;

  @override
  State<WrappedSetupPage> createState() => _WrappedSetupPageState();
}

class _WrappedSetupPageState extends State<WrappedSetupPage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _previewController = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 5),
  );
  late Set<String> _selectedTripIds;
  late final _transports = <String, TripTransport>{
    for (final trip in widget.trips)
      if (trip.transportOverride != null) trip.id: trip.transportOverride!,
  };
  late String _selectedStyleId;
  late bool _remember;
  bool _reduceMotion = false;
  bool _accessibilitySynced = false;
  bool _appActive = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _selectedTripIds = {for (final trip in widget.trips) trip.id};
    _selectedStyleId = wrappedVideoStyleById(widget.defaultStyleId).id;
    _remember = widget.initialRemember;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.of(context).disableAnimations;
    if (!_accessibilitySynced || reduce != _reduceMotion) {
      _accessibilitySynced = true;
      _reduceMotion = reduce;
      _syncPreviewAnimation();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active = state == AppLifecycleState.resumed;
    if (active == _appActive) return;
    _appActive = active;
    _syncPreviewAnimation();
  }

  void _syncPreviewAnimation() {
    if (!widget.showStyle || _reduceMotion || !_appActive) {
      if (_previewController.isAnimating) _previewController.stop();
      _previewController.value = .35;
      return;
    }
    if (!_previewController.isAnimating) {
      _previewController.repeat();
    }
  }

  List<Trip> get _selectedTrips => [
    for (final trip in widget.trips)
      if (_selectedTripIds.contains(trip.id)) trip,
  ];

  bool get _hasMissingTransport =>
      _selectedTripIds.any((id) => !_transports.containsKey(id));

  String get _summaryText {
    final count = _selectedTripIds.length;
    final style = wrappedVideoStyleById(_selectedStyleId);
    if (count == 0) return '0 destinos · Estilo ${style.name}';
    final seconds = estimatedWrappedSeconds(_selectedTrips);
    return '$count ${count == 1 ? 'destino' : 'destinos'} · Estilo ${style.name} · unos $seconds segundos';
  }

  void _toggleTrip(String id, bool selected) {
    setState(() {
      if (selected) {
        _selectedTripIds.add(id);
      } else {
        _selectedTripIds.remove(id);
      }
    });
  }

  void _selectAllTrips() {
    setState(() {
      _selectedTripIds = {for (final trip in widget.trips) trip.id};
    });
  }

  void _selectNoTrips() {
    setState(() => _selectedTripIds = {});
  }

  void _selectStyle(String styleId) {
    final normalized = wrappedVideoStyleById(styleId).id;
    if (normalized == _selectedStyleId) return;
    setState(() => _selectedStyleId = normalized);
  }

  void _confirm() {
    if (_selectedTripIds.isEmpty || _hasMissingTransport) return;
    Navigator.of(context).pop(
      WrappedSetupSelection(
        trips: [
          for (final trip in _selectedTrips)
            trip.withDetails(transportOverride: _transports[trip.id]!),
        ],
        styleId: _selectedStyleId,
        remember: widget.showStyle && _remember,
      ),
    );
  }

  void _cancel() {
    Navigator.of(context).pop();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _previewController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasDestinations = _selectedTripIds.isNotEmpty;
    return Scaffold(
      key: const ValueKey('wrapped-setup-page'),
      appBar: AppBar(
        title: const Text('Prepara tu Wrapped'),
        leading: IconButton(
          key: const ValueKey('setup-back'),
          onPressed: _cancel,
          tooltip: 'Volver sin generar',
          icon: const Icon(Icons.arrow_back_rounded),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              key: const ValueKey('setup-scroll'),
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: [
                Text(
                  'Revisa tus viajes y elige cómo viajaste a cada destino.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          'Destinos',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    TextButton(
                      key: const ValueKey('destinations-all'),
                      onPressed: widget.trips.isEmpty ? null : _selectAllTrips,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(56, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      child: const Text('Todos'),
                    ),
                    TextButton(
                      key: const ValueKey('destinations-none'),
                      onPressed: widget.trips.isEmpty ? null : _selectNoTrips,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(64, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      child: const Text('Ninguno'),
                    ),
                  ],
                ),
                if (widget.trips.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'No hay viajes confirmados en ${widget.year}.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  for (final trip in widget.trips)
                    _DestinationTile(
                      trip: trip,
                      selected: _selectedTripIds.contains(trip.id),
                      onChanged: (value) => _toggleTrip(trip.id, value),
                      transport: _transports[trip.id],
                      onTransportChanged: (value) =>
                          setState(() => _transports[trip.id] = value),
                    ),
                if (widget.showStyle) ...[
                  const SizedBox(height: 14),
                  Semantics(
                    header: true,
                    child: Text(
                      'Estilo',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Toca una plantilla para elegirla. Solo la seleccionada se mueve.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 10),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final gap = 8 * (wrappedVideoStyles.length - 1);
                      final cardWidth =
                          (constraints.maxWidth - gap) /
                          wrappedVideoStyles.length;
                      final innerWidth = math.max(40.0, cardWidth - 18);
                      final previewHeight = math.min(
                        150.0,
                        math.max(90.0, innerWidth * 16 / 9),
                      );
                      return IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (
                              var i = 0;
                              i < wrappedVideoStyles.length;
                              i++
                            ) ...[
                              if (i > 0) const SizedBox(width: 8),
                              Expanded(
                                child: _StyleCard(
                                  key: ValueKey(
                                    'style-card-${wrappedVideoStyles[i].id}',
                                  ),
                                  style: wrappedVideoStyles[i],
                                  selected:
                                      _selectedStyleId ==
                                      wrappedVideoStyles[i].id,
                                  isDefault:
                                      wrappedVideoStyles[i].id ==
                                      wrappedVideoStyleById(
                                        widget.defaultStyleId,
                                      ).id,
                                  reduceMotion: _reduceMotion,
                                  previewHeight: previewHeight,
                                  controller: _previewController,
                                  onTap: () =>
                                      _selectStyle(wrappedVideoStyles[i].id),
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.showStyle)
                CheckboxListTile(
                  key: const ValueKey('remember-style-choice'),
                  contentPadding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _remember,
                  onChanged: (value) =>
                      setState(() => _remember = value ?? false),
                  title: const Text(
                    'Recordar este estilo',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text('Podrás cambiarlo en ajustes.'),
                ),
              if (!hasDestinations || _hasMissingTransport)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    hasDestinations
                        ? 'Elige el transporte de cada viaje seleccionado.'
                        : 'Elige al menos un destino para generar tu vídeo.',
                    key: const ValueKey('setup-destinations-empty'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.error,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              Semantics(
                liveRegion: true,
                child: Text(
                  _summaryText,
                  key: const ValueKey('setup-summary'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    height: 1.25,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                key: const ValueKey('style-generate-confirm'),
                onPressed: hasDestinations && !_hasMissingTransport
                    ? _confirm
                    : null,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                ),
                icon: const Icon(Icons.movie_creation_outlined),
                label: const Text('Generar mi vídeo'),
              ),
              const SizedBox(height: 6),
              OutlinedButton.icon(
                key: const ValueKey('style-generate-cancel'),
                onPressed: _cancel,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                icon: const Icon(Icons.close_rounded),
                label: const Text('Volver sin generar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DestinationTile extends StatelessWidget {
  const _DestinationTile({
    required this.trip,
    required this.selected,
    required this.onChanged,
    required this.transport,
    required this.onTransportChanged,
  });

  final Trip trip;
  final bool selected;
  final ValueChanged<bool> onChanged;
  final TripTransport? transport;
  final ValueChanged<TripTransport> onTransportChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final localizations = MaterialLocalizations.of(context);
    final start = localizations.formatCompactDate(trip.startDate);
    final end = localizations.formatCompactDate(trip.endDate);
    final sameDay =
        trip.startDate.year == trip.endDate.year &&
        trip.startDate.month == trip.endDate.month &&
        trip.startDate.day == trip.endDate.day;
    final dates = sameDay ? start : '$start – $end';
    final coverId = trip.effectiveCoverPhotoId;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: colors.surfaceContainerLow,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: selected ? colors.primary : colors.outlineVariant,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              key: ValueKey('destination-toggle-${trip.id}'),
              value: selected,
              onChanged: onChanged,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 2,
              ),
              secondary: ExcludeSemantics(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox.square(
                    dimension: 52,
                    child: coverId == null
                        ? ColoredBox(
                            color: colors.surfaceContainerHighest,
                            child: Icon(
                              Icons.landscape_rounded,
                              color: colors.onSurfaceVariant,
                              size: 24,
                            ),
                          )
                        : PhotoThumbnail(
                            id: coverId,
                            size: 96,
                            placeholderIcon: Icons.landscape_rounded,
                          ),
                  ),
                ),
              ),
              title: Text(
                trip.origin.trim().isEmpty
                    ? trip.destination
                    : '${trip.origin} → ${trip.destination}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              subtitle: Text(
                dates,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
            if (selected)
              PopupMenuButton<TripTransport>(
                key: ValueKey('destination-transport-${trip.id}'),
                tooltip: 'Transporte a ${trip.destination}',
                initialValue: transport,
                onSelected: onTransportChanged,
                itemBuilder: (context) => [
                  for (final option in TripTransport.values)
                    PopupMenuItem(
                      value: option,
                      child: Row(
                        children: [
                          Icon(option.icon),
                          const SizedBox(width: 12),
                          Text(option.label),
                        ],
                      ),
                    ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        transport?.icon ?? Icons.route_outlined,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          transport?.label ?? 'Elegir transporte',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: colors.primary,
                          ),
                        ),
                      ),
                      Icon(Icons.expand_more_rounded, color: colors.primary),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StyleCard extends StatelessWidget {
  const _StyleCard({
    super.key,
    required this.style,
    required this.selected,
    required this.isDefault,
    required this.reduceMotion,
    required this.previewHeight,
    required this.controller,
    required this.onTap,
  });

  final WrappedVideoStyle style;
  final bool selected;
  final bool isDefault;
  final bool reduceMotion;
  final double previewHeight;
  final AnimationController controller;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final Widget preview;
    if (selected && !reduceMotion) {
      preview = AnimatedBuilder(
        animation: controller,
        builder: (context, _) =>
            GenericStylePreview(styleId: style.id, progress: controller.value),
      );
    } else {
      preview = GenericStylePreview(styleId: style.id, progress: .35);
    }
    final previewLabel = selected
        ? (reduceMotion ? ' Vista previa pausada.' : ' Vista previa animada.')
        : '';
    return Semantics(
      button: true,
      inMutuallyExclusiveGroup: true,
      selected: selected,
      onTap: onTap,
      label:
          'Estilo ${style.name}. ${style.description}${isDefault ? ' Tu estilo habitual.' : ''}$previewLabel',
      child: ExcludeSemantics(
        child: Material(
          color: selected
              ? colors.primaryContainer.withValues(alpha: .45)
              : colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: AnimatedContainer(
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: selected ? colors.primary : colors.outlineVariant,
                  width: selected ? 2.4 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: SizedBox(
                      height: previewHeight,
                      child: AspectRatio(
                        aspectRatio: 9 / 16,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            preview,
                            if (selected)
                              Positioned(
                                top: 4,
                                right: 4,
                                child: Container(
                                  width: 22,
                                  height: 22,
                                  decoration: BoxDecoration(
                                    color: colors.primary,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: colors.onPrimary,
                                      width: 1.4,
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.check_rounded,
                                    color: colors.onPrimary,
                                    size: 14,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        style.name,
                        maxLines: 1,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    style.description,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12,
                      height: 1.3,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  if (isDefault) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'Tu estilo habitual',
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onPrimaryContainer,
                          fontWeight: FontWeight.w800,
                          fontSize: 10.5,
                          height: 1.1,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
