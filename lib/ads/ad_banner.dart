import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'admob_config.dart';
import 'admob_service.dart';

class AdBanner extends StatefulWidget {
  const AdBanner({super.key});

  @override
  State<AdBanner> createState() => _AdBannerState();
}

class _AdBannerState extends State<AdBanner> {
  BannerAd? _banner;
  bool _loaded = false;
  bool _started = false;
  int _width = 320;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final available = MediaQuery.sizeOf(context).width - 40;
    _width = available.clamp(320, 640).toInt();
    unawaited(_load());
  }

  Future<void> _load() async {
    final unitId = AdMobConfig.bannerUnitId;
    if (unitId == null) return;
    await AdMobService.initialize();
    if (!mounted) return;
    AdSize size = AdSize.banner;
    try {
      size =
          await AdSize.getLargeAnchoredAdaptiveBannerAdSize(_width) ??
          AdSize.banner;
    } catch (_) {}
    if (!mounted) return;
    final banner = BannerAd(
      size: size,
      adUnitId: unitId,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (!mounted || !identical(ad, _banner)) {
            unawaited(_dispose(ad));
            return;
          }
          setState(() => _loaded = true);
        },
        onAdFailedToLoad: (ad, error) {
          if (identical(ad, _banner)) {
            _banner = null;
            _loaded = false;
            if (mounted) setState(() {});
          }
          unawaited(_dispose(ad));
        },
      ),
    );
    _banner = banner;
    try {
      await banner.load();
    } catch (_) {
      if (identical(_banner, banner)) {
        _banner = null;
        _loaded = false;
      }
      unawaited(_dispose(banner));
    }
  }

  Future<void> _dispose(Ad ad) async {
    try {
      await ad.dispose();
    } catch (_) {}
  }

  @override
  void dispose() {
    final banner = _banner;
    _banner = null;
    if (banner != null) unawaited(_dispose(banner));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final banner = _banner;
    if (!_loaded || banner == null || !AdMobConfig.supported) {
      return const SizedBox.shrink();
    }
    final size = banner.size;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Center(
        child: SizedBox(
          width: size.width.toDouble(),
          height: size.height.toDouble(),
          child: AdWidget(ad: banner),
        ),
      ),
    );
  }
}
