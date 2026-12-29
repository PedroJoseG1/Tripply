import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

abstract final class AdMobConfig {
  static const _androidBannerId = String.fromEnvironment(
    'ADMOB_ANDROID_BANNER_ID',
    defaultValue: 'ca-app-pub-3074994670279747/6844548162',
  );
  static const _iosBannerId = String.fromEnvironment(
    'ADMOB_IOS_BANNER_ID',
    defaultValue: 'ca-app-pub-3074994670279747/9544386205',
  );

  static const _androidTestBannerId = 'ca-app-pub-3940256099942544/9214589741';
  static const _iosTestBannerId = 'ca-app-pub-3940256099942544/2435281174';

  static const _androidRewardedId = String.fromEnvironment(
    'ADMOB_ANDROID_REWARDED_ID',
    defaultValue: 'ca-app-pub-3074994670279747/1561279357',
  );
  static const _iosRewardedId = String.fromEnvironment('ADMOB_IOS_REWARDED_ID');
  static const _androidTestRewardedId =
      'ca-app-pub-3940256099942544/5224354917';
  static const _iosTestRewardedId = 'ca-app-pub-3940256099942544/1712485313';

  static const enabled = bool.fromEnvironment(
    'ADMOB_ENABLED',
    defaultValue: true,
  );

  /// iOS uses contextual requests for both ad formats. The disclosure reads
  /// the same request settings as the ad loaders.
  static AdRequest get request => defaultTargetPlatform == TargetPlatform.iOS
      ? const AdRequest(nonPersonalizedAds: true)
      : const AdRequest();

  static String? get bannerUnitId {
    if (!enabled || kIsWeb) return null;
    final id = switch (defaultTargetPlatform) {
      TargetPlatform.android =>
        kReleaseMode ? _androidBannerId : _androidTestBannerId,
      TargetPlatform.iOS => kReleaseMode ? _iosBannerId : _iosTestBannerId,
      _ => '',
    };
    return id.isEmpty ? null : id;
  }

  static String? get rewardedUnitId {
    if (!enabled || kIsWeb) return null;
    final id = switch (defaultTargetPlatform) {
      TargetPlatform.android =>
        kReleaseMode ? _androidRewardedId : _androidTestRewardedId,
      TargetPlatform.iOS => kReleaseMode ? _iosRewardedId : _iosTestRewardedId,
      _ => '',
    };
    return id.isEmpty ? null : id;
  }
}
