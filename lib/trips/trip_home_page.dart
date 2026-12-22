import 'package:flutter/material.dart';

import 'gallery_service.dart';
import 'trip.dart';
import 'trip_form.dart';
import 'trip_store.dart';
import 'whatsapp_correlation.dart';
import 'whatsapp_review.dart';
import 'wrapped_year_picker.dart';
import 'trip_photo_summary.dart';
import '../wrapped/travel_wrapped.dart';
import '../wrapped/wrapped_detail_page.dart';
import '../wrapped/wrapped_library_page.dart';
import '../wrapped/wrapped_store.dart';

class TripHomePage extends StatefulWidget {
  const TripHomePage({super.key, this.store, this.gallery, this.wrappedStore});

  final TripStore? store;
  final GalleryService? gallery;
  final WrappedStore? wrappedStore;

  @override
  State<TripHomePage> createState() => _TripHomePageState();
}

class _TripHomePageState extends State<TripHomePage> {
  late final _store = widget.store ?? TripStore();
  late final _gallery = widget.gallery ?? GalleryService();
  late final _wrappedStore = widget.wrappedStore ?? WrappedStore();
  List<Trip> _trips = [];
  List<Trip> _suggestions = [];
  GalleryScan? _scanResult;
  bool _loading = true;
  bool _loadFailed = false;
  bool _scanning = false;
  bool _saving = false;
  GalleryProgress _progress = const GalleryProgress('', 0);
  int _wrappedYear = DateTime.now().year;
  bool _yearChosen = false;

  int get _earliestYear {
    final result = _scanResult;
    if (result == null || result.access == GalleryAccess.denied) return 1900;
    return result.oldestPhotoDate?.year ?? DateTime.now().year;
  }

  List<Trip> get _yearSuggestions =>
      _suggestions.where((trip) => trip.occursInYear(_wrappedYear)).toList();

  Future<void> _chooseYear() async {
    final year = await showWrappedYearPicker(
      context,
      earliestYear: _earliestYear,
      selectedYear: _wrappedYear,
    );
    if (!mounted || year == null) return;
    setState(() {
      _wrappedYear = year;
      _yearChosen = true;
    });
  }

  void _generateWrapped() {
    if (_busy || !_trips.any((trip) => trip.occursInYear(_wrappedYear))) return;
    final wrapped = TravelWrapped.create(
      year: _wrappedYear,
      confirmedTrips: _trips,
    );
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) =>
            WrappedDetailPage(wrapped: wrapped, store: _wrappedStore),
      ),
    );
  }

  void _openWrappeds() => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (context) => WrappedLibraryPage(store: _wrappedStore),
    ),
  );

  bool get _busy => _loading || _scanning || _saving || _loadFailed;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    try {
      final trips = await _store.load();
      if (!mounted) return;
      setState(() => _trips = trips);
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadFailed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _scan() async {
    if (_busy) return;
    setState(() {
      _scanning = true;
      _progress = const GalleryProgress('Solicitando acceso a la galería…', 0);
    });
    try {
      final result = await _gallery.scan(
        onProgress: (progress) {
          if (mounted) setState(() => _progress = progress);
        },
      );
      if (!mounted) return;
      final importedIds = _trips.expand((trip) => trip.allPhotoIds).toSet();
      final savedTripIds = _trips.map((trip) => trip.id).toSet();
      setState(() {
        _scanResult = result;
        _scanning = false;
        if (_wrappedYear < _earliestYear) {
          _wrappedYear = DateTime.now().year;
          _yearChosen = false;
        }
        _suggestions = result.trips
            .where(
              (trip) =>
                  !savedTripIds.contains(trip.id) &&
                  !trip.allPhotoIds.any(importedIds.contains),
            )
            .toList();
      });
      if (result.access != GalleryAccess.denied && !_yearChosen) {
        await _chooseYear();
      }
    } catch (_) {
      if (mounted) {
        _message(
          'No se pudo analizar la galería. Puedes reintentarlo o añadir un viaje manualmente.',
        );
      }
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  void _message(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<bool> _saveTrips(List<Trip> trips) async {
    if (_busy) return false;
    setState(() => _saving = true);
    try {
      await _store.save(trips);
      if (!mounted) return false;
      setState(() => _trips = trips);
      return true;
    } catch (_) {
      if (mounted) {
        _message('No se pudieron guardar los viajes. Inténtalo de nuevo.');
      }
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _edit({Trip? trip, bool suggestion = false}) async {
    if (_busy) return;
    final result = await Navigator.of(context).push<Trip>(
      MaterialPageRoute(
        builder: (context) => TripForm(trip: trip, wrappedYear: _wrappedYear),
      ),
    );
    if (!mounted || result == null) return;
    if (suggestion) {
      if (await _saveTrips([..._trips, result]) && mounted) {
        setState(
          () => _suggestions.removeWhere((item) => item.id == result.id),
        );
        _message('Viaje guardado.');
      }
      return;
    }
    final updated = _trips.where((item) => item.id != result.id).toList()
      ..add(result);
    if (await _saveTrips(updated) && mounted) _message('Viaje guardado.');
  }

  Future<void> _import(List<Trip> trips) async {
    if (trips.isEmpty) return;
    final ids = trips.map((trip) => trip.id).toSet();
    if (await _saveTrips([..._trips, ...trips]) && mounted) {
      setState(() => _suggestions.removeWhere((trip) => ids.contains(trip.id)));
      _message(
        trips.length == 1
            ? 'Viaje guardado.'
            : '${trips.length} viajes guardados.',
      );
    }
  }

  Future<void> _delete(Trip trip) async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Eliminar viaje?'),
        content: Text(trip.destination),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await _saveTrips(_trips.where((item) => item.id != trip.id).toList());
  }

  List<WhatsAppPhoto> _whatsappFor(Trip trip) => photosForTrip(trip, [
    ..._trips,
    ..._suggestions,
  ], _scanResult?.whatsappPhotos ?? []);

  Future<void> _reviewWhatsApp(Trip trip) async {
    if (_busy) return;
    final photos = _whatsappFor(trip);
    final result = await Navigator.of(context).push<List<ConfirmedPhoto>>(
      MaterialPageRoute(
        builder: (context) => WhatsAppReview(
          trip: trip,
          photos: photos,
          records: _scanResult?.geotaggedRecords ?? [],
        ),
      ),
    );
    if (!mounted || result == null || result.isEmpty) return;
    final updated = trip.withConfirmedPhotos([
      ...trip.confirmedPhotos,
      ...result,
    ]);
    if (await _saveTrips(
          _trips.map((item) => item.id == trip.id ? updated : item).toList(),
        ) &&
        mounted) {
      _message('${result.length} fotos de WhatsApp confirmadas.');
    }
  }

  Trip? _albumUpdate(Trip saved) {
    final existing = saved.allPhotoIds.toSet();
    final others = _trips
        .where((trip) => trip.id != saved.id)
        .expand((trip) => trip.allPhotoIds)
        .toSet();
    for (final candidate in _scanResult?.trips ?? <Trip>[]) {
      if (candidate.albumName == null ||
          !candidate.allPhotoIds.any(existing.contains)) {
        continue;
      }
      final additional = candidate.albumPhotoIds
          .where((id) => !existing.contains(id) && !others.contains(id))
          .toList();
      if (additional.isNotEmpty) {
        return saved.withAlbum(candidate.albumName!, additional);
      }
    }
    return null;
  }

  Future<void> _reviewAlbum(Trip saved, Trip updated) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('¿Añadir fotos de ${updated.albumName}?'),
        content: Text(
          'Se asociarán ${updated.allPhotoIds.length - saved.allPhotoIds.length} fotos al viaje ${saved.destination}. Revisa que el álbum corresponde a este viaje.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirmar álbum'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _saveTrips(
      _trips.map((trip) => trip.id == saved.id ? updated : trip).toList(),
    );
  }

  String _scanSummary(GalleryScan result) {
    if (result.access == GalleryAccess.denied) {
      return 'El acceso a la galería está denegado. Puedes añadir tus viajes manualmente o cambiar el permiso en Ajustes.';
    }
    final limited = result.access == GalleryAccess.limited
        ? ' Acceso limitado a las fotos que seleccionaste.'
        : '';
    if (result.hasMediaLocationAccess == false) {
      return 'La galería está accesible, pero Android ha denegado la ubicación original de las fotos. Permite el acceso a esa información en Ajustes y vuelve a analizar.$limited';
    }
    if (result.totalPhotos == 0) return 'No hay fotos accesibles.$limited';
    if (result.geotaggedPhotos == 0 && result.trips.isEmpty) {
      return 'No se encontraron fotos con fecha y ubicación GPS. Comprueba los permisos de ubicación de las fotos o añade los viajes manualmente.$limited';
    }
    final summary =
        '${result.geotaggedPhotos} de ${result.totalPhotos} fotos con fecha y ubicación.';
    if (result.trips.isEmpty) {
      return '$summary Se ha leído su ubicación, pero no se detectaron desplazamientos fuera de la zona habitual o suficientes fotos para identificar un viaje.$limited';
    }
    if (_yearSuggestions.isEmpty) {
      return '$summary No quedan propuestas nuevas para $_wrappedYear.$limited';
    }
    return '$summary Revisa los posibles viajes antes de guardarlos.$limited';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final saved =
        _trips.where((trip) => trip.occursInYear(_wrappedYear)).toList()
          ..sort((a, b) => b.startDate.compareTo(a.startDate));
    final suggestions = _yearSuggestions;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tripply'),
        actions: [
          TextButton.icon(
            onPressed: _openWrappeds,
            icon: const Icon(Icons.bookmarks_outlined),
            label: const Text('Mis Wrappeds'),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                Text(
                  'Tus recuerdos de viaje',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Encuentra los viajes de tus fotos o añade los que recuerdes.',
                  style: theme.textTheme.bodyLarge,
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.calendar_today_outlined),
                  title: Text(
                    'Wrapped $_wrappedYear',
                    style: theme.textTheme.titleLarge,
                  ),
                  subtitle: Text(
                    '${_wrappedYear == DateTime.now().year ? 'Año actual' : 'Año seleccionado'} · ${saved.length} ${saved.length == 1 ? 'viaje confirmado' : 'viajes confirmados'}',
                  ),
                  trailing: TextButton(
                    onPressed: _busy ? null : _chooseYear,
                    child: const Text('Cambiar año'),
                  ),
                ),
                FilledButton.icon(
                  onPressed: _busy || saved.isEmpty ? null : _generateWrapped,
                  icon: const Icon(Icons.auto_awesome_outlined),
                  label: const Text('Generar Wrapped'),
                ),
                const SizedBox(height: 24),
                Card(
                  elevation: 0,
                  color: colors.primaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Icon(
                          Icons.photo_library_outlined,
                          color: colors.onPrimaryContainer,
                          size: 36,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Detectar viajes',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: colors.onPrimaryContainer,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Tus fotos y viajes se procesan y guardan en tu dispositivo, sin servidores de Tripply. El geocodificador del sistema puede consultar nombres o coordenadas en Internet.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: colors.onPrimaryContainer),
                        ),
                        const SizedBox(height: 20),
                        FilledButton.icon(
                          onPressed: _busy ? null : _scan,
                          icon: const Icon(Icons.photo_library),
                          label: Text(
                            _scanResult == null
                                ? 'Acceder a la galería'
                                : 'Volver a analizar',
                          ),
                        ),
                        if (_scanning) ...[
                          const SizedBox(height: 16),
                          LinearProgressIndicator(
                            value: _progress.value,
                            semanticsLabel: 'Progreso del análisis',
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(child: Text(_progress.message)),
                              Text(
                                '${(_progress.value * 100).round()} %',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (!_scanning && _scanResult != null) ...[
                          const SizedBox(height: 12),
                          Text(_scanSummary(_scanResult!)),
                          if (_scanResult!.access != GalleryAccess.full ||
                              _scanResult!.hasMediaLocationAccess == false ||
                              _scanResult!.geotaggedPhotos == 0)
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () async {
                                      try {
                                        await _gallery.openSettings();
                                      } catch (_) {
                                        if (mounted) {
                                          _message(
                                            'Abre los ajustes de Tripply en tu dispositivo.',
                                          );
                                        }
                                      }
                                    },
                              child: const Text('Abrir Ajustes'),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _edit(),
                  icon: const Icon(Icons.add_location_alt_outlined),
                  label: const Text('Añadir viaje manualmente'),
                ),
                if (_loadFailed) ...[
                  const SizedBox(height: 16),
                  const Text('No se pudieron cargar tus viajes guardados.'),
                  TextButton(onPressed: _load, child: const Text('Reintentar')),
                ],
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                if (suggestions.isNotEmpty) ...[
                  const SizedBox(height: 28),
                  Text(
                    'Viajes detectados (${suggestions.length})',
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  for (final trip in suggestions)
                    _TripCard(
                      trip: trip,
                      actions: [
                        if (_whatsappFor(trip).isNotEmpty)
                          Text(
                            '${_whatsappFor(trip).length} fotos de WhatsApp para revisar al guardar',
                          ),
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () => setState(() => _suggestions.remove(trip)),
                          child: const Text('Descartar'),
                        ),
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () => _edit(trip: trip, suggestion: true),
                          child: const Text('Editar'),
                        ),
                        FilledButton.tonal(
                          onPressed: _busy
                              ? null
                              : () => trip.albumName != null
                                    ? _edit(trip: trip, suggestion: true)
                                    : _import([trip]),
                          child: Text(
                            trip.albumName != null
                                ? 'Revisar álbum'
                                : 'Guardar',
                          ),
                        ),
                      ],
                    ),
                  if (suggestions.any((trip) => trip.albumName == null))
                    OutlinedButton(
                      onPressed: _busy
                          ? null
                          : () => _import(
                              suggestions
                                  .where((trip) => trip.albumName == null)
                                  .toList(),
                            ),
                      child: const Text('Guardar todos los detectados'),
                    ),
                ],
                const SizedBox(height: 28),
                Text(
                  'Mis viajes (${saved.length})',
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                if (!_loading && !_loadFailed && saved.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('Tus viajes guardados aparecerán aquí.'),
                  ),
                for (final trip in saved)
                  _TripCard(
                    trip: trip,
                    actions: [
                      if (_albumUpdate(trip) case final Trip updated)
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () => _reviewAlbum(trip, updated),
                          child: const Text('Revisar álbum'),
                        ),
                      if (_whatsappFor(trip).isNotEmpty)
                        TextButton(
                          onPressed: _busy ? null : () => _reviewWhatsApp(trip),
                          child: Text(
                            'Revisar WhatsApp (${_whatsappFor(trip).length})',
                          ),
                        ),
                      IconButton(
                        onPressed: _busy ? null : () => _edit(trip: trip),
                        tooltip: 'Editar viaje',
                        icon: const Icon(Icons.edit_outlined),
                      ),
                      IconButton(
                        onPressed: _busy ? null : () => _delete(trip),
                        tooltip: 'Eliminar viaje',
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ],
                  ),
                if (_saving) const LinearProgressIndicator(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TripCard extends StatelessWidget {
  const _TripCard({required this.trip, required this.actions});

  final Trip trip;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    final date = localizations.formatCompactDate(trip.startDate);
    final end = localizations.formatCompactDate(trip.endDate);
    final dates = date == end ? date : '$date – $end';
    final source = trip.source == TripSource.gallery
        ? '${trip.allPhotoIds.length} fotos · ${trip.stops.length} ubicaciones${trip.albumName == null ? '' : '\nÁlbum: ${trip.albumName}'}${trip.confirmedPhotos.isEmpty ? '' : '\n${trip.confirmedPhotos.length} de WhatsApp confirmadas'}'
        : 'Viaje manual';
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                trip.source == TripSource.gallery
                    ? Icons.photo_camera_outlined
                    : Icons.location_on_outlined,
              ),
              title: Text(
                trip.destination,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                '${trip.origin.isEmpty ? '' : 'Desde ${trip.origin}\n'}$dates\n$source',
              ),
            ),
            if (trip.allPhotoIds.isNotEmpty) ...[
              TripPhotoSummary(photoIds: trip.allPhotoIds),
              const SizedBox(height: 8),
            ],
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(spacing: 4, children: actions),
            ),
          ],
        ),
      ),
    );
  }
}
