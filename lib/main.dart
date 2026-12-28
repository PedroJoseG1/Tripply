import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'ads/admob_service.dart';
import 'firebase_options.dart';
import 'l10n/tripply_strings.dart';
import 'theme/tripply_theme.dart';
import 'trips/gallery_service.dart';
import 'trips/trip_home_page.dart';
import 'trips/trip_store.dart';
import 'onboarding/onboarding_gate.dart';
import 'onboarding/onboarding_store.dart';
import 'wrapped/video/watermark_purchase.dart';
import 'wrapped/video/wrapped_video_options_store.dart';
import 'wrapped/video/wrapped_video_preferences.dart';
import 'wrapped/wrapped_store.dart';
import 'timeline/timeline_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _initializeFirebase();
  unawaited(WatermarkPurchase.instance.initialize());
  runApp(const TripplyApp());
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(AdMobService.initialize());
  });
}

/// Firebase se usa para medir el rendimiento de los anuncios (eventos
/// automáticos de Google Mobile Ads en Analytics). Debe inicializarse antes
/// del SDK de consentimiento UMP que arranca con la pantalla de inicio.
Future<void> _initializeFirebase() async {
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    // Fuerza la inicialización de Analytics antes de que carguen los anuncios
    // para que el SDK de Mobile Ads pueda registrar impresiones y clics.
    await FirebaseAnalytics.instance.setAnalyticsCollectionEnabled(true);
  } catch (_) {
    // Si Firebase no está disponible, la app sigue funcionando sin métricas.
  }
}

class TripplyApp extends StatelessWidget {
  const TripplyApp({
    super.key,
    this.store,
    this.gallery,
    this.onboardingStore,
    this.wrappedStore,
    this.timelineStore,
    this.videoPreferencesStore,
    this.videoOptionsStore,
  });

  final TripStore? store;
  final GalleryService? gallery;
  final OnboardingStore? onboardingStore;
  final WrappedStore? wrappedStore;
  final TimelineStore? timelineStore;
  final WrappedVideoPreferencesStore? videoPreferencesStore;
  final WrappedVideoOptionsStore? videoOptionsStore;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tripply',
      debugShowCheckedModeBanner: false,
      supportedLocales: TripplyLanguages.supported,
      localeListResolutionCallback: TripplyLanguages.resolve,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: TripplyTheme.light,
      darkTheme: TripplyTheme.dark,
      themeMode: ThemeMode.system,
      home: OnboardingGate(
        store: onboardingStore,
        child: TripHomePage(
          store: store,
          gallery: gallery,
          wrappedStore: wrappedStore,
          timelineStore: timelineStore,
          videoPreferencesStore: videoPreferencesStore,
          videoOptionsStore: videoOptionsStore,
        ),
      ),
    );
  }
}
