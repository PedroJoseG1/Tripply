import 'package:flutter/material.dart';

import '../gallery_service.dart';

/// Human title and icon describing the current gallery scan result.
({IconData icon, String title}) scanResultState(
  GalleryScan result, {
  required bool hasNewSuggestions,
}) {
  if (result.access == GalleryAccess.denied) {
    return (
      icon: Icons.lock_outline_rounded,
      title: 'Permiso de galería necesario',
    );
  }
  if (result.hasMediaLocationAccess == false &&
      result.timelineMatches.isEmpty) {
    return (
      icon: Icons.location_off_outlined,
      title: 'Falta permiso de ubicación de las fotos',
    );
  }
  if (result.totalPhotos == 0) {
    return (
      icon: Icons.photo_library_outlined,
      title: 'No hay fotos disponibles',
    );
  }
  if (result.geotaggedPhotos == 0 &&
      result.timelineMatches.isEmpty &&
      result.trips.isEmpty) {
    return (
      icon: Icons.location_off_outlined,
      title: 'Sin fotos con ubicación',
    );
  }
  if (result.trips.isEmpty) {
    return (icon: Icons.explore_off_outlined, title: 'Sin viajes detectados');
  }
  if (!hasNewSuggestions) {
    return (icon: Icons.check_circle_outline_rounded, title: 'Todo revisado');
  }
  return (icon: Icons.auto_awesome_rounded, title: 'Viajes encontrados');
}

/// Friendly explanation for a gallery scan result.
String scanSummary(
  GalleryScan result, {
  required bool hasNewSuggestions,
  required int wrappedYear,
}) {
  if (result.access == GalleryAccess.denied) {
    return 'El acceso a la galería está denegado. Puedes añadir tus viajes manualmente o cambiar el permiso en Ajustes.';
  }
  final limited = result.access == GalleryAccess.limited
      ? ' Acceso limitado a las fotos que seleccionaste.'
      : '';
  if (result.hasMediaLocationAccess == false &&
      result.timelineMatches.isEmpty) {
    return 'La galería está accesible, pero Android ha denegado la ubicación original de las fotos. Permite el acceso a esa información en Ajustes y vuelve a analizar.$limited';
  }
  if (result.totalPhotos == 0) return 'No hay fotos accesibles.$limited';
  if (result.geotaggedPhotos == 0 &&
      result.timelineMatches.isEmpty &&
      result.trips.isEmpty) {
    if (result.hasMediaLocationAccess == true) {
      return 'Se han revisado ${result.totalPhotos} fotos con el permiso de ubicación concedido. No se encontraron coordenadas GPS válidas junto a una fecha de captura. Puedes revisar los álbumes o añadir tus viajes manualmente.$limited';
    }
    return 'No se encontraron fotos con fecha y ubicación GPS. Comprueba los permisos de ubicación de las fotos o añade los viajes manualmente.$limited';
  }
  final timelineSummary = result.timelineMatches.isEmpty
      ? ''
      : ' ${result.timelineMatches.length} ubicaciones estimadas mediante Cronología.';
  final summary =
      '${result.geotaggedPhotos} de ${result.totalPhotos} fotos con GPS.$timelineSummary';
  if (result.trips.isEmpty) {
    return '$summary Se ha leído su ubicación, pero no se detectaron desplazamientos fuera de la zona habitual o suficientes fotos para identificar un viaje.$limited';
  }
  if (!hasNewSuggestions) {
    return '$summary No quedan propuestas nuevas para $wrappedYear.$limited';
  }
  return '$summary Revisa los posibles viajes antes de guardarlos.$limited';
}
