import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/services.dart';

import '../ads/ad_banner.dart';
import '../ads/ad_information.dart';
import '../ads/admob_service.dart';
import '../app_version.dart';
import '../legal/legal_page.dart';
import 'detection_settings.dart';
import 'detection_settings_sheet.dart';
import 'gallery_service.dart';
import 'trip.dart';
import 'trip_form.dart';
import 'trip_route_cleaner.dart';
import 'trip_quick_edit_sheet.dart';
import 'trip_photos_screen.dart';
import 'trip_store.dart';
import 'whatsapp_correlation.dart';
import 'whatsapp_review.dart';
import 'wrapped_year_picker.dart';
import '../theme/tripply_empty_state.dart';
import '../theme/tripply_motion.dart';
import '../theme/tripply_theme.dart';
import '../wrapped/travel_wrapped.dart';
import '../wrapped/video/wrapped_video_options_store.dart';
import '../wrapped/video/wrapped_video_preferences.dart';
import '../wrapped/wrapped_detail_page.dart';
import '../wrapped/wrapped_library_page.dart';
import '../wrapped/wrapped_setup_page.dart';
import '../wrapped/wrapped_store.dart';
import 'home/gallery_scan_card.dart';
import 'home/home_hero_card.dart';
import 'home/home_scan_status.dart';
import 'home/home_section_header.dart';
import 'home/home_timeline_card.dart';
import 'home/home_trip_card.dart';
import '../timeline/timeline_history.dart';
import '../timeline/timeline_store.dart';
import '../timeline/timeline_photo_association.dart';
import '../timeline/timeline_review_page.dart';
import '../l10n/tripply_strings.dart';

class TripHomePage extends StatefulWidget {
  const TripHomePage({
    super.key,
    this.store,
    this.gallery,
    this.wrappedStore,
    this.timelineStore,
    this.videoPreferencesStore,
    this.videoOptionsStore,
  });

  final TripStore? store;
  final GalleryService? gallery;
  final WrappedStore? wrappedStore;
  final TimelineStore? timelineStore;
  final WrappedVideoPreferencesStore? videoPreferencesStore;
  final WrappedVideoOptionsStore? videoOptionsStore;

  @override
  State<TripHomePage> createState() => _TripHomePageState();
}

class _TripHomePageState extends State<TripHomePage> {
  static const _shareChannel = MethodChannel('tripply/timeline_share');
  late final _store = widget.store ?? TripStore();
  late final _gallery = widget.gallery ?? GalleryService();
  late final _wrappedStore = widget.wrappedStore ?? WrappedStore();
  late final _timelineStore = widget.timelineStore ?? TimelineStore();
  late final _videoPreferencesStore =
      widget.videoPreferencesStore ?? WrappedVideoPreferencesStore();
  late final _videoOptionsStore =
      widget.videoOptionsStore ?? WrappedVideoOptionsStore();
  final _detectionSettingsStore = DetectionSettingsStore();
  DetectionSettings _detectionSettings = const DetectionSettings();
  WrappedVideoPreferences _videoPreferences = const WrappedVideoPreferences();
  Future<void>? _videoPreferencesLoad;
  bool _videoFlowOpen = false;
  bool _cancelRequested = false;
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

  Future<void> _loadVideoPreferences() async {
    try {
      final loaded = await _videoPreferencesStore.load();
      if (!mounted) return;
      setState(() => _videoPreferences = loaded);
    } catch (_) {
      // Preferences are best-effort; defaults ask for a style every time.
    }
  }

  Future<void> _generateWrapped() async {
    if (_busy || _videoFlowOpen) return;
    final yearTrips =
        _trips.where((trip) => trip.occursInYear(_wrappedYear)).toList()
          ..sort((first, second) {
            final byStart = first.startDate.compareTo(second.startDate);
            return byStart != 0 ? byStart : first.id.compareTo(second.id);
          });
    if (yearTrips.isEmpty) return;
    _videoFlowOpen = true;
    try {
      await _videoPreferencesLoad;
      if (!mounted) return;
      final loadedPreferences = await _videoPreferencesStore.load();
      if (!mounted) return;
      if (loadedPreferences != _videoPreferences) {
        setState(() => _videoPreferences = loadedPreferences);
      }
      final selection = await Navigator.of(context).push<WrappedSetupSelection>(
        MaterialPageRoute(
          builder: (context) => WrappedSetupPage(
            year: _wrappedYear,
            trips: yearTrips,
            timeline: _timeline,
            defaultStyleId: loadedPreferences.defaultStyleId,
            showStyle: loadedPreferences.askStyleOnGenerate,
          ),
        ),
      );
      if (!mounted || selection == null) return;
      if (selection.remember) {
        final next = loadedPreferences
            .withDefaultStyle(selection.styleId)
            .withAskStyleOnGenerate(false);
        setState(() => _videoPreferences = next);
        unawaited(_videoPreferencesStore.save(next));
      }
      final wrapped = await _withPhotoPositions(selection.wrapped);
      if (!mounted) return;
      final storedOptions = await _videoOptionsStore.load(wrapped.id);
      final options = storedOptions
          .withStyle(selection.styleId)
          .withProfile(selection.profile);
      await _videoOptionsStore.save(wrapped.id, options);
      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => WrappedDetailPage(
            wrapped: wrapped,
            store: _wrappedStore,
            videoOptionsStore: _videoOptionsStore,
          ),
        ),
      );
    } finally {
      _videoFlowOpen = false;
    }
  }

  Future<TravelWrapped> _withPhotoPositions(TravelWrapped wrapped) async {
    final known = {
      for (final record in _scanResult?.geotaggedRecords ?? [])
        if (record.isTrustedCamera) record.id: record.position,
    };
    final trips = <Trip>[];
    for (final route in buildTripRoutes(wrapped)) {
      final trip = route.trip;
      if (route.path.stopIndices.length <= 2 && trip.stops.length <= 1) {
        trips.add(trip);
        continue;
      }
      final positions = {
        for (final photo in trip.photoPositions) photo.id: photo,
      };
      final confirmed = trip.confirmedPhotos.map((photo) => photo.id).toSet();
      final missing = <String>[];
      for (final id in trip.allPhotoIds) {
        if (confirmed.contains(id) || positions.containsKey(id)) continue;
        final position = known[id];
        if (position == null) {
          missing.add(id);
        } else {
          positions[id] = position;
        }
      }
      for (final photo in await recoverPhotoPositions(missing)) {
        positions[photo.id] = photo;
      }
      trips.add(trip.withDetails(photoPositions: positions.values.toList()));
    }
    return TravelWrapped(
      id: wrapped.id,
      year: wrapped.year,
      createdAt: wrapped.createdAt,
      trips: trips,
      recordedPaths: wrapped.recordedPaths,
      routedLegs: wrapped.routedLegs,
      hasNetworkRoutes: wrapped.hasNetworkRoutes,
      legTransports: wrapped.legTransports,
    );
  }

  Future<void> _openWrappeds() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => WrappedLibraryPage(
          store: _wrappedStore,
          preferencesStore: _videoPreferencesStore,
          videoOptionsStore: _videoOptionsStore,
        ),
      ),
    );
    if (!mounted) return;
    _videoPreferencesLoad = _loadVideoPreferences();
    await _videoPreferencesLoad;
  }

  Future<void> _openLegal() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const LegalPage()));
  }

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
    _loadDetectionSettings();
    _videoPreferencesLoad = _loadVideoPreferences();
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
      _message(tr('Cronología importada.'));
    } on MissingPluginException {
      // The share channel is Android-only and is absent in widget tests.
    } on FormatException catch (error) {
      if (mounted) _message(error.message);
    } catch (_) {
      if (mounted) {
        _message(
          tr(
            'No se pudo importar la Cronología. Comprueba que el archivo sea válido.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _importingTimeline = false);
    }
    if (changed && mounted) await _confirmGalleryScan();
  }

  Future<void> _removeTimeline() async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('¿Quitar la Cronología?')),
        content: Text(
          tr(
            'Se eliminará la copia local del historial importado. Los viajes y Wrappeds que ya confirmaste seguirán disponibles.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Cancelar')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('Quitar')),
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
      if (mounted) _message(tr('No se pudo quitar la Cronología.'));
    } finally {
      if (mounted) setState(() => _importingTimeline = false);
    }
  }

  Future<void> _timelineHelp() async {
    final android = defaultTargetPlatform == TargetPlatform.android;
    final openSettings = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Descarga tu Cronología')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr(
                  'Descarga tu historial de Google Maps para localizar las fotos que no tienen GPS.',
                ),
              ),
              const SizedBox(height: 16),
              Text(
                android
                    ? tr(
                        '1. Abre los ajustes de Google. Si es necesario, entra en Ubicación → Servicios de ubicación → Cronología.',
                      )
                    : tr(
                        '1. Abre Google Maps → perfil → Ajustes → Ubicación y privacidad.',
                      ),
              ),
              const SizedBox(height: 12),
              Text(tr('2. Pulsa Exportar datos de la Cronología.')),
              const SizedBox(height: 12),
              Text(
                android
                    ? tr(
                        '3. Comparte el archivo con Tripply. El análisis de tus fotos comenzará automáticamente.',
                      )
                    : tr(
                        '3. Guarda el archivo en Archivos e impórtalo desde Tripply.',
                      ),
              ),
              const SizedBox(height: 16),
              Text(tr('Tus datos se procesan y guardan en tu dispositivo.')),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(android ? tr('Cerrar') : tr('Entendido')),
          ),
          if (android)
            FilledButton.icon(
              onPressed: () => Navigator.pop(context, true),
              icon: const Icon(Icons.settings_outlined),
              label: Text(tr('Abrir ajustes de Google')),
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
        tr('Abre Ajustes → Ubicación → Servicios de ubicación → Cronología.'),
      );
    }
  }

  Future<void> _loadDetectionSettings() async {
    final settings = await _detectionSettingsStore.load();
    if (!mounted) return;
    setState(() => _detectionSettings = settings);
    _gallery.configureDetection(settings);
  }

  Future<void> _persistDetectionSettings(DetectionSettings next) async {
    if (mounted) setState(() => _detectionSettings = next);
    _gallery.configureDetection(next);
    await _detectionSettingsStore.save(next);
  }

  Future<void> _openDetectionSettings() async {
    if (_busy) return;
    final result = await showModalBottomSheet<DetectionSettings>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => DetectionSettingsSheet(
        initial: _detectionSettings,
        detectedHome: _scanResult?.homePoint,
        detectedHomeLabel: _scanResult?.homeLabel,
      ),
    );
    if (!mounted || result == null) return;
    await _persistDetectionSettings(result);
    if (!mounted) return;
    if (_scanResult != null && _scanResult!.access != GalleryAccess.denied) {
      await _confirmGalleryScan();
    } else {
      _message(tr('Ubicación habitual guardada.'));
    }
  }

  void _cancelScan() {
    if (!_scanning || _cancelRequested) return;
    setState(() => _cancelRequested = true);
    _gallery.cancelScan();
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

  // Imports and settings changes can start a scan without a tap on the
  // gallery card. Show the same disclosure before requesting access.
  Future<void> _confirmGalleryScan() async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Detectar viajes')),
        content: Text(galleryPrivacyNotice),
        scrollable: true,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Cancelar')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('Analizar fotos')),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) await _scan();
  }

  Future<void> _scan() async {
    if (_busy) return;
    _gallery.configureDetection(_detectionSettings);
    _cancelRequested = false;
    setState(() {
      _scanning = true;
      _progress = GalleryProgress(tr('Solicitando acceso a la galería.'), 0);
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
      final candidates = result.trips
          .where(
            (trip) =>
                !savedTripIds.contains(trip.id) &&
                !trip.allPhotoIds.any(importedIds.contains) &&
                !(trip.timelinePhotoCount > 0 &&
                    trip.allPhotoIds.every(existingTimelineIds.contains)) &&
                !_detectionSettings.isRejected(trip),
          )
          .toList();
      final autoSave = candidates
          .where((trip) => trip.confidence == TripConfidence.high)
          .toList();
      final pending = candidates
          .where((trip) => trip.confidence != TripConfidence.high)
          .toList();
      var savedTrips = _trips;
      var autoSaved = 0;
      if (autoSave.isNotEmpty) {
        final next = [..._trips, ...autoSave];
        try {
          await _store.save(next);
          savedTrips = next;
          autoSaved = autoSave.length;
        } catch (_) {
          pending.addAll(autoSave);
        }
      }
      if (!mounted) return;
      setState(() {
        _scanResult = result;
        if (_wrappedYear < _earliestYear) {
          _wrappedYear = DateTime.now().year;
          _yearChosen = false;
        }
        _trips = savedTrips;
        _suggestions = pending;
        _revealSuggestions = pending.isNotEmpty;
      });
      if (result.access != GalleryAccess.denied && !_yearChosen) {
        await _chooseYear();
      }
      if (autoSaved > 0 && mounted) {
        _message(
          autoSaved == 1
              ? tr('1 viaje con confianza alta se ha guardado automáticamente.')
              : tr(
                  '{0} viajes con confianza alta se han guardado automáticamente.',
                  [autoSaved],
                ),
        );
      }
    } on GalleryScanCancelled {
      if (mounted) _message(tr('Análisis cancelado.'));
    } catch (_) {
      if (mounted) {
        _message(
          tr(
            'No se pudo analizar la galería. Puedes reintentarlo o añadir un viaje manualmente.',
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _scanning = false;
          _cancelRequested = false;
        });
      }
    }
  }

  Future<void> _acceptSuggestion(Trip trip) async {
    if (_busy) return;
    final nextSettings = _detectionSettings.accept(trip);
    setState(() => _suggestions.removeWhere((item) => item.id == trip.id));
    if (await _saveTrips([..._trips, trip]) && mounted) {
      await _persistDetectionSettings(nextSettings);
      if (mounted) _message(tr('Viaje guardado.'));
    }
  }

  Future<void> _acceptAndReviewWhatsApp(Trip trip) async {
    if (_busy) return;
    final photos = _whatsappFor(trip);
    if (photos.isEmpty) {
      await _acceptSuggestion(trip);
      return;
    }
    final result = await Navigator.of(context).push<List<ConfirmedPhoto>>(
      MaterialPageRoute(
        builder: (context) => WhatsAppReview(
          trip: trip,
          photos: photos,
          records: _scanResult?.geotaggedRecords ?? [],
        ),
      ),
    );
    if (!mounted || result == null) return;
    final updated = result.isEmpty
        ? trip
        : trip.withConfirmedPhotos([...trip.confirmedPhotos, ...result]);
    setState(() => _suggestions.removeWhere((item) => item.id == trip.id));
    if (await _saveTrips([..._trips, updated]) && mounted) {
      await _persistDetectionSettings(_detectionSettings.accept(trip));
      if (mounted) _message(tr('Viaje guardado.'));
    }
  }

  Future<void> _rejectSuggestion(Trip trip) async {
    if (_busy) return;
    final nextSettings = _detectionSettings.reject(trip);
    setState(() => _suggestions.removeWhere((item) => item.id == trip.id));
    await _persistDetectionSettings(nextSettings);
    if (mounted) _message(tr('No se volverá a proponer este viaje.'));
  }

  Future<void> _quickEditTrip(Trip trip, {bool suggestion = false}) async {
    if (_busy) return;
    final result = await showTripQuickEditSheet(context, trip: trip);
    if (!mounted || result == null) return;
    if (result.delete) {
      if (suggestion) {
        await _rejectSuggestion(trip);
      } else if (await _saveTrips(
            _trips.where((item) => item.id != trip.id).toList(),
          ) &&
          mounted) {
        _message(tr('Viaje eliminado.'));
      }
      return;
    }
    final updated = result.trip!;
    final nextSettings = _detectionSettings.accept(trip).accept(updated);
    if (suggestion) {
      setState(() => _suggestions.removeWhere((item) => item.id == trip.id));
      if (await _saveTrips([..._trips, updated]) && mounted) {
        await _persistDetectionSettings(nextSettings);
        if (mounted) _message(tr('Viaje guardado.'));
      }
    } else if (await _saveTrips([
          for (final item in _trips) item.id == updated.id ? updated : item,
        ]) &&
        mounted) {
      await _persistDetectionSettings(nextSettings);
      if (mounted) _message(tr('Viaje corregido.'));
    }
  }

  String _questionDates(Trip trip) {
    const months = [
      'enero',
      'febrero',
      'marzo',
      'abril',
      'mayo',
      'junio',
      'julio',
      'agosto',
      'septiembre',
      'octubre',
      'noviembre',
      'diciembre',
    ];
    final start = trip.startDate;
    final end = trip.endDate;
    if (start.year == end.year &&
        start.month == end.month &&
        start.day == end.day) {
      return tr('el {0} de {1}', [start.day, tr(months[start.month - 1])]);
    }
    if (start.year == end.year && start.month == end.month) {
      return tr('del {0} al {1} de {2}', [
        start.day,
        end.day,
        tr(months[start.month - 1]),
      ]);
    }
    return tr('del {0} de {1} al {2} de {3}', [
      start.day,
      tr(months[start.month - 1]),
      end.day,
      tr(months[end.month - 1]),
    ]);
  }

  Future<void> _reviewTimelineForProposal(Trip trip) async {
    final photos = _timelineFor(trip);
    if (photos.isEmpty) return;
    final chosen = await Navigator.of(context).push<List<ConfirmedPhoto>>(
      MaterialPageRoute(
        builder: (context) => TimelineReviewPage(
          destination: trip.destination,
          photos: photos,
          allowEmpty: true,
        ),
      ),
    );
    if (!mounted || chosen == null || chosen.isEmpty) return;
    final updated = trip.withConfirmedPhotos([
      ...trip.confirmedPhotos,
      ...chosen,
    ]);
    setState(() => _suggestions.removeWhere((item) => item.id == trip.id));
    if (await _saveTrips([..._trips, updated]) && mounted) {
      await _persistDetectionSettings(_detectionSettings.accept(trip));
      if (mounted) {
        _message(tr('{0} fotos añadidas al viaje.', [chosen.length]));
      }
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
        _message(tr('No se pudieron guardar los viajes. Inténtalo de nuevo.'));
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
        _message(tr('Viaje guardado.'));
      }
      return;
    }
    final updated = _trips.where((item) => item.id != result.id).toList()
      ..add(result);
    if (await _saveTrips(updated) && mounted) _message(tr('Viaje guardado.'));
  }

  Future<void> _editPhotos(Trip trip, {bool suggestion = false}) async {
    if (_busy) return;
    final updated = await TripPhotosScreen.push(context, trip);
    if (!mounted || updated == null) return;
    if (suggestion) {
      setState(() {
        final index = _suggestions.indexWhere((item) => item.id == updated.id);
        if (index >= 0) _suggestions[index] = updated;
      });
      return;
    }
    final next = [
      for (final item in _trips) item.id == updated.id ? updated : item,
    ];
    if (await _saveTrips(next) && mounted) _message(tr('Fotos actualizadas.'));
  }

  Future<void> _import(List<Trip> trips) async {
    if (trips.isEmpty) return;
    final ids = trips.map((trip) => trip.id).toSet();
    if (await _saveTrips([..._trips, ...trips]) && mounted) {
      setState(() => _suggestions.removeWhere((trip) => ids.contains(trip.id)));
      _message(
        trips.length == 1
            ? tr('Viaje guardado.')
            : tr('{0} viajes guardados.', [trips.length]),
      );
    }
  }

  Future<void> _delete(Trip trip) async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('¿Eliminar viaje?')),
        content: Text(trip.destination),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Cancelar')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('Eliminar')),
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
      _message(tr('{0} fotos de WhatsApp confirmadas.', [result.length]));
    }
  }

  List<ConfirmedPhoto> _timelineFor(Trip trip) => timelinePhotosForTrip(trip, [
    ..._trips,
    ..._suggestions,
  ], _scanResult?.timelineMatches ?? []);

  Widget _tripBadge(String text, Color background, Color foreground) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: foreground,
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: .2,
          ),
        ),
      );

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
    ], updatedStops: trip.stops.isEmpty ? stops : null);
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
      _message(tr('{0} fotos asociadas mediante Cronología.', [chosen.length]));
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
        title: Text(tr('¿Añadir fotos de {0}?', [updated.albumName])),
        content: Text(
          tr(
            'Se asociarán {0} fotos al viaje {1}. Revisa que el álbum corresponde a este viaje.',
            [
              updated.allPhotoIds.length - saved.allPhotoIds.length,
              saved.destination,
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Cancelar')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('Confirmar álbum')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _saveTrips(
      _trips.map((trip) => trip.id == saved.id ? updated : trip).toList(),
    );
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
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Tripply',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    AppVersionLabel(
                      compact: true,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            key: const ValueKey('home-more-menu'),
            tooltip: tr('Más opciones'),
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (value) {
              if (value == 'detection') {
                if (!_busy) _openDetectionSettings();
              } else if (value == 'legal') {
                _openLegal();
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem<String>(
                value: 'detection',
                enabled: !_busy,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.home_work_outlined),
                  title: Text(tr('Ubicación habitual')),
                ),
              ),
              PopupMenuItem<String>(
                value: 'legal',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.privacy_tip_outlined),
                  title: Text(tr('Legal y privacidad')),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton.icon(
              onPressed: _openWrappeds,
              icon: const Icon(Icons.bookmarks_outlined, size: 19),
              label: Text(tr('Mis Wrappeds')),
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
                  child: HomeHeroCard(
                    wrappedYear: _wrappedYear,
                    savedCount: saved.length,
                    photoCount: photoCount,
                    busy: _busy,
                    onGenerate: saved.isEmpty ? null : _generateWrapped,
                    onChooseYear: _chooseYear,
                  ),
                ),
                const SizedBox(height: 18),
                GalleryScanCard(
                  busy: _busy,
                  scanning: _scanning,
                  progress: _progress,
                  scanResult: _scanResult,
                  status: _scanResult == null
                      ? null
                      : scanResultState(
                          _scanResult!,
                          hasNewSuggestions: _yearSuggestions.isNotEmpty,
                        ),
                  summary: _scanResult == null
                      ? null
                      : scanSummary(
                          _scanResult!,
                          hasNewSuggestions: _yearSuggestions.isNotEmpty,
                          wrappedYear: _wrappedYear,
                        ),
                  onScan: _scan,
                  onCancel: _scanning ? _cancelScan : null,
                  onOpenSettings: () async {
                    try {
                      await _gallery.openSettings();
                    } catch (_) {
                      if (mounted) {
                        _message(
                          tr('Abre los ajustes de Tripply en tu dispositivo.'),
                        );
                      }
                    }
                  },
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
                    label: Text(tr('Añadir viaje manualmente')),
                  ),
                ),
                if (_loadFailed) ...[
                  const SizedBox(height: 16),
                  Text(tr('No se pudieron cargar tus viajes guardados.')),
                  TextButton(onPressed: _load, child: Text(tr('Reintentar'))),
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
                      child: HomeSectionHeader(
                        icon: Icons.auto_awesome_rounded,
                        title: tr('Viajes detectados ({0})', [
                          suggestions.length,
                        ]),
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
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    4,
                                    0,
                                    4,
                                    6,
                                  ),
                                  child: Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      _tripBadge(
                                        tr('Confianza {0}', [
                                          (trip.confidence ??
                                                  TripConfidence.medium)
                                              .label
                                              .toLowerCase(),
                                        ]),
                                        colors.secondaryContainer,
                                        colors.onSecondaryContainer,
                                      ),
                                      if (trip.isDayTrip)
                                        _tripBadge(
                                          tr('Escapada'),
                                          colors.tertiaryContainer,
                                          colors.onTertiaryContainer,
                                        ),
                                      if (trip.isTimelineDerived)
                                        _tripBadge(
                                          tr('Cronología'),
                                          colors.primaryContainer,
                                          colors.onPrimaryContainer,
                                        ),
                                    ],
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    4,
                                    0,
                                    4,
                                    8,
                                  ),
                                  child: Text(
                                    tr('¿Fuiste a {0} {1}?', [
                                      trip.destination,
                                      _questionDates(trip),
                                    ]),
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      height: 1.25,
                                    ),
                                  ),
                                ),
                                HomeTripCard(
                                  trip: trip,
                                  actions: [
                                    if (_timelineFor(trip).isNotEmpty)
                                      TextButton(
                                        onPressed: _busy
                                            ? null
                                            : () => _reviewTimelineForProposal(
                                                trip,
                                              ),
                                        child: Text(
                                          tr('Añadir fotos sugeridas ({0})', [
                                            _timelineFor(trip).length,
                                          ]),
                                        ),
                                      ),
                                    if (_whatsappFor(trip).isNotEmpty)
                                      TextButton(
                                        onPressed: _busy
                                            ? null
                                            : () => _acceptAndReviewWhatsApp(
                                                trip,
                                              ),
                                        child: Text(
                                          'WhatsApp (${_whatsappFor(trip).length})',
                                        ),
                                      ),
                                    IconButton(
                                      onPressed: _busy
                                          ? null
                                          : () => _editPhotos(
                                              trip,
                                              suggestion: true,
                                            ),
                                      tooltip: tr('Elegir fotos y portada'),
                                      icon: const Icon(
                                        Icons.photo_library_outlined,
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: _busy
                                          ? null
                                          : () => _rejectSuggestion(trip),
                                      child: Text(tr('No')),
                                    ),
                                    TextButton(
                                      onPressed: _busy
                                          ? null
                                          : () => _quickEditTrip(
                                              trip,
                                              suggestion: true,
                                            ),
                                      child: Text(tr('Editar')),
                                    ),
                                    FilledButton.tonal(
                                      onPressed: _busy
                                          ? null
                                          : () => _acceptSuggestion(trip),
                                      child: Text(tr('Sí')),
                                    ),
                                  ],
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
                              label: Text(tr('Guardar todos los detectados')),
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
                  child: HomeSectionHeader(
                    icon: Icons.luggage_rounded,
                    title: tr('Mis viajes ({0})', [saved.length]),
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
                          child: TripplyEmptyState(
                            compact: true,
                            icon: Icons.luggage_rounded,
                            title: tr('Aún no tienes viajes guardados'),
                            message: tr(
                              'Detecta viajes a partir de tus fotos o añade uno a mano. Cuando guardes uno aparecerá aquí y podrás crear tu Wrapped.',
                            ),
                          ),
                        ),
                      for (final (i, trip) in saved.indexed)
                        TripplyReveal(
                          key: ValueKey('home-trip-${trip.id}'),
                          delay: Duration(
                            milliseconds: 120 + (i.clamp(0, 5) * 50),
                          ),
                          child: HomeTripCard(
                            trip: trip,
                            actions: [
                              if (_timelineFor(trip).isNotEmpty)
                                TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _reviewTimelineSaved(trip),
                                  child: Text(
                                    tr('Revisar Cronología ({0})', [
                                      _timelineFor(trip).length,
                                    ]),
                                  ),
                                ),
                              if (_albumUpdate(trip) case final Trip updated)
                                TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _reviewAlbum(trip, updated),
                                  child: Text(tr('Revisar álbum')),
                                ),
                              if (_whatsappFor(trip).isNotEmpty)
                                TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _reviewWhatsApp(trip),
                                  child: Text(
                                    tr('Revisar WhatsApp ({0})', [
                                      _whatsappFor(trip).length,
                                    ]),
                                  ),
                                ),
                              IconButton(
                                onPressed: _busy
                                    ? null
                                    : () => _editPhotos(trip),
                                tooltip: tr('Elegir fotos y portada'),
                                icon: const Icon(Icons.photo_library_outlined),
                              ),
                              IconButton(
                                onPressed: _busy
                                    ? null
                                    : () => _quickEditTrip(trip),
                                tooltip: tr('Editar viaje'),
                                icon: const Icon(Icons.edit_outlined),
                              ),
                              IconButton(
                                onPressed: _busy ? null : () => _delete(trip),
                                tooltip: tr('Eliminar viaje'),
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
                  child: HomeTimelineCard(
                    timeline: _timeline,
                    loadFailed: _timelineLoadFailed,
                    importing: _importingTimeline,
                    busy: _busy,
                    onImport: _importTimeline,
                    onHelp: _timelineHelp,
                    onRemove: _removeTimeline,
                  ),
                ),
                ValueListenableBuilder<bool>(
                  valueListenable: AdMobService.privacyRequired,
                  builder: (context, privacyRequired, _) {
                    if (!privacyRequired) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: TextButton(
                        onPressed: () async {
                          final success =
                              await AdMobService.showPrivacyOptions();
                          if (!success && mounted) {
                            _message(
                              tr(
                                'No se pudieron abrir las opciones de privacidad.',
                              ),
                            );
                          }
                        },
                        child: Text(tr('Privacidad de los anuncios')),
                      ),
                    );
                  },
                ),
                const AdBanner(
                  key: ValueKey('home-ad-banner'),
                  placement: AdPlacement.home,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
