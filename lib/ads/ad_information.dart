import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../l10n/tripply_strings.dart';

enum AdPlacement {
  home,
  wrapped,
  rewarded;

  String get label => switch (this) {
    home => tr('Banner de inicio'),
    wrapped => tr('Banner del Wrapped'),
    rewarded => tr('Anuncio al crear el Wrapped'),
  };
}

/// Keep only the most recent impression per placement, in memory.
class AdInformation {
  AdInformation._(this.placement, this.source, this.responseId, this.shownAt);

  final AdPlacement placement;
  final String? source;
  final String? responseId;
  final DateTime shownAt;

  static final _recent = <AdPlacement, AdInformation>{};

  static List<AdInformation> get recent =>
      _recent.values.toList().reversed.toList();

  static AdInformation? lastFor(AdPlacement placement) => _recent[placement];

  static AdInformation record(AdPlacement placement, ResponseInfo? response) {
    final source = response?.loadedAdapterResponseInfo?.adSourceName.trim();
    final id = response?.responseId?.trim();
    final info = AdInformation._(
      placement,
      source == null || source.isEmpty ? null : source,
      id == null || id.isEmpty ? null : id,
      DateTime.now().toUtc(),
    );
    _recent.remove(placement);
    _recent[placement] = info;
    return info;
  }
}
