import 'package:flutter/material.dart';

import 'detection_settings.dart';
import 'place_resolver.dart';
import 'trip.dart';
import '../l10n/tripply_strings.dart';

/// Compact sheet to confirm/change the habitual home and its radius.
class DetectionSettingsSheet extends StatefulWidget {
  const DetectionSettingsSheet({
    super.key,
    required this.initial,
    this.detectedHome,
    this.detectedHomeLabel,
  });

  final DetectionSettings initial;
  final GeoPoint? detectedHome;
  final String? detectedHomeLabel;

  @override
  State<DetectionSettingsSheet> createState() => _DetectionSettingsSheetState();
}

class _DetectionSettingsSheetState extends State<DetectionSettingsSheet> {
  late final TextEditingController _query;
  late double _radius;
  GeoPoint? _homePoint;
  String? _homeLabel;
  bool _searching = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _query = TextEditingController();
    _radius = widget.initial.homeRadiusKm;
    _homePoint = widget.initial.homePoint;
    _homeLabel = widget.initial.homeLabel;
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final text = _query.text.trim();
    if (text.isEmpty || _searching) return;
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final point = await PlaceResolver().coordinatesFor(text);
      if (!mounted) return;
      if (point == null) {
        setState(
          () => _error = tr(
            'No se encontró esa localidad. Prueba con ciudad y país.',
          ),
        );
      } else {
        setState(() {
          _homePoint = point;
          _homeLabel = text;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = tr('No se pudo buscar la localidad.'));
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  void _useDetected() {
    final point = widget.detectedHome;
    if (point == null) return;
    setState(() {
      _homePoint = point;
      _homeLabel = widget.detectedHomeLabel ?? point.label;
      _error = null;
    });
  }

  void _useAutomatic() {
    setState(() {
      _homePoint = null;
      _homeLabel = null;
      _query.clear();
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final media = MediaQuery.of(context);
    final homeLabel =
        _homeLabel ??
        (_homePoint == null
            ? tr('Se detectará automáticamente')
            : _homePoint!.label);
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tr('Ubicación habitual'),
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: tr('Cerrar'),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              Text(
                tr(
                  'Lo que esté dentro de este radio no se considera viaje. La casa manual siempre tiene prioridad.',
                ),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Row(
                  children: [
                    Icon(Icons.home_rounded, color: colors.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('Casa actual'),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            homeLabel,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_homePoint != null)
                      TextButton(
                        onPressed: _useAutomatic,
                        child: Text(tr('Automática')),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _query,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _search(),
                decoration: InputDecoration(
                  labelText: tr('Buscar localidad'),
                  hintText: tr('Ej. Madrid, España'),
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: IconButton(
                    onPressed: _searching ? null : _search,
                    tooltip: tr('Buscar'),
                    icon: _searching
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.arrow_forward_rounded),
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 6),
                Text(
                  _error!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.error,
                  ),
                ),
              ],
              if (widget.detectedHome != null &&
                  !widget.initial.hasManualHome) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _useDetected,
                  icon: const Icon(Icons.my_location_rounded, size: 18),
                  label: Text(
                    tr('Usar detectada: {0}', [
                      widget.detectedHomeLabel ?? widget.detectedHome!.label,
                    ]),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Text(
                    tr('Radio de casa'),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${_radius.round()} km',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              Slider(
                value: _radius.clamp(
                  DetectionSettings.minHomeRadiusKm,
                  DetectionSettings.maxHomeRadiusKm,
                ),
                min: DetectionSettings.minHomeRadiusKm,
                max: DetectionSettings.maxHomeRadiusKm,
                divisions: 19,
                label: '${_radius.round()} km',
                onChanged: (value) => setState(() => _radius = value),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                key: const ValueKey('detection-settings-save'),
                onPressed: () {
                  final result = DetectionSettings(
                    homePoint: _homePoint,
                    homeLabel: _homePoint == null ? null : _homeLabel,
                    homeRadiusKm: _radius,
                    rejectedSignatures: widget.initial.rejectedSignatures,
                  );
                  Navigator.of(context).pop(result);
                },
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
                icon: const Icon(Icons.check_rounded),
                label: Text(tr('Guardar y recalcular')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
