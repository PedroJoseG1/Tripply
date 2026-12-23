import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'gallery_service.dart';
import 'trip.dart';
import 'trip_form.dart';
import 'trip_store.dart';
import 'whatsapp_correlation.dart';
import 'whatsapp_review.dart';
import 'wrapped_year_picker.dart';
import 'trip_photo_summary.dart';
import '../theme/tripply_motion.dart';
import '../theme/tripply_theme.dart';
import '../wrapped/travel_wrapped.dart';
import '../wrapped/wrapped_detail_page.dart';
import '../wrapped/wrapped_library_page.dart';
import '../wrapped/wrapped_store.dart';
import '../timeline/timeline_history.dart';
import '../timeline/timeline_store.dart';
import '../timeline/timeline_photo_association.dart';
import '../timeline/timeline_review_page.dart';

class TripHomePage extends StatefulWidget {
  const TripHomePage({
    super.key,
    this.store,
    this.gallery,
    this.wrappedStore,
    this.timelineStore,
  });

  final TripStore? store;
  final GalleryService? gallery;
  final WrappedStore? wrappedStore;
  final TimelineStore? timelineStore;

  @override
  State<TripHomePage> createState() => _TripHomePageState();
}

class _TripHomePageState extends State<TripHomePage> {
  static const _shareChannel = MethodChannel('tripply/timeline_share');
  late final _store = widget.store ?? TripStore();
  late final _gallery = widget.gallery ?? GalleryService();
  late final _wrappedStore = widget.wrappedStore ?? WrappedStore();
  late final _timelineStore = widget.timelineStore ?? TimelineStore();
  TimelineHistory? _timeline;
  bool _timelineLoading = true;
  bool _importingTimeline = false;
  bool _timelineLoadFailed = false;
  bool _sharedTimelinePending = false;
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
  final _suggestionsKey = GlobalKey();
  bool _revealSuggestions = false;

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

  bool get _busy =>
      _loading ||
      _scanning ||
      _saving ||
      _loadFailed ||
      _timelineLoading ||
      _importingTimeline;

  @override
  void initState() {
    super.initState();
    if (defaultTargetPlatform == TargetPlatform.android) {
      _sharedTimelinePending = true;
      _shareChannel.setMethodCallHandler((call) async {
        if (call.method == 'timelineShared' && mounted) {
          setState(() => _sharedTimelinePending = true);
        }
      });
    }
    _load();
    _loadTimeline();
  }

  @override
  void dispose() {
    if (defaultTargetPlatform == TargetPlatform.android) {
      _shareChannel.setMethodCallHandler(null);
    }
    super.dispose();
  }

  Future<void> _receiveSharedTimeline() async {
    if (!mounted || !_sharedTimelinePending || _busy) return;
    _sharedTimelinePending = false;
    await _importTimeline(
      importer: () async {
        final path = await _shareChannel.invokeMethod<String>(
          'takeSharedTimeline',
        );
        if (path == null) return null;
        return _timelineStore.importFromSharedFile(path);
      },
    );
  }

  Future<void> _loadTimeline() async {
    try {
      final history = await _timelineStore.load();
      if (mounted) setState(() => _timeline = history);
    } catch (_) {
      if (mounted) setState(() => _timelineLoadFailed = true);
    } finally {
      if (mounted) setState(() => _timelineLoading = false);
    }
  }

  Future<void> _importTimeline({
    Future<TimelineHistory?> Function()? importer,
  }) async {
    if (_busy) return;
    setState(() => _importingTimeline = true);
    var changed = false;
    try {
      final history = await (importer ?? _timelineStore.importFromPicker)();
      if (!mounted || history == null) return;
      setState(() {
        _timeline = history;
        _timelineLoadFailed = false;
      });
      changed = true;
      _message(
        'Cronología importada. Se relacionará con las fotos de la galería.',
      );
    } on MissingPluginException {
      // The share channel is Android-only and is absent in widget tests.
    } on FormatException catch (error) {
      if (mounted) _message(error.message);
    } catch (_) {
      if (mounted) {
        _message(
          'No se pudo importar la Cronología. Comprueba el archivo JSON.',
        );
      }
    } finally {
      if (mounted) setState(() => _importingTimeline = false);
    }
    if (changed && mounted) await _scan();
  }

  Future<void> _removeTimeline() async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Quitar la Cronología?'),
        content: const Text(
          'Se eliminará la copia local del historial importado. Los viajes y Wrappeds que ya confirmaste seguirán disponibles.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Quitar'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _importingTimeline = true);
    try {
      await _timelineStore.remove();
      if (!mounted) return;
      setState(() {
        _timeline = null;
        _suggestions.removeWhere((trip) => trip.timelinePhotoCount > 0);
        _scanResult = null;
      });
    } catch (_) {
      if (mounted) _message('No se pudo quitar la Cronología.');
    } finally {
      if (mounted) setState(() => _importingTimeline = false);
    }
  }

  Future<void> _timelineHelp() async {
    final android = defaultTargetPlatform == TargetPlatform.android;
    final openSettings = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Descarga tu Cronología'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Descarga tu historial de Google Maps para localizar las fotos que no tienen GPS.',
              ),
              const SizedBox(height: 16),
              Text(
                android
                    ? '1. Abre los ajustes de Google. Si es necesario, entra en Ubicación → Servicios de ubicación → Cronología.'
                    : '1. Abre Google Maps → perfil → Ajustes → Ubicación y privacidad.',
              ),
              const SizedBox(height: 12),
              const Text('2. Pulsa Exportar datos de la Cronología.'),
              const SizedBox(height: 12),
              Text(
                android
                    ? '3. Comparte el archivo JSON con Tripply. El análisis de tus fotos comenzará automáticamente.'
                    : '3. Guarda el archivo en Archivos e impórtalo desde Tripply.',
              ),
              const SizedBox(height: 16),
              const Text('Tus datos se procesan y guardan en tu dispositivo.'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(android ? 'Cerrar' : 'Entendido'),
          ),
          if (android)
            FilledButton.icon(
              onPressed: () => Navigator.pop(context, true),
              icon: const Icon(Icons.settings_outlined),
              label: const Text('Abrir ajustes de Google'),
            ),
        ],
      ),
    );
    if (!mounted || openSettings != true) return;
    try {
      if (await _shareChannel.invokeMethod<bool>('openTimelineSettings') ==
          true) {
        return;
      }
    } on PlatformException {
      // The manual instructions remain available on unsupported devices.
    } on MissingPluginException {
      // The settings channel is available on Android.
    }
    if (mounted) {
      _message(
        'Abre Ajustes → Ubicación → Servicios de ubicación → Cronología.',
      );
    }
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
        timeline: _timeline,
        onProgress: (progress) {
          if (mounted) setState(() => _progress = progress);
        },
      );
      if (!mounted) return;
      final importedIds = _trips.expand((trip) => trip.allPhotoIds).toSet();
      final savedTripIds = _trips.map((trip) => trip.id).toSet();
      final existingTimelineIds = _trips
          .expand(
            (trip) =>
                timelinePhotosForTrip(trip, _trips, result.timelineMatches),
          )
          .map((photo) => photo.id)
          .toSet();
      setState(() {
        _scanResult = result;
        if (_wrappedYear < _earliestYear) {
          _wrappedYear = DateTime.now().year;
          _yearChosen = false;
        }
        _suggestions = result.trips
            .where(
              (trip) =>
                  !savedTripIds.contains(trip.id) &&
                  !trip.allPhotoIds.any(importedIds.contains) &&
                  !(trip.timelinePhotoCount > 0 &&
                      trip.allPhotoIds.every(existingTimelineIds.contains)),
            )
            .toList();
        _revealSuggestions = _suggestions.isNotEmpty;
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

  List<ConfirmedPhoto> _timelineFor(Trip trip) =>
      timelinePhotosForTrip(trip, _trips, _scanResult?.timelineMatches ?? []);

  Future<void> _reviewTimelineSuggestion(Trip trip) async {
    final photos = trip.confirmedPhotos
        .where((photo) => photo.source == ConfirmedPhotoSource.timeline)
        .toList();
    final chosen = await Navigator.of(context).push<List<ConfirmedPhoto>>(
      MaterialPageRoute(
        builder: (context) => TimelineReviewPage(
          destination: trip.destination,
          photos: photos,
          allowEmpty: trip.photoIds.isNotEmpty,
        ),
      ),
    );
    if (!mounted || chosen == null) return;
    final revised = reviseTimelineSuggestion(
      trip,
      chosen,
      _scanResult?.geotaggedRecords ?? [],
    );
    if (revised != null) await _edit(trip: revised, suggestion: true);
  }

  Future<void> _reviewTimelineSaved(Trip trip) async {
    final chosen = await Navigator.of(context).push<List<ConfirmedPhoto>>(
      MaterialPageRoute(
        builder: (context) => TimelineReviewPage(
          destination: trip.destination,
          photos: _timelineFor(trip),
        ),
      ),
    );
    if (!mounted || chosen == null || chosen.isEmpty) return;
    final stops = [...trip.stops];
    if (stops.isEmpty) {
      for (final photo in chosen) {
        if (stops.isEmpty || stops.last.distanceTo(photo.location) > 30) {
          stops.add(photo.location);
        }
      }
    }
    final updated = trip.withConfirmedPhotos([
      ...trip.confirmedPhotos,
      ...chosen,
    ], updatedStops: stops);
    if (await _saveTrips(
          _trips.map((item) => item.id == trip.id ? updated : item).toList(),
        ) &&
        mounted) {
      final ids = chosen.map((photo) => photo.id).toSet();
      setState(
        () => _suggestions.removeWhere(
          (item) => item.allPhotoIds.any(ids.contains),
        ),
      );
      _message('${chosen.length} fotos asociadas mediante Cronología.');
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
    if (result.hasMediaLocationAccess == false &&
        result.timelineMatches.isEmpty) {
      return 'La galería está accesible, pero Android ha denegado la ubicación original de las fotos. Permite el acceso a esa información en Ajustes y vuelve a analizar.$limited';
    }
    if (result.totalPhotos == 0) return 'No hay fotos accesibles.$limited';
    if (result.geotaggedPhotos == 0 &&
        result.timelineMatches.isEmpty &&
        result.trips.isEmpty) {
      if (result.hasMediaLocationAccess == true) {
        return 'Se han revisado ${result.totalPhotos} fotos con el permiso de ubicación concedido. No se encontraron coordenadas GPS válidas junto a una fecha de captura. Puedes revisar los álbumes o añadir tus viajes manualmente.$limited';
      }
      return 'No se encontraron fotos con fecha y ubicación GPS. Comprueba los permisos de ubicación de las fotos o añade los viajes manualmente.$limited';
    }
    final timelineSummary = result.timelineMatches.isEmpty
        ? ''
        : ' ${result.timelineMatches.length} ubicaciones estimadas mediante Cronología.';
    final summary =
        '${result.geotaggedPhotos} de ${result.totalPhotos} fotos con GPS.$timelineSummary';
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
    if (_sharedTimelinePending && !_busy) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _receiveSharedTimeline(),
      );
    }
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final saved =
        _trips.where((trip) => trip.occursInYear(_wrappedYear)).toList()
          ..sort((a, b) => b.startDate.compareTo(a.startDate));
    final suggestions = _yearSuggestions;
    final photoCount = saved.expand((trip) => trip.allPhotoIds).toSet().length;
    if (_revealSuggestions && suggestions.isNotEmpty) {
      _revealSuggestions = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final targetContext = _suggestionsKey.currentContext;
        if (targetContext == null) return;
        Scrollable.ensureVisible(
          targetContext,
          alignment: 0.04,
          duration: const Duration(milliseconds: 480),
          curve: Curves.easeOutCubic,
        );
      });
    }

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                gradient: TripplyPalette.heroGradient,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: TripplyPalette.orange.withValues(alpha: .32),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: const Icon(
                Icons.travel_explore_rounded,
                color: Colors.white,
                size: 21,
              ),
            ),
            const SizedBox(width: 10),
            const Text('Tripply'),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton.icon(
              onPressed: _openWrappeds,
              icon: const Icon(Icons.bookmarks_outlined, size: 19),
              label: const Text('Mis Wrappeds'),
              style: TextButton.styleFrom(
                foregroundColor: colors.onPrimaryContainer,
                backgroundColor: colors.primaryContainer,
                side: BorderSide(color: colors.primary.withValues(alpha: .2)),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                minimumSize: const Size(0, 40),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              scrollCacheExtent: const ScrollCacheExtent.pixels(800),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 36),
              children: [
                TripplyReveal(
                  key: const ValueKey('home-hero'),
                  child: _HeroCard(
                    wrappedYear: _wrappedYear,
                    savedCount: saved.length,
                    photoCount: photoCount,
                    busy: _busy,
                    onGenerate: saved.isEmpty ? null : _generateWrapped,
                    onChooseYear: _chooseYear,
                  ),
                ),
                const SizedBox(height: 18),
                TripplyReveal(
                  key: const ValueKey('home-detect'),
                  delay: const Duration(milliseconds: 70),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 46,
                                height: 46,
                                decoration: BoxDecoration(
                                  color: colors.primaryContainer,
                                  borderRadius: BorderRadius.circular(15),
                                ),
                                child: Icon(
                                  Icons.photo_library_rounded,
                                  color: colors.onPrimaryContainer,
                                  size: 23,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Detectar viajes',
                                      style: theme.textTheme.titleLarge,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'A partir de tu galería',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                            fontWeight: FontWeight.w500,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Tus fotos y viajes se procesan y guardan en tu dispositivo, sin servidores de Tripply. El geocodificador del sistema puede consultar nombres o coordenadas en Internet.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              height: 1.45,
                            ),
                          ),
                          const SizedBox(height: 14),
                          FilledButton.icon(
                            onPressed: _busy ? null : _scan,
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(48),
                            ),
                            icon: const Icon(Icons.photo_library_rounded),
                            label: Text(
                              _scanResult == null
                                  ? 'Acceder a la galería'
                                  : 'Volver a analizar',
                            ),
                          ),
                          AnimatedSize(
                            duration: const Duration(milliseconds: 240),
                            curve: Curves.easeOutCubic,
                            alignment: Alignment.topCenter,
                            child: _scanning
                                ? Padding(
                                    padding: const EdgeInsets.only(top: 16),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                          child: LinearProgressIndicator(
                                            value: _progress.value,
                                            minHeight: 6,
                                            semanticsLabel:
                                                'Progreso del análisis',
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                _progress.message,
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                      color: colors
                                                          .onSurfaceVariant,
                                                    ),
                                              ),
                                            ),
                                            Text(
                                              '${(_progress.value * 100).round()} %',
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w700,
                                                    color:
                                                        colors.onSurfaceVariant,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  )
                                : _scanResult != null
                                ? Padding(
                                    padding: const EdgeInsets.only(top: 14),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: colors.surfaceContainerLow,
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                          ),
                                          child: Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Icon(
                                                Icons.info_outline_rounded,
                                                size: 17,
                                                color: colors.onSurfaceVariant,
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  _scanSummary(_scanResult!),
                                                  style: theme
                                                      .textTheme
                                                      .bodySmall
                                                      ?.copyWith(
                                                        color: colors
                                                            .onSurfaceVariant,
                                                        height: 1.4,
                                                      ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (_scanResult!.access !=
                                                GalleryAccess.full ||
                                            _scanResult!
                                                    .hasMediaLocationAccess ==
                                                false ||
                                            (_scanResult!
                                                        .hasMediaLocationAccess ==
                                                    null &&
                                                _scanResult!.geotaggedPhotos ==
                                                    0))
                                          TextButton(
                                            onPressed: _busy
                                                ? null
                                                : () async {
                                                    try {
                                                      await _gallery
                                                          .openSettings();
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
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TripplyReveal(
                  key: const ValueKey('home-manual'),
                  delay: const Duration(milliseconds: 120),
                  child: FilledButton.tonalIcon(
                    onPressed: _busy ? null : () => _edit(),
                    style: FilledButton.styleFrom(
                      backgroundColor: colors.primaryContainer,
                      foregroundColor: colors.onPrimaryContainer,
                      minimumSize: const Size.fromHeight(50),
                      side: BorderSide(
                        color: colors.primary.withValues(alpha: .18),
                      ),
                    ),
                    icon: const Icon(Icons.add_location_alt_outlined, size: 20),
                    label: const Text('Añadir viaje manualmente'),
                  ),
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
                  TripplyReveal(
                    key: const ValueKey('home-suggestions-header'),
                    delay: const Duration(milliseconds: 150),
                    child: Padding(
                      key: _suggestionsKey,
                      padding: EdgeInsets.zero,
                      child: _SectionHeader(
                        icon: Icons.auto_awesome_rounded,
                        title: 'Viajes detectados (${suggestions.length})',
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, trip) in suggestions.indexed)
                          TripplyReveal(
                            key: ValueKey('home-suggestion-${trip.id}'),
                            delay: Duration(
                              milliseconds: 170 + (i.clamp(0, 5) * 45),
                            ),
                            child: _TripCard(
                              trip: trip,
                              actions: [
                                if (_whatsappFor(trip).isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: Text(
                                      '${_whatsappFor(trip).length} fotos de WhatsApp para revisar al guardar',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                                TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () => setState(
                                          () => _suggestions.remove(trip),
                                        ),
                                  child: const Text('Descartar'),
                                ),
                                if (trip.timelinePhotoCount == 0)
                                  TextButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _edit(
                                            trip: trip,
                                            suggestion: true,
                                          ),
                                    child: const Text('Editar'),
                                  ),
                                FilledButton.tonal(
                                  onPressed: _busy
                                      ? null
                                      : () => trip.timelinePhotoCount > 0
                                            ? _reviewTimelineSuggestion(trip)
                                            : trip.albumName != null
                                            ? _edit(
                                                trip: trip,
                                                suggestion: true,
                                              )
                                            : _import([trip]),
                                  child: Text(
                                    trip.timelinePhotoCount > 0
                                        ? 'Revisar Cronología'
                                        : trip.albumName != null
                                        ? 'Revisar álbum'
                                        : 'Guardar',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (suggestions.any((trip) => trip.albumName == null))
                          TripplyReveal(
                            delay: const Duration(milliseconds: 260),
                            child: OutlinedButton.icon(
                              onPressed: _busy
                                  ? null
                                  : () => _import(
                                      suggestions
                                          .where(
                                            (trip) =>
                                                trip.albumName == null &&
                                                trip.timelinePhotoCount == 0,
                                          )
                                          .toList(),
                                    ),
                              icon: const Icon(
                                Icons.done_all_rounded,
                                size: 19,
                              ),
                              label: const Text('Guardar todos los detectados'),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 28),
                TripplyReveal(
                  key: const ValueKey('home-saved-header'),
                  delay: const Duration(milliseconds: 140),
                  child: _SectionHeader(
                    icon: Icons.luggage_rounded,
                    title: 'Mis viajes (${saved.length})',
                  ),
                ),
                const SizedBox(height: 12),
                AnimatedSize(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!_loading && !_loadFailed && saved.isEmpty)
                        TripplyReveal(
                          key: const ValueKey('home-saved-empty'),
                          delay: const Duration(milliseconds: 180),
                          child: Container(
                            padding: const EdgeInsets.all(22),
                            decoration: BoxDecoration(
                              color: colors.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(color: colors.outlineVariant),
                            ),
                            child: Column(
                              children: [
                                Container(
                                  width: 48,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    color: colors.primaryContainer,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.luggage_outlined,
                                    color: colors.onPrimaryContainer,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'Tus viajes guardados aparecerán aquí.',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      for (final (i, trip) in saved.indexed)
                        TripplyReveal(
                          key: ValueKey('home-trip-${trip.id}'),
                          delay: Duration(
                            milliseconds: 120 + (i.clamp(0, 5) * 50),
                          ),
                          child: _TripCard(
                            trip: trip,
                            actions: [
                              if (_timelineFor(trip).isNotEmpty)
                                TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _reviewTimelineSaved(trip),
                                  child: Text(
                                    'Revisar Cronología (${_timelineFor(trip).length})',
                                  ),
                                ),
                              if (_albumUpdate(trip) case final Trip updated)
                                TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _reviewAlbum(trip, updated),
                                  child: const Text('Revisar álbum'),
                                ),
                              if (_whatsappFor(trip).isNotEmpty)
                                TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _reviewWhatsApp(trip),
                                  child: Text(
                                    'Revisar WhatsApp (${_whatsappFor(trip).length})',
                                  ),
                                ),
                              IconButton(
                                onPressed: _busy
                                    ? null
                                    : () => _edit(trip: trip),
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
                        ),
                    ],
                  ),
                ),
                if (_saving)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: const LinearProgressIndicator(minHeight: 6),
                    ),
                  ),
                const SizedBox(height: 28),
                TripplyReveal(
                  key: const ValueKey('home-timeline'),
                  delay: const Duration(milliseconds: 200),
                  child: _buildTimelineCard(context, theme, colors),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTimelineCard(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: colors.secondaryContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.history_rounded,
                    color: colors.onSecondaryContainer,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Cronología de Google Maps',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (_timeline != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: colors.tertiary.withValues(alpha: .14),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: colors.tertiary.withValues(alpha: .32),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.check_circle_rounded,
                          size: 12,
                          color: colors.tertiary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Activa',
                          style: TextStyle(
                            color: colors.tertiary,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              _timeline == null
                  ? 'Comparte tu Cronología con Tripply para analizar automáticamente las fotos sin GPS. El archivo se procesa y conserva en el dispositivo.'
                  : 'Cronología local: ${MaterialLocalizations.of(context).formatCompactDate(_timeline!.firstDate.toLocal())} – ${MaterialLocalizations.of(context).formatCompactDate(_timeline!.lastDate.toLocal())}.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.45,
              ),
            ),
            if (_timelineLoadFailed)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'No se pudo cargar la copia local. Puedes importar el archivo de nuevo.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.error,
                  ),
                ),
              ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _busy ? null : _importTimeline,
              style: OutlinedButton.styleFrom(
                foregroundColor: colors.primary,
                side: BorderSide(color: colors.primary.withValues(alpha: .34)),
              ),
              icon: _importingTimeline
                  ? SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.primary,
                      ),
                    )
                  : const Icon(Icons.file_upload_outlined),
              label: Text(
                _importingTimeline
                    ? 'Procesando Cronología…'
                    : _timeline == null
                    ? 'Importar Cronología'
                    : 'Cambiar Cronología',
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              children: [
                TextButton(
                  onPressed: _timelineHelp,
                  child: const Text('Cómo exportar'),
                ),
                if (_timeline != null)
                  TextButton(
                    onPressed: _busy ? null : _removeTimeline,
                    style: TextButton.styleFrom(foregroundColor: colors.error),
                    child: const Text('Quitar Cronología'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.wrappedYear,
    required this.savedCount,
    required this.photoCount,
    required this.busy,
    required this.onGenerate,
    required this.onChooseYear,
  });

  final int wrappedYear;
  final int savedCount;
  final int photoCount;
  final bool busy;
  final VoidCallback? onGenerate;
  final VoidCallback onChooseYear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isCurrentYear = wrappedYear == DateTime.now().year;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: TripplyPalette.heroGradient,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: TripplyPalette.sunset.withValues(alpha: .28),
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
              width: 180,
              height: 180,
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
              width: 160,
              height: 160,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: .08),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .18),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: .28),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.calendar_today_rounded,
                        color: Colors.white,
                        size: 14,
                      ),
                      const SizedBox(width: 6),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 260),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, animation) => FadeTransition(
                          opacity: animation,
                          child: ScaleTransition(
                            scale: Tween(
                              begin: .92,
                              end: 1.0,
                            ).animate(animation),
                            child: child,
                          ),
                        ),
                        child: Text(
                          'Wrapped $wrappedYear',
                          key: ValueKey(wrappedYear),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            letterSpacing: .1,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Tus recuerdos de viaje',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Encuentra los viajes de tus fotos o añade los que recuerdes.',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: Colors.white.withValues(alpha: .88),
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilledButton.icon(
                      onPressed: busy ? null : onGenerate,
                      icon: const Icon(Icons.auto_awesome_rounded, size: 19),
                      label: const Text('Generar Wrapped'),
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: TripplyPalette.deepEmber,
                        disabledBackgroundColor: Colors.white.withValues(
                          alpha: .35,
                        ),
                        disabledForegroundColor: Colors.white.withValues(
                          alpha: .8,
                        ),
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: busy ? null : onChooseYear,
                      icon: const Icon(Icons.edit_calendar_outlined, size: 19),
                      label: const Text('Cambiar año'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        disabledForegroundColor: Colors.white54,
                        backgroundColor: Colors.white.withValues(alpha: .14),
                        side: BorderSide(
                          color: Colors.white.withValues(alpha: .35),
                        ),
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _HeroStatPill(
                      icon: Icons.today_rounded,
                      label: isCurrentYear ? 'Año actual' : 'Año seleccionado',
                    ),
                    _HeroStatPill(
                      icon: Icons.luggage_rounded,
                      label:
                          '$savedCount ${savedCount == 1 ? 'viaje confirmado' : 'viajes confirmados'}',
                    ),
                    _HeroStatPill(
                      icon: Icons.photo_library_rounded,
                      label:
                          '$photoCount ${photoCount == 1 ? 'foto' : 'fotos'}',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroStatPill extends StatelessWidget {
  const _HeroStatPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white.withValues(alpha: .9), size: 13),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: .94),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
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

class _TripCard extends StatelessWidget {
  const _TripCard({required this.trip, required this.actions});

  final Trip trip;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final localizations = MaterialLocalizations.of(context);
    final date = localizations.formatCompactDate(trip.startDate);
    final end = localizations.formatCompactDate(trip.endDate);
    final dates = date == end ? date : '$date – $end';
    final source = [
      if (trip.source == TripSource.manual) 'Viaje manual',
      if (trip.source == TripSource.gallery || trip.allPhotoIds.isNotEmpty)
        '${trip.allPhotoIds.length} fotos · ${trip.stops.length} ubicaciones',
      if (trip.albumName != null) 'Álbum: ${trip.albumName}',
      if (trip.whatsappPhotoCount > 0)
        '${trip.whatsappPhotoCount} de WhatsApp confirmadas',
      if (trip.timelinePhotoCount > 0)
        '${trip.timelinePhotoCount} ubicaciones estimadas mediante Cronología',
    ].join('\n');
    final isGallery = trip.source == TripSource.gallery;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Icon(
                    isGallery
                        ? Icons.photo_camera_rounded
                        : Icons.location_on_rounded,
                    color: colors.onPrimaryContainer,
                    size: 23,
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
                      const SizedBox(height: 3),
                      Text(
                        '${trip.origin.isEmpty ? '' : 'Desde ${trip.origin}\n'}$source',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (trip.allPhotoIds.isNotEmpty) ...[
              const SizedBox(height: 14),
              TripPhotoSummary(photoIds: trip.allPhotoIds),
              const SizedBox(height: 10),
            ],
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 4,
                runSpacing: 4,
                children: actions,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
