import 'package:flutter/material.dart';

import '../theme/tripply_empty_state.dart';
import '../theme/tripply_motion.dart';
import '../theme/tripply_theme.dart';
import 'travel_wrapped.dart';
import 'video/wrapped_video_options_store.dart';
import 'video/wrapped_video_preferences.dart';
import 'wrapped_detail_page.dart';
import 'wrapped_style_preferences_sheet.dart';
import 'wrapped_store.dart';
import '../l10n/tripply_strings.dart';

class WrappedLibraryPage extends StatefulWidget {
  const WrappedLibraryPage({
    super.key,
    required this.store,
    this.preferencesStore,
    this.videoOptionsStore,
  });
  final WrappedStore store;
  final WrappedVideoPreferencesStore? preferencesStore;
  final WrappedVideoOptionsStore? videoOptionsStore;

  @override
  State<WrappedLibraryPage> createState() => _WrappedLibraryPageState();
}

class _WrappedLibraryPageState extends State<WrappedLibraryPage> {
  late Future<List<TravelWrapped>> _wrappeds = widget.store.load();

  Future<void> _openStylePreferences() async {
    final store = widget.preferencesStore ?? WrappedVideoPreferencesStore();
    final preferences = await store.load();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => WrappedStylePreferencesSheet(
        initialPreferences: preferences,
        store: store,
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    TravelWrapped wrapped,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('¿Eliminar este Wrapped?')),
        content: Text(
          tr(
            'Se borrarán «Wrapped {0}», sus vídeos internos, su perfil y sus ajustes. Se conservarán tus viajes y los vídeos y fotos de tu galería.',
            [wrapped.year],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(tr('Cancelar')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(tr('Eliminar')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.store.delete(wrapped.id);
      if (!mounted) return;
      setState(() {
        _wrappeds = widget.store.load();
      });
      ScaffoldMessenger.of(
        this.context,
      ).showSnackBar(SnackBar(content: Text(tr('Wrapped eliminado.'))));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(this.context).showSnackBar(
        SnackBar(
          content: Text(
            tr('No se pudo eliminar el Wrapped. Inténtalo de nuevo.'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Mis Wrappeds')),
        actions: [
          IconButton(
            key: const ValueKey('wrapped-style-preferences'),
            onPressed: _openStylePreferences,
            tooltip: tr('Estilo de los vídeos'),
            icon: const Icon(Icons.style_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: FutureBuilder<List<TravelWrapped>>(
          future: _wrappeds,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: colors.primaryContainer,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.cloud_off_rounded,
                          color: colors.onPrimaryContainer,
                          size: 30,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        tr('No se pudieron cargar tus Wrappeds.'),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 4),
                      TextButton(
                        onPressed: () => setState(() {
                          _wrappeds = widget.store.load();
                        }),
                        child: Text(tr('Reintentar')),
                      ),
                    ],
                  ),
                ),
              );
            }
            final wrappeds = [...?snapshot.data]
              ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
            if (wrappeds.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 380),
                    child: TripplyEmptyState(
                      icon: Icons.auto_awesome_rounded,
                      title: tr('Aún no tienes Wrappeds guardados'),
                      message: tr(
                        'Cuando guardes un Wrapped aparecerá aquí. Vuelve al inicio, elige tus viajes y pulsa «Generar Wrapped» para crear el primero.',
                      ),
                    ),
                  ),
                ),
              );
            }
            final localizations = MaterialLocalizations.of(context);
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                  itemCount: wrappeds.length,
                  itemBuilder: (context, index) {
                    final wrapped = wrappeds[index];
                    final savedDate = localizations.formatCompactDate(
                      wrapped.createdAt,
                    );
                    final savedTime = localizations.formatTimeOfDay(
                      TimeOfDay.fromDateTime(wrapped.createdAt),
                    );
                    return TripplyReveal(
                      key: ValueKey('wrapped-card-${wrapped.id}'),
                      delay: Duration(
                        milliseconds: 40 + (index.clamp(0, 6) * 45),
                      ),
                      child: Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: InkWell(
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (context) => WrappedDetailPage(
                                wrapped: wrapped,
                                store: widget.store,
                                alreadySaved: true,
                                videoOptionsStore: widget.videoOptionsStore,
                              ),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              children: [
                                Container(
                                  width: 56,
                                  height: 56,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    gradient: TripplyPalette.heroGradient,
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                  child: Text(
                                    '${wrapped.year}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Wrapped ${wrapped.year}',
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 17,
                                            ),
                                      ),
                                      const SizedBox(height: 3),
                                      Row(
                                        children: [
                                          Icon(
                                            Icons.luggage_rounded,
                                            size: 13,
                                            color: colors.onSurfaceVariant,
                                          ),
                                          const SizedBox(width: 5),
                                          Expanded(
                                            child: Text(
                                              '${wrapped.trips.length} ${wrapped.trips.length == 1 ? tr('viaje') : tr('viajes')} · $savedDate, $savedTime',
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
                                const SizedBox(width: 4),
                                IconButton(
                                  key: ValueKey('delete-wrapped-${wrapped.id}'),
                                  tooltip: tr('Eliminar Wrapped'),
                                  onPressed: () =>
                                      _confirmDelete(context, wrapped),
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                                Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: colors.primaryContainer,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.chevron_right_rounded,
                                    color: colors.onPrimaryContainer,
                                    size: 20,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
