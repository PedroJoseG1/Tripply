import 'package:flutter/foundation.dart';

abstract final class AdMobConfig {
  static const _androidBannerId = String.fromEnvironment(
    'ADMOB_ANDROID_BANNER_ID',
  );
  static const _iosBannerId = String.fromEnvironment('ADMOB_IOS_BANNER_ID');

  static const _androidTestBannerId = 'ca-app-pub-3940256099942544/6300978111';
  static const _iosTestBannerId = 'ca-app-pub-3940256099942544/2934735716';

  static const enabled = bool.fromEnvironment(
    'ADMOB_ENABLED',
    defaultValue: true,
  );

  static bool get supported =>
      enabled &&
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static String? get bannerUnitId {
    if (!supported) return null;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android =>
        _androidBannerId.isEmpty ? _androidTestBannerId : _androidBannerId,
      TargetPlatform.iOS =>
        _iosBannerId.isEmpty ? _iosTestBannerId : _iosBannerId,
      _ => null,
    };
  }
}
