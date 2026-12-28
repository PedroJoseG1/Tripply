import 'dart:async';

import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'admob_config.dart';
import 'admob_service.dart';
import 'ad_information.dart';

enum ExportAdResult { earned, dismissed, unavailable }

abstract final class RewardedExportAd {
  static bool get available =>
      AdMobConfig.rewardedUnitId != null && AdMobService.adsReady.value;

  static Future<ExportAdResult> show({required bool Function() canShow}) async {
    final unitId = AdMobConfig.rewardedUnitId;
    if (unitId == null || !available) return ExportAdResult.unavailable;

    final loaded = Completer<RewardedAd?>();
    final timeout = Timer(
      const Duration(seconds: 15),
      () => loaded.complete(null),
    );
    void failLoad() {
      if (!loaded.isCompleted) loaded.complete(null);
    }

    unawaited(
      RewardedAd.load(
        adUnitId: unitId,
        request: AdMobConfig.request,
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (ad) {
            if (loaded.isCompleted) {
              unawaited(ad.dispose());
            } else {
              loaded.complete(ad);
            }
          },
          onAdFailedToLoad: (_) => failLoad(),
        ),
      ).catchError((Object error) => failLoad()),
    );
    final ad = await loaded.future;
    timeout.cancel();
    if (ad == null) return ExportAdResult.unavailable;

    try {
      if (!canShow()) return ExportAdResult.dismissed;
      if (!available) return ExportAdResult.unavailable;
      final closed = Completer<ExportAdResult>();
      var earned = false;
      void finish(ExportAdResult result) {
        if (!closed.isCompleted) closed.complete(result);
      }

      ad.fullScreenContentCallback = FullScreenContentCallback<RewardedAd>(
        onAdShowedFullScreenContent: (ad) {
          AdInformation.record(AdPlacement.rewarded, ad.responseInfo);
        },
        onAdDismissedFullScreenContent: (_) =>
            finish(earned ? ExportAdResult.earned : ExportAdResult.dismissed),
        onAdFailedToShowFullScreenContent: (_, _) =>
            finish(ExportAdResult.unavailable),
      );
      await ad.show(onUserEarnedReward: (_, _) => earned = true);
      return await closed.future;
    } catch (_) {
      return ExportAdResult.unavailable;
    } finally {
      unawaited(ad.dispose());
    }
  }
}
