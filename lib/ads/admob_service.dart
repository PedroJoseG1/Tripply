import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'admob_config.dart';

abstract final class AdMobService {
  static Future<void>? _initialization;
  static Future<void>? _sdk;
  static final _adsReady = ValueNotifier(false);
  static final _privacyRequired = ValueNotifier(false);

  static ValueListenable<bool> get adsReady => _adsReady;
  static ValueListenable<bool> get privacyRequired => _privacyRequired;

  static Future<void> initialize() {
    if (AdMobConfig.bannerUnitId == null &&
        AdMobConfig.rewardedUnitId == null) {
      return Future.value();
    }
    return _initialization ??= _initialize();
  }

  static Future<void> _initialize() async {
    try {
      final update = Completer<bool>();
      ConsentInformation.instance.requestConsentInfoUpdate(
        ConsentRequestParameters(),
        () => update.complete(true),
        (_) => update.complete(false),
      );
      if (await update.future) {
        await ConsentForm.loadAndShowConsentFormIfRequired((_) {});
      }
      await _refreshPermissions();
    } catch (_) {
      _adsReady.value = false;
    }
  }

  static Future<void> _refreshPermissions() async {
    final consent = ConsentInformation.instance;
    _privacyRequired.value =
        await consent.getPrivacyOptionsRequirementStatus() ==
        PrivacyOptionsRequirementStatus.required;
    if (!await consent.canRequestAds()) {
      _adsReady.value = false;
      return;
    }
    _sdk ??= MobileAds.instance.initialize().then<void>((_) {});
    await _sdk;
    _adsReady.value = true;
  }

  static Future<bool> showPrivacyOptions() async {
    var succeeded = false;
    try {
      await ConsentForm.showPrivacyOptionsForm((error) {
        succeeded = error == null;
      });
      _adsReady.value = false;
      await _refreshPermissions();
    } catch (_) {
      _adsReady.value = false;
      return false;
    }
    return succeeded;
  }
}
