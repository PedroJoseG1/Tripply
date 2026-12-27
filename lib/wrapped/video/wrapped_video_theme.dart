import 'package:flutter/material.dart';
import '../../l10n/tripply_strings.dart';

/// Visual identity for the Wrapped video (preview and MP4 share it).
class WrappedVideoTheme {
  const WrappedVideoTheme({
    required this.id,
    required String name,
    required String description,
    required this.background,
    required this.backgroundDeep,
    required this.surface,
    required this.accent,
    required this.accentSoft,
    required this.textPrimary,
    required this.textSecondary,
    required this.ocean,
    required this.land,
    required this.shore,
    required this.routeBase,
    required this.displayFontFamily,
    required this.bodyFontFamily,
    required this.titleWeight,
  }) : _name = name,
       _description = description;

  final String id;
  final String _name;
  String get name => tr(_name);
  final String _description;
  String get description => tr(_description);
  final Color background;
  final Color backgroundDeep;
  final Color surface;
  final Color accent;
  final Color accentSoft;
  final Color textPrimary;
  final Color textSecondary;
  final Color ocean;
  final Color land;
  final Color shore;
  final Color routeBase;
  final String displayFontFamily;
  final String bodyFontFamily;
  final FontWeight titleWeight;

  LinearGradient get backgroundGradient => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [background, backgroundDeep],
  );

  LinearGradient get accentGradient => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accent, Color.lerp(accent, backgroundDeep, .28)!],
  );
}

const wrappedVideoThemes = <WrappedVideoTheme>[
  WrappedVideoTheme(
    id: 'atardecer',
    name: 'Atardecer',
    description: 'Naranja cálido, crema y tipografía redonda y luminosa.',
    background: Color(0xFF2A1408),
    backgroundDeep: Color(0xFF110703),
    surface: Color(0xFF3B2112),
    accent: Color(0xFFFF9A45),
    accentSoft: Color(0xFFFFD9BC),
    textPrimary: Color(0xFFFFF8F3),
    textSecondary: Color(0xFFEBC8B3),
    ocean: Color(0xFF1F4854),
    land: Color(0xFFD08A5C),
    shore: Color(0xFFFFC89E),
    routeBase: Color(0x55FFFFFF),
    displayFontFamily: 'PlusJakartaSans',
    bodyFontFamily: 'PlusJakartaSans',
    titleWeight: FontWeight.w800,
  ),
  WrappedVideoTheme(
    id: 'noche',
    name: 'Noche',
    description: 'Azul profundo con acentos dorados y serif elegante.',
    background: Color(0xFF0B1226),
    backgroundDeep: Color(0xFF04070F),
    surface: Color(0xFF161F3C),
    accent: Color(0xFFF6C453),
    accentSoft: Color(0xFFFFE7A8),
    textPrimary: Color(0xFFF7F3E8),
    textSecondary: Color(0xFFBDC7E4),
    ocean: Color(0xFF0D1B38),
    land: Color(0xFF354C74),
    shore: Color(0xFF8EA7CE),
    routeBase: Color(0x55FFFFFF),
    displayFontFamily: 'Fraunces',
    bodyFontFamily: 'PlusJakartaSans',
    titleWeight: FontWeight.w700,
  ),
  WrappedVideoTheme(
    id: 'postal',
    name: 'Postal',
    description: 'Papel crema, terracota y salvia con aire editorial.',
    background: Color(0xFFF4EADB),
    backgroundDeep: Color(0xFFE2D0B9),
    surface: Color(0xFFFFFBF4),
    accent: Color(0xFFB95430),
    accentSoft: Color(0xFFEBC2A5),
    textPrimary: Color(0xFF2B2A26),
    textSecondary: Color(0xFF6E6357),
    ocean: Color(0xFF89AFA6),
    land: Color(0xFFE8D5B4),
    shore: Color(0xFFB9895D),
    routeBase: Color(0x662B2A26),
    displayFontFamily: 'SpaceGrotesk',
    bodyFontFamily: 'PlusJakartaSans',
    titleWeight: FontWeight.w700,
  ),
];

WrappedVideoTheme wrappedVideoThemeById(String? id) {
  for (final theme in wrappedVideoThemes) {
    if (theme.id == id) return theme;
  }
  return wrappedVideoThemes.first;
}
