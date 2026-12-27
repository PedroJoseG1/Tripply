import 'package:flutter/material.dart';

import '../gallery_service.dart';
import '../../l10n/tripply_strings.dart';

/// Human title and icon describing the current gallery scan result.
({IconData icon, String title}) scanResultState(
  GalleryScan result, {
  required bool hasNewSuggestions,
}) {
  if (result.access == GalleryAccess.denied) {
    return (
      icon: Icons.lock_outline_rounded,
      title: tr('Permiso de galería necesario'),
    );
  }
  if (result.hasMediaLocationAccess == false &&
      result.timelineMatches.isEmpty) {
    return (
      icon: Icons.location_off_outlined,
      title: tr('Falta permiso de ubicación de las fotos'),
    );
  }
  if (result.totalPhotos == 0) {
    return (
      icon: Icons.photo_library_outlined,
      title: tr('No hay fotos disponibles'),
    );
  }
  if (result.geotaggedPhotos == 0 &&
      result.timelineMatches.isEmpty &&
      result.trips.isEmpty) {
    return (
      icon: Icons.location_off_outlined,
      title: tr('Sin fotos con ubicación'),
    );
  }
  if (result.trips.isEmpty) {
    return (
      icon: Icons.explore_off_outlined,
      title: tr('Sin viajes detectados'),
    );
  }
  if (!hasNewSuggestions) {
    return (
      icon: Icons.check_circle_outline_rounded,
      title: tr('Todo revisado'),
    );
  }
  return (icon: Icons.auto_awesome_rounded, title: tr('Viajes encontrados'));
}

/// Friendly explanation for a gallery scan result.
String scanSummary(
  GalleryScan result, {
  required bool hasNewSuggestions,
  required int wrappedYear,
}) {
  if (result.access == GalleryAccess.denied) {
    return tr(
      'El acceso a la galería está denegado. Puedes añadir tus viajes manualmente o cambiar el permiso en Ajustes.',
    );
  }
  final limited = result.access == GalleryAccess.limited
      ? tr(' Acceso limitado a las fotos que seleccionaste.')
      : '';
  if (result.hasMediaLocationAccess == false &&
      result.timelineMatches.isEmpty) {
    return tr(
      'La galería está accesible, pero Android ha denegado la ubicación original de las fotos. Permite el acceso a esa información en Ajustes y vuelve a analizar.{0}',
      [limited],
    );
  }
  if (result.totalPhotos == 0) {
    return tr('No hay fotos accesibles.{0}', [limited]);
  }
  if (result.geotaggedPhotos == 0 &&
      result.timelineMatches.isEmpty &&
      result.trips.isEmpty) {
    if (result.hasMediaLocationAccess == true) {
      return tr(
        'Se han revisado {0} fotos con el permiso de ubicación concedido. No se encontraron coordenadas GPS válidas junto a una fecha de captura. Puedes revisar los álbumes o añadir tus viajes manualmente.{1}',
        [result.totalPhotos, limited],
      );
    }
    return tr(
      'No se encontraron fotos con fecha y ubicación GPS. Comprueba los permisos de ubicación de las fotos o añade los viajes manualmente.{0}',
      [limited],
    );
  }
  final timelineSummary = result.timelineMatches.isEmpty
      ? ''
      : tr(' {0} ubicaciones estimadas mediante Cronología.', [
          result.timelineMatches.length,
        ]);
  final summary = tr('{0} de {1} fotos con GPS.{2}', [
    result.geotaggedPhotos,
    result.totalPhotos,
    timelineSummary,
  ]);
  if (result.trips.isEmpty) {
    return tr(
      '{0} Se ha leído su ubicación, pero no se detectaron desplazamientos fuera de la zona habitual o suficientes fotos para identificar un viaje.{1}',
      [summary, limited],
    );
  }
  if (!hasNewSuggestions) {
    return tr('{0} No quedan propuestas nuevas para {1}.{2}', [
      summary,
      wrappedYear,
      limited,
    ]);
  }
  return tr('{0} Revisa los posibles viajes antes de guardarlos.{1}', [
    summary,
    limited,
  ]);
}
