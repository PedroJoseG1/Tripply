import 'package:flutter/material.dart';

import '../trips/trip.dart';
import '../trips/trip_photo_summary.dart';
import 'travel_wrapped.dart';
import 'wrapped_store.dart';
import 'animation/wrapped_animation_page.dart';

class WrappedDetailPage extends StatefulWidget {
  const WrappedDetailPage({
    super.key,
    required this.wrapped,
    required this.store,
    this.alreadySaved = false,
  });

  final TravelWrapped wrapped;
  final WrappedStore store;
  final bool alreadySaved;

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
        const SnackBar(content: Text('Wrapped guardado en tu dispositivo.')),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudo guardar el Wrapped. Inténtalo de nuevo.'),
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
                padding: const EdgeInsets.all(20),
                itemCount: wrapped.trips.length + 1,
                itemBuilder: (context, index) {
                  if (index != 0) {
                    return _WrappedTripCard(trip: wrapped.trips[index - 1]);
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Card(
                        color: theme.colorScheme.primaryContainer,
                        elevation: 0,
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Icon(
                                Icons.public,
                                color: theme.colorScheme.onPrimaryContainer,
                                size: 44,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Tu año en viajes',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  color: theme.colorScheme.onPrimaryContainer,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                '${wrapped.trips.length} ${wrapped.trips.length == 1 ? 'viaje confirmado' : 'viajes confirmados'} · ${wrapped.photoCount} fotos',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: theme.colorScheme.onPrimaryContainer,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _saved
                                    ? 'Guardado el ${localizations.formatCompactDate(wrapped.createdAt)}'
                                    : 'Revisa tus viajes antes de guardar el Wrapped.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: theme.colorScheme.onPrimaryContainer,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      FilledButton.icon(
                        onPressed: _saving
                            ? null
                            : () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (context) =>
                                      WrappedAnimationPage(wrapped: wrapped),
                                ),
                              ),
                        icon: const Icon(Icons.play_circle_outline),
                        label: const Text('Ver animación del viaje'),
                      ),
                      const SizedBox(height: 16),
                      Text('Tu recorrido', style: theme.textTheme.titleLarge),
                      const SizedBox(height: 12),
                    ],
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
                    icon: const Icon(Icons.check_circle_outline),
                    label: const Text('Volver'),
                  )
                : FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.bookmark_add_outlined),
                    label: Text(_saving ? 'Guardando…' : 'Guardar Wrapped'),
                  ),
          ),
        ),
      ),
    );
  }
}

class _WrappedTripCard extends StatelessWidget {
  const _WrappedTripCard({required this.trip});
  final Trip trip;

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    final start = localizations.formatCompactDate(trip.startDate);
    final end = localizations.formatCompactDate(trip.endDate);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.location_on_outlined),
              title: Text(trip.destination),
              subtitle: Text(
                '${trip.origin.isEmpty ? '' : 'Desde ${trip.origin}\n'}${start == end ? start : '$start – $end'}',
              ),
            ),
            if (trip.allPhotoIds.isNotEmpty)
              TripPhotoSummary(photoIds: trip.allPhotoIds),
          ],
        ),
      ),
    );
  }
}
