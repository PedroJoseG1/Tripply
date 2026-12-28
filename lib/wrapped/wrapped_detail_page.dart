import 'package:flutter/material.dart';

import '../ads/ad_banner.dart';
import '../ads/ad_information.dart';
import '../theme/tripply_motion.dart';
import '../theme/tripply_theme.dart';
import '../trips/trip.dart';
import '../trips/trip_photo_summary.dart';
import '../trips/trip_transport_icon.dart';
import 'travel_wrapped.dart';
import 'video/wrapped_video_options_store.dart';
import 'wrapped_store.dart';
import 'animation/passport_stamps_page.dart';
import 'animation/wrapped_animation_page.dart';
import '../l10n/tripply_strings.dart';

class WrappedDetailPage extends StatefulWidget {
  const WrappedDetailPage({
    super.key,
    required this.wrapped,
    required this.store,
    this.alreadySaved = false,
    this.videoOptionsStore,
  });

  final TravelWrapped wrapped;
  final WrappedStore store;
  final bool alreadySaved;
  final WrappedVideoOptionsStore? videoOptionsStore;

  @override
  State<WrappedDetailPage> createState() => _WrappedDetailPageState();
}

class _WrappedDetailPageState extends State<WrappedDetailPage> {
  late bool _saved = widget.alreadySaved;
  bool _saving = false;

  Future<void> _save() async {
    if (_saving || _saved) return;
    setState(() => _saving = true);
    try {
      await widget.store.save(widget.wrapped);
      if (!mounted) return;
      setState(() => _saved = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Wrapped guardado en tu dispositivo.'))),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr('No se pudo guardar el Wrapped. Inténtalo de nuevo.'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wrapped = widget.wrapped;
    final theme = Theme.of(context);
    final localizations = MaterialLocalizations.of(context);
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(title: Text('Wrapped ${wrapped.year}')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 36),
                itemCount: wrapped.trips.length + 2,
                itemBuilder: (context, index) {
                  if (index == wrapped.trips.length + 1) {
                    return const AdBanner(
                      key: ValueKey('detail-ad-banner'),
                      placement: AdPlacement.wrapped,
                    );
                  }
                  if (index != 0) {
                    final trip = wrapped.trips[index - 1];
                    return TripplyReveal(
                      key: ValueKey('wrapped-trip-${trip.id}'),
                      delay: Duration(
                        milliseconds: 60 + ((index - 1).clamp(0, 5) * 45),
                      ),
                      child: _WrappedTripCard(
                        index: index,
                        trip: trip,
                        transports:
                            wrapped.legTransports[trip.id] ??
                            [?trip.transportOverride],
                      ),
                    );
                  }
                  return TripplyReveal(
                    key: const ValueKey('wrapped-hero'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            gradient: TripplyPalette.heroGradient,
                            borderRadius: BorderRadius.circular(28),
                            boxShadow: [
                              BoxShadow(
                                color: TripplyPalette.sunset.withValues(
                                  alpha: .28,
                                ),
                                blurRadius: 30,
                                offset: const Offset(0, 16),
                              ),
                            ],
                          ),
                          child: Stack(
                            children: [
                              Positioned(
                                top: -60,
                                right: -40,
                                child: Container(
                                  width: 170,
                                  height: 170,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white.withValues(alpha: .10),
                                  ),
                                ),
                              ),
                              Positioned(
                                bottom: -70,
                                left: -30,
                                child: Container(
                                  width: 150,
                                  height: 150,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white.withValues(alpha: .08),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.all(20),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 7,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.white.withValues(
                                              alpha: .18,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              999,
                                            ),
                                            border: Border.all(
                                              color: Colors.white.withValues(
                                                alpha: .28,
                                              ),
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(
                                                Icons.public_rounded,
                                                color: Colors.white,
                                                size: 14,
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                '${wrapped.year}',
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 13,
                                                  letterSpacing: .1,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      tr('Tu año en viajes'),
                                      style: theme.textTheme.headlineMedium
                                          ?.copyWith(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      tr('{0} {1} · {2} fotos', [
                                        wrapped.trips.length,
                                        wrapped.trips.length == 1
                                            ? tr('viaje confirmado')
                                            : tr('viajes confirmados'),
                                        wrapped.photoCount,
                                      ]),
                                      style: theme.textTheme.bodyLarge
                                          ?.copyWith(
                                            color: Colors.white.withValues(
                                              alpha: .92,
                                            ),
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        Icon(
                                          _saved
                                              ? Icons.check_circle_rounded
                                              : Icons.info_outline_rounded,
                                          color: Colors.white.withValues(
                                            alpha: .9,
                                          ),
                                          size: 16,
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            _saved
                                                ? tr('Guardado el {0}', [
                                                    localizations
                                                        .formatCompactDate(
                                                          wrapped.createdAt,
                                                        ),
                                                  ])
                                                : tr(
                                                    'Revisa tus viajes antes de guardar el Wrapped.',
                                                  ),
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: Colors.white
                                                      .withValues(alpha: .88),
                                                  height: 1.35,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 18),
                                    FilledButton.icon(
                                      onPressed: _saving
                                          ? null
                                          : () => Navigator.of(context).push(
                                              MaterialPageRoute(
                                                builder: (context) =>
                                                    WrappedAnimationPage(
                                                      wrapped: wrapped,
                                                      videoOptionsStore: widget
                                                          .videoOptionsStore,
                                                    ),
                                              ),
                                            ),
                                      icon: const Icon(
                                        Icons.play_circle_outline_rounded,
                                        size: 21,
                                      ),
                                      label: Text(
                                        tr('Ver animación del viaje'),
                                      ),
                                      style: FilledButton.styleFrom(
                                        backgroundColor: Colors.white,
                                        foregroundColor:
                                            TripplyPalette.deepEmber,
                                        minimumSize: const Size.fromHeight(50),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            15,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    OutlinedButton.icon(
                                      key: const ValueKey(
                                        'passport-stamps-button',
                                      ),
                                      onPressed: _saving
                                          ? null
                                          : () => Navigator.of(context).push(
                                              MaterialPageRoute(
                                                builder: (context) =>
                                                    PassportStampsPage(
                                                      wrapped: wrapped,
                                                    ),
                                              ),
                                            ),
                                      icon: const Icon(
                                        Icons.style_rounded,
                                        size: 20,
                                      ),
                                      label: Text(tr('Sellos de pasaporte')),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: Colors.white,
                                        side: BorderSide(
                                          color: Colors.white.withValues(
                                            alpha: .6,
                                          ),
                                        ),
                                        minimumSize: const Size.fromHeight(48),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            15,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 26),
                        _SectionHeader(
                          icon: Icons.route_rounded,
                          title: tr('Tu recorrido'),
                        ),
                        const SizedBox(height: 12),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: _saved
                ? OutlinedButton.icon(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    icon: const Icon(Icons.check_circle_outline_rounded),
                    label: Text(tr('Volver')),
                  )
                : FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    icon: _saving
                        ? SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: theme.colorScheme.onPrimary,
                            ),
                          )
                        : const Icon(Icons.bookmark_add_outlined),
                    label: Text(
                      _saving ? tr('Guardando…') : tr('Guardar Wrapped'),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 17, color: colors.onPrimaryContainer),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(title, style: theme.textTheme.titleLarge)),
      ],
    );
  }
}

class _WrappedTripCard extends StatelessWidget {
  const _WrappedTripCard({
    required this.index,
    required this.trip,
    required this.transports,
  });
  final int index;
  final Trip trip;
  final List<TripTransport> transports;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final localizations = MaterialLocalizations.of(context);
    final start = localizations.formatCompactDate(trip.startDate);
    final end = localizations.formatCompactDate(trip.endDate);
    final dates = start == end ? start : '$start – $end';
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: TripplyPalette.heroGradient,
                    borderRadius: BorderRadius.circular(15),
                    boxShadow: [
                      BoxShadow(
                        color: TripplyPalette.orange.withValues(alpha: .26),
                        blurRadius: 12,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Text(
                    '$index',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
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
                      if (transports.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            for (final (i, transport)
                                in transports.indexed) ...[
                              if (i > 0)
                                Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 14,
                                  color: colors.primary,
                                ),
                              Icon(
                                transport.icon,
                                size: 16,
                                color: colors.primary,
                              ),
                              Text(
                                transport.label,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: colors.primary,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                      if (trip.origin.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(
                              Icons.flight_takeoff_rounded,
                              size: 13,
                              color: colors.onSurfaceVariant,
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                tr('Desde {0}', [trip.origin]),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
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
                    ],
                  ),
                ),
              ],
            ),
            if (trip.allPhotoIds.isNotEmpty) ...[
              const SizedBox(height: 14),
              TripPhotoSummary(photoIds: trip.allPhotoIds),
            ],
          ],
        ),
      ),
    );
  }
}
