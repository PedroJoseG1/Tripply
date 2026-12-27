import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'ads/admob_service.dart';
import 'theme/tripply_theme.dart';
import 'trips/gallery_service.dart';
import 'trips/trip_home_page.dart';
import 'trips/trip_store.dart';
import 'onboarding/onboarding_gate.dart';
import 'onboarding/onboarding_store.dart';
import 'wrapped/video/wrapped_video_options_store.dart';
import 'wrapped/video/wrapped_video_preferences.dart';
import 'wrapped/wrapped_store.dart';
import 'timeline/timeline_store.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(AdMobService.initialize());
  runApp(const TripplyApp());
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
      locale: const Locale('es'),
      supportedLocales: const [Locale('es')],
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
