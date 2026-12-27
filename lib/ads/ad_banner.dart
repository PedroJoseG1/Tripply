import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'admob_config.dart';
import 'admob_service.dart';

class AdBanner extends StatelessWidget {
  const AdBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final unitId = AdMobConfig.bannerUnitId;
    if (unitId == null) return const SizedBox.shrink();
    return ValueListenableBuilder<bool>(
      valueListenable: AdMobService.adsReady,
      builder: (context, ready, _) {
        if (!ready) return const SizedBox.shrink();
        return LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth.floor();
            if (width < 200) return const SizedBox.shrink();
            return _InlineBanner(
              key: ValueKey(width),
              width: width,
              unitId: unitId,
            );
          },
        );
      },
    );
  }
}

class _InlineBanner extends StatefulWidget {
  const _InlineBanner({
    required super.key,
    required this.width,
    required this.unitId,
  });

  final int width;
  final String unitId;

  @override
  State<_InlineBanner> createState() => _InlineBannerState();
}

class _InlineBannerState extends State<_InlineBanner> {
  static const _maxHeight = 120;
  BannerAd? _banner;
  AdSize? _loadedSize;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final banner = BannerAd(
      size: AdSize.getInlineAdaptiveBannerAdSize(widget.width, _maxHeight),
      adUnitId: widget.unitId,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) => unawaited(_show(ad as BannerAd)),
        onAdFailedToLoad: (ad, error) => _discard(ad),
      ),
    );
    _banner = banner;
    try {
      await banner.load();
    } catch (_) {
      _discard(banner);
    }
  }

  Future<void> _show(BannerAd banner) async {
    if (!mounted || !identical(_banner, banner)) return;
    try {
      final size = await banner.getPlatformAdSize();
      if (!mounted || !identical(_banner, banner)) return;
      if (size == null ||
          size.width <= 0 ||
          size.width > widget.width ||
          size.height <= 0 ||
          size.height > _maxHeight) {
        _discard(banner);
        return;
      }
      setState(() => _loadedSize = size);
    } catch (_) {
      _discard(banner);
    }
  }

  void _discard(Ad ad) {
    if (!identical(_banner, ad)) return;
    _banner = null;
    _loadedSize = null;
    if (mounted) setState(() {});
    unawaited(_dispose(ad));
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
    final size = _loadedSize;
    if (banner == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 32),
      child: SizedBox(
        height: _maxHeight.toDouble(),
        child: Center(
          child: size == null
              ? null
              : SizedBox(
                  width: size.width.toDouble(),
                  height: size.height.toDouble(),
                  child: AdWidget(ad: banner),
                ),
        ),
      ),
    );
  }
}
