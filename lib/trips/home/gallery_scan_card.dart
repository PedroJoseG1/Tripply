import 'package:flutter/material.dart';

import '../../theme/tripply_empty_state.dart';
import '../../theme/tripply_motion.dart';
import '../gallery_service.dart';
import '../../l10n/tripply_strings.dart';

String get galleryPrivacyNotice => tr(
  'Tripply lee las fechas, el GPS y los álbumes de las fotos que autorices para detectar viajes. El servicio de ubicación del sistema puede recibir por Internet coordenadas y nombres de álbumes para identificar destinos. Tripply no sube tus fotos a servidores propios.',
);

class GalleryScanCard extends StatelessWidget {
  const GalleryScanCard({
    super.key,
    required this.busy,
    required this.scanning,
    required this.progress,
    required this.scanResult,
    required this.status,
    required this.summary,
    required this.onScan,
    required this.onOpenSettings,
    this.onCancel,
  });

  final bool busy;
  final bool scanning;
  final GalleryProgress progress;
  final GalleryScan? scanResult;
  final ({IconData icon, String title})? status;
  final String? summary;
  final VoidCallback? onScan;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return TripplyReveal(
      key: const ValueKey('home-detect'),
      delay: const Duration(milliseconds: 70),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Icon(
                      Icons.photo_library_rounded,
                      color: colors.onPrimaryContainer,
                      size: 23,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('Detectar viajes'),
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tr('A partir de tu galería'),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                galleryPrivacyNotice,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: busy ? null : onScan,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                icon: const Icon(Icons.photo_library_rounded),
                label: Text(
                  scanResult == null
                      ? tr('Acceder a la galería')
                      : tr('Volver a analizar'),
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: scanning
                    ? Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: LinearProgressIndicator(
                                value: progress.value,
                                minHeight: 6,
                                semanticsLabel: tr('Progreso del análisis'),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    progress.message,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${(progress.value * 100).round()} %',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                            if (onCancel != null)
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: onCancel,
                                  child: Text(tr('Cancelar análisis')),
                                ),
                              ),
                          ],
                        ),
                      )
                    : scanResult != null
                    ? Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: Builder(
                          builder: (context) {
                            final result = scanResult!;
                            final state =
                                status ??
                                (
                                  icon: Icons.info_outline_rounded,
                                  title: tr('Resultado del análisis'),
                                );
                            final needsSettings =
                                result.access != GalleryAccess.full ||
                                result.hasMediaLocationAccess == false ||
                                (result.hasMediaLocationAccess == null &&
                                    result.geotaggedPhotos == 0);
                            return TripplyEmptyState(
                              compact: true,
                              icon: state.icon,
                              title: state.title,
                              message: summary ?? tr('Análisis completado.'),
                              actionLabel: needsSettings
                                  ? tr('Abrir Ajustes')
                                  : null,
                              onAction: needsSettings && !busy
                                  ? onOpenSettings
                                  : null,
                            );
                          },
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
