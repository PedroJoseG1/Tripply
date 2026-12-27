import 'package:flutter/widgets.dart';

import 'de.dart';
import 'en.dart';
import 'fr.dart';
import 'pt.dart';

/// Shared by the widgets, gallery analysis and the canvas used for MP4s.
/// Spanish is the source language and the fallback for unsupported locales.
abstract final class TripplyLanguages {
  static const supported = [
    Locale('es'),
    Locale('en'),
    Locale('pt'),
    Locale('fr'),
    Locale('de'),
  ];

  static Locale _current = supported.first;
  static Locale get current => _current;

  static Locale resolve(List<Locale>? locales, Iterable<Locale> supported) {
    _current = basicLocaleListResolution(locales, supported);
    return _current;
  }

  static const _catalogs = {
    'en': enMessages,
    'pt': ptMessages,
    'fr': frMessages,
    'de': deMessages,
  };
}

/// Substitution happens after lookup so user-provided place names and titles
/// are never used as translation keys.
String tr(String source, [List<Object?> values = const []]) {
  final language = TripplyLanguages.current.languageCode;
  final message = TripplyLanguages._catalogs[language]?[source] ?? source;
  if (values.isEmpty) return message;
  return message.replaceAllMapped(
    _placeholder,
    (match) => values[int.parse(match[1]!)].toString(),
  );
}

final _placeholder = RegExp(r'\{(\d+)\}');
