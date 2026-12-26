import 'package:flutter/material.dart';

/// How photos are composed during the destination scenes.
enum WrappedVideoPhotoLayout { fullscreen, polaroid, splitMapPhoto }

/// Complete visual direction for the Wrapped video. Each style bundles a
/// layout, transition feel, typography/theme pairing and a map look.
class WrappedVideoStyle {
  const WrappedVideoStyle({
    required this.id,
    required this.name,
    required this.description,
    required this.layout,
    required this.recommendedThemeId,
    required this.recommendedMapStyleId,
    required this.transitionLabel,
  });

  final String id;
  final String name;
  final String description;
  final WrappedVideoPhotoLayout layout;
  final String recommendedThemeId;
  final String recommendedMapStyleId;
  final String transitionLabel;
}

const wrappedVideoStyles = <WrappedVideoStyle>[
  WrappedVideoStyle(
    id: 'cinematic',
    name: 'Cinematográfico',
    description:
        'Fotos a pantalla completa con Ken Burns, vuelo de cámara y fundidos suaves.',
    layout: WrappedVideoPhotoLayout.fullscreen,
    recommendedThemeId: 'atardecer',
    recommendedMapStyleId: 'ember',
    transitionLabel: 'Fundido cinematográfico',
  ),
  WrappedVideoStyle(
    id: 'polaroid',
    name: 'Polaroid',
    description:
        'Polaroids apiladas con rotación, mapa claro y aire de álbum de viaje.',
    layout: WrappedVideoPhotoLayout.polaroid,
    recommendedThemeId: 'postal',
    recommendedMapStyleId: 'light',
    transitionLabel: 'Fundido con giro',
  ),
  WrappedVideoStyle(
    id: 'darkMap',
    name: 'Mapa oscuro',
    description:
        'Pantalla partida: mapa nocturno brillante arriba y foto abajo.',
    layout: WrappedVideoPhotoLayout.splitMapPhoto,
    recommendedThemeId: 'noche',
    recommendedMapStyleId: 'dark',
    transitionLabel: 'Deslizamiento suave',
  ),
];

const defaultVideoStyleId = 'cinematic';

WrappedVideoStyle wrappedVideoStyleById(String? id) {
  for (final style in wrappedVideoStyles) {
    if (style.id == id) return style;
  }
  return wrappedVideoStyles.first;
}

/// Selectable map rendering styles.
class WrappedVideoMapStyle {
  const WrappedVideoMapStyle({
    required this.id,
    required this.name,
    required this.description,
    required this.ocean,
    required this.land,
    required this.shore,
    required this.routeBase,
    required this.ink,
    required this.grid,
  });

  final String id;
  final String name;
  final String description;
  final Color ocean;
  final Color land;
  final Color shore;
  final Color routeBase;
  final Color ink;
  final Color grid;
}

const wrappedVideoMapStyles = <WrappedVideoMapStyle>[
  WrappedVideoMapStyle(
    id: 'ember',
    name: 'Atardecer cálido',
    description: 'Océano turquesa, tierra terracota y ruta dorada.',
    ocean: Color(0xFF1B4754),
    land: Color(0xFFC07A4F),
    shore: Color(0xFFFFD1A6),
    routeBase: Color(0x66FFFFFF),
    ink: Color(0xFFFFF8F3),
    grid: Color(0x22FFFFFF),
  ),
  WrappedVideoMapStyle(
    id: 'light',
    name: 'Claro minimalista',
    description: 'Papel claro, trazos finos y ruta tinta.',
    ocean: Color(0xFFD8E8EE),
    land: Color(0xFFF5EFE4),
    shore: Color(0xFFB9A58A),
    routeBase: Color(0x552B2A26),
    ink: Color(0xFF2B2A26),
    grid: Color(0x223B4A55),
  ),
  WrappedVideoMapStyle(
    id: 'dark',
    name: 'Oscuro elegante',
    description: 'Azul noche profundo con costas iluminadas.',
    ocean: Color(0xFF081425),
    land: Color(0xFF1A2C49),
    shore: Color(0xFF6F8EC9),
    routeBase: Color(0x66DCE8FF),
    ink: Color(0xFFF4F7FF),
    grid: Color(0x227C9CD6),
  ),
];

const defaultMapStyleId = 'ember';

WrappedVideoMapStyle wrappedVideoMapStyleById(String? id) {
  for (final style in wrappedVideoMapStyles) {
    if (style.id == id) return style;
  }
  return wrappedVideoMapStyles.first;
}
