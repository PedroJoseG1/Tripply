import 'package:flutter/material.dart';

import '../../timeline/timeline_history.dart';
import '../../l10n/tripply_strings.dart';

class HomeTimelineCard extends StatelessWidget {
  const HomeTimelineCard({
    super.key,
    required this.timeline,
    required this.loadFailed,
    required this.importing,
    required this.busy,
    required this.onImport,
    required this.onHelp,
    required this.onRemove,
  });

  final TimelineHistory? timeline;
  final bool loadFailed;
  final bool importing;
  final bool busy;
  final VoidCallback onImport;
  final VoidCallback onHelp;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: colors.secondaryContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.history_rounded,
                    color: colors.onSecondaryContainer,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    tr('Cronología de Google Maps'),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (timeline != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: colors.tertiary.withValues(alpha: .14),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: colors.tertiary.withValues(alpha: .32),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.check_circle_rounded,
                          size: 12,
                          color: colors.tertiary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          tr('Activa'),
                          style: TextStyle(
                            color: colors.tertiary,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              timeline == null
                  ? tr(
                      'Añade tu historial de Google Maps para localizar las fotos que no tienen ubicación. El archivo se guarda solo en tu dispositivo.',
                    )
                  : tr('Historial importado: {0} – {1}.', [
                      MaterialLocalizations.of(
                        context,
                      ).formatCompactDate(timeline!.firstDate.toLocal()),
                      MaterialLocalizations.of(
                        context,
                      ).formatCompactDate(timeline!.lastDate.toLocal()),
                    ]),
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.45,
              ),
            ),
            if (loadFailed)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  tr(
                    'No se pudo cargar la copia local. Puedes importar el archivo de nuevo.',
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.error,
                  ),
                ),
              ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: busy ? null : onImport,
              style: OutlinedButton.styleFrom(
                foregroundColor: colors.primary,
                side: BorderSide(color: colors.primary.withValues(alpha: .34)),
              ),
              icon: importing
                  ? SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.primary,
                      ),
                    )
                  : const Icon(Icons.file_upload_outlined),
              label: Text(
                importing
                    ? tr('Procesando Cronología…')
                    : timeline == null
                    ? tr('Importar Cronología')
                    : tr('Cambiar Cronología'),
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              children: [
                TextButton(onPressed: onHelp, child: Text(tr('Cómo exportar'))),
                if (timeline != null)
                  TextButton(
                    onPressed: busy ? null : onRemove,
                    style: TextButton.styleFrom(foregroundColor: colors.error),
                    child: Text(tr('Quitar Cronología')),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
