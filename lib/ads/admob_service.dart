import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'admob_config.dart';

abstract final class AdMobService {
  static Future<void>? _initialization;

  static Future<void> initialize() {
    if (!AdMobConfig.supported) return Future.value();
    return _initialization ??= _initialize();
  }

  static Future<void> _initialize() async {
    try {
      await MobileAds.instance.initialize();
    } catch (_) {
      // Ads are optional; the app must keep working without them.
    }
  }
}
