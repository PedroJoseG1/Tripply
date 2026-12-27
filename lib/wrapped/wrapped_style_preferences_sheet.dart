import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/tripply_theme.dart';
import 'video/wrapped_video_preferences.dart';
import 'video/wrapped_video_style.dart';
import '../l10n/tripply_strings.dart';

/// Controls the habitual video style and whether it is asked every time a new
/// Wrapped is generated. Shared by the video settings and the standalone sheet.
class WrappedStylePreferencesSection extends StatelessWidget {
  const WrappedStylePreferencesSection({
    super.key,
    required this.preferences,
    required this.onChanged,
  });

  final WrappedVideoPreferences preferences;
  final ValueChanged<WrappedVideoPreferences> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final defaultStyle = preferences.defaultStyle;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          tr('Estilo habitual'),
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          tr(
            'Aparece preseleccionado al preparar el Wrapped y se usa directamente si desactivas la pregunta.',
          ),
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < wrappedVideoStyles.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _HabitualStyleTile(
            key: ValueKey('habitual-style-${wrappedVideoStyles[i].id}'),
            style: wrappedVideoStyles[i],
            selected: preferences.defaultStyleId == wrappedVideoStyles[i].id,
            onTap: () => onChanged(
              preferences.withDefaultStyle(wrappedVideoStyles[i].id),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Material(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: SwitchListTile(
            key: const ValueKey('ask-style-on-generate'),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 2,
            ),
            value: preferences.askStyleOnGenerate,
            onChanged: (value) =>
                onChanged(preferences.withAskStyleOnGenerate(value)),
            title: Text(
              tr('Preguntar el estilo al generar'),
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              preferences.askStyleOnGenerate
                  ? tr('Elige el estilo al revisar tus viajes y su transporte.')
                  : tr(
                      'Se usará «{0}» al revisar tus viajes y su transporte.',
                      [defaultStyle.name],
                    ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.35,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _HabitualStyleTile extends StatelessWidget {
  const _HabitualStyleTile({
    super.key,
    required this.style,
    required this.selected,
    required this.onTap,
  });

  final WrappedVideoStyle style;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      button: true,
      inMutuallyExclusiveGroup: true,
      selected: selected,
      onTap: onTap,
      label: tr('Estilo habitual {0}. {1}', [style.name, style.description]),
      child: ExcludeSemantics(
        child: Material(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: selected ? colors.primary : colors.outlineVariant,
                  width: selected ? 2 : 1,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          style.name,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: selected ? colors.primary : colors.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          style.description,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Icon(
                    selected
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: selected ? colors.primary : colors.outline,
                    size: 26,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet to edit the global Wrapped video preferences. Accessible from
/// "Mis Wrappeds" and from the per-Wrapped video settings.
class WrappedStylePreferencesSheet extends StatefulWidget {
  const WrappedStylePreferencesSheet({
    super.key,
    required this.initialPreferences,
    this.store,
  });

  final WrappedVideoPreferences initialPreferences;
  final WrappedVideoPreferencesStore? store;

  @override
  State<WrappedStylePreferencesSheet> createState() =>
      _WrappedStylePreferencesSheetState();
}

class _WrappedStylePreferencesSheetState
    extends State<WrappedStylePreferencesSheet> {
  late WrappedVideoPreferences _preferences = widget.initialPreferences;
  late final WrappedVideoPreferencesStore _store =
      widget.store ?? WrappedVideoPreferencesStore();

  void _update(WrappedVideoPreferences next) {
    if (next == _preferences) return;
    setState(() => _preferences = next);
    unawaited(_store.save(next));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    gradient: TripplyPalette.heroGradient,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.style_rounded,
                    color: Colors.white,
                    size: 23,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('Estilo de tus vídeos'),
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        tr(
                          'Elige tu plantilla habitual y decide si quieres cambiarla al generar cada Wrapped.',
                        ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  tooltip: tr('Cerrar'),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 18),
            WrappedStylePreferencesSection(
              preferences: _preferences,
              onChanged: _update,
            ),
          ],
        ),
      ),
    );
  }
}
