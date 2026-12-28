import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../timeline/local_place_resolver.dart';
import '../timeline/timeline_history.dart';
import '../timeline/timeline_route.dart';
import '../trips/photo_thumbnail.dart';
import '../trips/trip.dart';
import '../trips/trip_path.dart';
import '../trips/trip_route_cleaner.dart';
import '../trips/trip_transport_icon.dart';
import 'animation/local_transport_planner.dart';
import 'animation/wrapped_profile_dialog.dart';
import 'generic_style_preview.dart';
import 'travel_wrapped.dart';
import 'video/wrapped_profile.dart';
import 'video/wrapped_video_options.dart';
import 'video/wrapped_video_style.dart';
import 'wrapped_duration_estimate.dart';
import '../l10n/tripply_strings.dart';

class WrappedSetupSelection {
  const WrappedSetupSelection({
    required this.wrapped,
    required this.styleId,
    required this.remember,
    this.profile,
  });

  final TravelWrapped wrapped;
  final String styleId;
  final bool remember;
  final WrappedProfile? profile;
}

/// Review the trips, their transport and the video style before generation.
/// Maps are read locally only after the user confirms the selected trips.
class WrappedSetupPage extends StatefulWidget {
  const WrappedSetupPage({
    super.key,
    required this.year,
    required this.trips,
    required this.defaultStyleId,
    this.showStyle = true,
    this.initialRemember = false,
    this.timeline,
  });

  final int year;
  final List<Trip> trips;
  final String defaultStyleId;
  final bool showStyle;
  final bool initialRemember;
  final TimelineHistory? timeline;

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
  final _transports = <(String, int), TripTransport>{};
  TravelWrapped? _plan;
  Map<String, TripRoute> _routes = {};
  LocalPlaceResolver? _places;
  final _placeNames = <String, String>{};
  bool _loadingPlaces = false;
  bool _planning = false;
  late String _selectedStyleId;
  WrappedProfile? _profile;
  late bool _remember;
  bool _reduceMotion = false;
  bool _accessibilitySynced = false;
  bool _appActive = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _selectedTripIds = {for (final trip in widget.trips) trip.id};
    _updateRoutes();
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

  void _updateRoutes() {
    if (_selectedTripIds.isEmpty) {
      _plan = null;
      _routes = {};
      return;
    }
    final plan = snapshotTimelineRoutes(
      TravelWrapped.create(year: widget.year, confirmedTrips: _selectedTrips),
      widget.timeline,
    );
    _plan = plan;
    _routes = {for (final route in buildTripRoutes(plan)) route.trip.id: route};
    if (!_loadingPlaces && _routes.values.any((route) => route.legCount > 1)) {
      _loadPlaces();
    }
  }

  Future<void> _loadPlaces() async {
    _loadingPlaces = true;
    try {
      final places = await LocalPlaceResolver.load();
      if (mounted) setState(() => _places = places);
    } catch (_) {
      // The stop numbers remain available when the offline catalog is missing.
    }
  }

  String _stopName(TripRoute route, int index) {
    final label = route.stopLabel(index);
    final places = _places;
    if (places == null ||
        (label != tr('Última parada') &&
            label != tr('Primera parada') &&
            label != tr('Parada {0}', [index]))) {
      return label;
    }
    final point = route.path.stops[index];
    final name = _placeNames.putIfAbsent(
      point.label,
      () => places.nameFor(point),
    );
    return name == point.label ? label : name;
  }

  TripTransport? _transportFor(Trip trip, int leg) =>
      _transports[(trip.id, leg)] ?? trip.transportOverride;

  bool get _hasMissingTransport => _routes.values.any(
    (route) => Iterable.generate(
      route.legCount,
    ).any((leg) => _transportFor(route.trip, leg) == null),
  );

  String get _summaryText {
    final count = _selectedTripIds.length;
    final style = wrappedVideoStyleById(_selectedStyleId);
    if (count == 0) return tr('0 destinos · Estilo {0}', [style.name]);
    final seconds = estimatedWrappedSeconds(_selectedTrips, routes: _routes);
    return tr('{0} {1} · Estilo {2} · unos {3} segundos', [
      count,
      count == 1 ? tr('destino') : tr('destinos'),
      style.name,
      seconds,
    ]);
  }

  void _toggleTrip(String id, bool selected) {
    setState(() {
      if (selected) {
        _selectedTripIds.add(id);
      } else {
        _selectedTripIds.remove(id);
      }
      _updateRoutes();
    });
  }

  void _selectAllTrips() {
    setState(() {
      _selectedTripIds = {for (final trip in widget.trips) trip.id};
      _updateRoutes();
    });
  }

  void _selectNoTrips() {
    setState(() {
      _selectedTripIds = {};
      _updateRoutes();
    });
  }

  void _selectStyle(String styleId) {
    final normalized = wrappedVideoStyleById(styleId).id;
    if (normalized == _selectedStyleId) return;
    setState(() => _selectedStyleId = normalized);
  }

  Future<void> _editProfile() async {
    final result = await showDialog<WrappedVideoOptions>(
      context: context,
      builder: (_) =>
          WrappedProfileDialog(options: WrappedVideoOptions(profile: _profile)),
    );
    if (!mounted || result == null) return;
    setState(() => _profile = result.profile);
  }

  Widget _profileTile(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final profile = _profile;
    return Material(
      color: colors.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: ListTile(
        key: const ValueKey('setup-profile'),
        onTap: _planning ? null : _editProfile,
        leading: CircleAvatar(
          backgroundColor: colors.primaryContainer,
          foregroundColor: colors.onPrimaryContainer,
          backgroundImage: profile == null ? null : MemoryImage(profile.avatar),
          child: profile == null
              ? const Icon(Icons.person_add_alt_1_outlined)
              : null,
        ),
        title: Text(
          profile?.handle ?? tr('Perfil del Wrapped'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        subtitle: Text(
          profile == null
              ? tr('Añade tu foto y nombre de usuario a la portada (opcional).')
              : tr('Perfil del Wrapped'),
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        trailing: Icon(
          profile == null ? Icons.add_rounded : Icons.edit_outlined,
        ),
      ),
    );
  }

  Future<void> _confirm() async {
    final plan = _plan;
    if (plan == null || _hasMissingTransport || _planning) return;
    final transports = <String, List<TripTransport>>{};
    final requests = <String, (TripPath, List<TripTransport>)>{};
    final trips = <Trip>[];
    for (final route in _routes.values) {
      final trip = route.trip;
      final modes = [
        for (var leg = 0; leg < route.legCount; leg++)
          _transportFor(trip, leg)!,
      ];
      if (modes.length > 1) transports[trip.id] = modes;
      if (route.path.stops.length > 1 &&
          modes.any((mode) => mode != TripTransport.plane)) {
        requests[trip.id] = (route.path, modes);
      }
      trips.add(
        modes.length == 1
            ? trip.withDetails(transportOverride: modes.single)
            : trip,
      );
    }
    Map<String, List<TripPath>> routedLegs = const {};
    if (requests.isNotEmpty) {
      setState(() => _planning = true);
      try {
        routedLegs = await planLocalRoutes(requests);
      } catch (_) {
        if (mounted) {
          _routeError(
            tr('No se pudieron calcular las rutas. Vuelve a intentarlo.'),
          );
        }
        return;
      }
      if (!mounted) return;
      if (!identical(plan, _plan)) {
        setState(() => _planning = false);
        return;
      }
      for (final entry in routedLegs.entries) {
        final failed = entry.value.indexWhere((leg) => leg.points.isEmpty);
        if (failed < 0) continue;
        final route = _routes[entry.key]!;
        final mode = requests[entry.key]!.$2[failed];
        final surface = mode == TripTransport.boat
            ? tr('por agua')
            : tr('por tierra');
        _routeError(
          tr(
            '{0} · Tramo {1}. No hay una conexión {2} entre {3} y {4} en el mapa local.',
            [
              route.trip.destination,
              failed + 1,
              surface,
              _stopName(route, failed),
              _stopName(route, failed + 1),
            ],
          ),
        );
        return;
      }
    }
    Navigator.of(context).pop(
      WrappedSetupSelection(
        wrapped: TravelWrapped(
          id: plan.id,
          year: plan.year,
          createdAt: plan.createdAt,
          trips: trips,
          recordedPaths: plan.recordedPaths,
          routedLegs: routedLegs,
          hasNetworkRoutes: true,
          legTransports: transports,
        ),
        styleId: _selectedStyleId,
        remember: widget.showStyle && _remember,
        profile: _profile,
      ),
    );
  }

  void _routeError(String message) {
    setState(() => _planning = false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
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
        title: Text(tr('Prepara tu Wrapped')),
        leading: IconButton(
          key: const ValueKey('setup-back'),
          onPressed: _cancel,
          tooltip: tr('Volver sin generar'),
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
                _profileTile(context),
                const SizedBox(height: 16),
                Text(
                  tr('Revisa tus viajes y elige el transporte de cada tramo.'),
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
                          tr('Destinos'),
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
                      child: Text(tr('Todos')),
                    ),
                    TextButton(
                      key: const ValueKey('destinations-none'),
                      onPressed: widget.trips.isEmpty ? null : _selectNoTrips,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(64, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      child: Text(tr('Ninguno')),
                    ),
                  ],
                ),
                if (widget.trips.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      tr('No hay viajes confirmados en {0}.', [widget.year]),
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
                      route: _routes[trip.id],
                      stopName: _stopName,
                      transportFor: (leg) => _transportFor(trip, leg),
                      onTransportChanged: (leg, value) => setState(() {
                        _transports[(trip.id, leg)] = value;
                        if (_planning) _updateRoutes();
                      }),
                    ),
                if (widget.showStyle) ...[
                  const SizedBox(height: 14),
                  Semantics(
                    header: true,
                    child: Text(
                      tr('Estilo'),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    tr(
                      'Toca una plantilla para elegirla. Solo la seleccionada se mueve.',
                    ),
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
                  title: Text(
                    tr('Recordar este estilo'),
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(tr('Podrás cambiarlo en ajustes.')),
                ),
              if (!hasDestinations || _hasMissingTransport)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    hasDestinations
                        ? tr('Elige el transporte de cada tramo seleccionado.')
                        : tr(
                            'Elige al menos un destino para generar tu vídeo.',
                          ),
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
                onPressed:
                    hasDestinations && !_hasMissingTransport && !_planning
                    ? _confirm
                    : null,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                ),
                icon: const Icon(Icons.movie_creation_outlined),
                label: Text(
                  _planning ? tr('Comprobando rutas…') : tr('Generar mi vídeo'),
                ),
              ),
              const SizedBox(height: 6),
              OutlinedButton.icon(
                key: const ValueKey('style-generate-cancel'),
                onPressed: _cancel,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                icon: const Icon(Icons.close_rounded),
                label: Text(tr('Volver sin generar')),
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
    required this.route,
    required this.stopName,
    required this.transportFor,
    required this.onTransportChanged,
  });

  final Trip trip;
  final bool selected;
  final ValueChanged<bool> onChanged;
  final TripRoute? route;
  final String Function(TripRoute, int) stopName;
  final TripTransport? Function(int) transportFor;
  final void Function(int, TripTransport) onTransportChanged;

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
    final route = this.route;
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
            if (selected && route != null)
              for (var leg = 0; leg < route.legCount; leg++)
                PopupMenuButton<TripTransport>(
                  key: ValueKey(
                    route.legCount == 1
                        ? 'destination-transport-${trip.id}'
                        : 'destination-transport-${trip.id}-${leg + 1}',
                  ),
                  tooltip: route.legCount == 1
                      ? tr('Transporte a {0}', [trip.destination])
                      : tr('Transporte del tramo {0}', [leg + 1]),
                  initialValue: transportFor(leg),
                  onSelected: (value) => onTransportChanged(leg, value),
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
                          transportFor(leg)?.icon ?? Icons.route_outlined,
                          color: colors.primary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (route.legCount > 1)
                                Text(
                                  tr('Tramo {0} · {1} → {2}', [
                                    leg + 1,
                                    stopName(route, leg),
                                    stopName(route, leg + 1),
                                  ]),
                                  style: theme.textTheme.bodySmall,
                                ),
                              Text(
                                transportFor(leg)?.label ??
                                    tr('Elegir transporte'),
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color: colors.primary,
                                ),
                              ),
                            ],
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
        ? (reduceMotion
              ? tr(' Vista previa pausada.')
              : tr(' Vista previa animada.'))
        : '';
    return Semantics(
      button: true,
      inMutuallyExclusiveGroup: true,
      selected: selected,
      onTap: onTap,
      label: tr('Estilo {0}. {1}{2}{3}', [
        style.name,
        style.description,
        isDefault ? tr(' Tu estilo habitual.') : '',
        previewLabel,
      ]),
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
                        tr('Tu estilo habitual'),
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
