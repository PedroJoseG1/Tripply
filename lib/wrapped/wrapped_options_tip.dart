import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/tripply_strings.dart';

/// Recuerda si ya se mostró la pista del botón de opciones del Wrapped.
class WrappedOptionsTipStore {
  static const _key = 'tripply.wrapped.options_tip_seen';
  final SharedPreferencesAsync _preferences = SharedPreferencesAsync();

  Future<bool> hasSeen() async => await _preferences.getBool(_key) ?? false;

  Future<void> markSeen() => _preferences.setBool(_key, true);
}

/// Foco visual sobre el botón «Personalizar vídeo» de la pantalla del Wrapped.
///
/// Oscurece el resto de la pantalla, deja un hueco iluminado sobre el botón y
/// muestra una tarjeta con una explicación breve y desenfadada.
class WrappedOptionsTipOverlay extends StatefulWidget {
  const WrappedOptionsTipOverlay({
    super.key,
    required this.targetRect,
    required this.onDismiss,
  });

  final Rect targetRect;
  final VoidCallback onDismiss;

  @override
  State<WrappedOptionsTipOverlay> createState() =>
      _WrappedOptionsTipOverlayState();
}

class _WrappedOptionsTipOverlayState extends State<WrappedOptionsTipOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1050),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    if (reduceMotion) {
      _pulse.stop();
      _pulse.value = .5;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final screen = MediaQuery.sizeOf(context);
    final hole = widget.targetRect.inflate(8);
    final top = (widget.targetRect.bottom + 18).clamp(
      12.0,
      (screen.height - 180).clamp(12.0, double.infinity),
    );
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
      builder: (context, opacity, child) =>
          Opacity(opacity: opacity, child: child),
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onDismiss,
              child: CustomPaint(
                painter: _SpotlightPainter(
                  hole: hole,
                  scrimColor: Colors.black.withValues(alpha: .64),
                ),
              ),
            ),
          ),
          Positioned.fromRect(
            rect: hole,
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _pulse,
                builder: (context, child) => CustomPaint(
                  painter: _PulseRingPainter(progress: _pulse.value),
                ),
              ),
            ),
          ),
          Positioned(
            top: top,
            left: 16,
            right: 16,
            child: Align(
              alignment: Alignment.topRight,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: Material(
                  key: const ValueKey('wrapped-options-tip'),
                  color: colors.surfaceContainerHighest,
                  elevation: 14,
                  shadowColor: Colors.black.withValues(alpha: .4),
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(22),
                    side: BorderSide(
                      color: colors.primary.withValues(alpha: .45),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: colors.primaryContainer,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                Icons.tune_rounded,
                                color: colors.onPrimaryContainer,
                                size: 21,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  tr('¿Indeciso? Este botón es tu mejor amigo'),
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    height: 1.2,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          tr(
                            'Aquí puedes cambiar el título, el estilo, la portada o el formato sobre la marcha, sin volver a generar el Wrapped.',
                          ),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton.tonal(
                            key: const ValueKey('wrapped-options-tip-dismiss'),
                            onPressed: widget.onDismiss,
                            child: Text(tr('¡Lo pillo!')),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SpotlightPainter extends CustomPainter {
  const _SpotlightPainter({required this.hole, required this.scrimColor});

  final Rect hole;
  final Color scrimColor;

  @override
  void paint(Canvas canvas, Size size) {
    final full = Path()..addRect(Offset.zero & size);
    final cutout = Path()..addOval(hole);
    final scrim = Path.combine(PathOperation.difference, full, cutout);
    canvas.drawPath(scrim, Paint()..color = scrimColor);
    canvas.drawOval(
      hole,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white.withValues(alpha: .75),
    );
  }

  @override
  bool shouldRepaint(covariant _SpotlightPainter oldDelegate) =>
      oldDelegate.hole != hole || oldDelegate.scrimColor != scrimColor;
}

class _PulseRingPainter extends CustomPainter {
  const _PulseRingPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 + 5 + 8 * progress;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..color = Color.lerp(
          const Color(0xFFFFB020),
          const Color(0xFFFF6B2C),
          progress,
        )!.withValues(alpha: .85 - .55 * progress),
    );
  }

  @override
  bool shouldRepaint(covariant _PulseRingPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
