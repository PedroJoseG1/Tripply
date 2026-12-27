import 'package:flutter/widgets.dart';

import '../l10n/tripply_strings.dart';

/// Enlaces legales y datos de contacto de la app.
///
/// Los textos legales se publican en GitHub Pages a partir de los Markdown de
/// `docs/legal/` mediante `tool/build_legal_pages.py`.
abstract final class LegalLinks {
  static const studioName = 'Pibardos Labs';
  static const contactEmail = 'pibardoslabs@gmail.com';
  static const siteBase = 'https://pedrojoseg1.github.io/Tripply';
  static const websiteUrl = '$siteBase/';
  static const appVersion = '1.0.0';

  static const _legalBase = '$siteBase/legal';

  static String privacyUrl([Locale? locale]) =>
      _localized(locale, 'privacidad.html', 'privacy.html');

  static String termsUrl([Locale? locale]) =>
      _localized(locale, 'terminos.html', 'terms.html');

  static String legalNoticeUrl([Locale? locale]) =>
      _localized(locale, 'aviso-legal.html', 'legal-notice.html');

  static Uri get contactUri => Uri(scheme: 'mailto', path: contactEmail);

  static Uri get websiteUri => Uri.parse(websiteUrl);

  static String _localized(Locale? locale, String spanish, String english) {
    final language = (locale ?? TripplyLanguages.current).languageCode;
    return '$_legalBase/${language == 'es' ? spanish : english}';
  }
}
