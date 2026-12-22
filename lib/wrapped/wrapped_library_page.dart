import 'package:flutter/material.dart';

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
  Widget build(BuildContext context) => Scaffold(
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
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('No se pudieron cargar tus Wrappeds.'),
                  TextButton(
                    onPressed: () =>
                        setState(() => _wrappeds = widget.store.load()),
                    child: const Text('Reintentar'),
                  ),
                ],
              ),
            );
          }
          final wrappeds = [...?snapshot.data]
            ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
          if (wrappeds.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Aún no tienes Wrappeds guardados. Crea uno desde tus viajes confirmados.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          final localizations = MaterialLocalizations.of(context);
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView.builder(
                padding: const EdgeInsets.all(20),
                itemCount: wrappeds.length,
                itemBuilder: (context, index) {
                  final wrapped = wrappeds[index];
                  final savedDate = localizations.formatCompactDate(
                    wrapped.createdAt,
                  );
                  final savedTime = localizations.formatTimeOfDay(
                    TimeOfDay.fromDateTime(wrapped.createdAt),
                  );
                  return Card(
                    child: ListTile(
                      leading: const Icon(Icons.auto_awesome_outlined),
                      title: Text('Wrapped ${wrapped.year}'),
                      subtitle: Text(
                        '${wrapped.trips.length} ${wrapped.trips.length == 1 ? 'viaje' : 'viajes'} · $savedDate, $savedTime',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (context) => WrappedDetailPage(
                            wrapped: wrapped,
                            store: widget.store,
                            alreadySaved: true,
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
