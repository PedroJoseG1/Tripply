import 'package:flutter/material.dart';

import '../theme/tripply_motion.dart';
import '../theme/tripply_theme.dart';
import 'travel_wrapped.dart';
import 'wrapped_detail_page.dart';
import 'wrapped_store.dart';

class WrappedLibraryPage extends StatefulWidget {
  const WrappedLibraryPage({super.key, required this.store});
  final WrappedStore store;

  @override
  State<WrappedLibraryPage> createState() => _WrappedLibraryPageState();
}

class _WrappedLibraryPageState extends State<WrappedLibraryPage> {
  late Future<List<TravelWrapped>> _wrappeds = widget.store.load();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Mis Wrappeds')),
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
                      const Text(
                        'No se pudieron cargar tus Wrappeds.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 4),
                      TextButton(
                        onPressed: () =>
                            setState(() => _wrappeds = widget.store.load()),
                        child: const Text('Reintentar'),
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
                    constraints: const BoxConstraints(maxWidth: 340),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 84,
                          height: 84,
                          decoration: BoxDecoration(
                            color: colors.primaryContainer,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.auto_awesome_rounded,
                            color: colors.onPrimaryContainer,
                            size: 38,
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          'Aún no tienes Wrappeds guardados. Crea uno desde tus viajes confirmados.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: colors.onSurfaceVariant,
                            height: 1.45,
                          ),
                        ),
                      ],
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
                                              '${wrapped.trips.length} ${wrapped.trips.length == 1 ? 'viaje' : 'viajes'} · $savedDate, $savedTime',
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
                                const SizedBox(width: 8),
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
