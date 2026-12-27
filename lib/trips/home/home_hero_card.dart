import 'package:flutter/material.dart';

import '../../theme/tripply_theme.dart';
import '../../l10n/tripply_strings.dart';

class HomeHeroCard extends StatelessWidget {
  const HomeHeroCard({
    required this.wrappedYear,
    required this.savedCount,
    required this.photoCount,
    required this.busy,
    required this.onGenerate,
    required this.onChooseYear,
  });

  final int wrappedYear;
  final int savedCount;
  final int photoCount;
  final bool busy;
  final VoidCallback? onGenerate;
  final VoidCallback onChooseYear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isCurrentYear = wrappedYear == DateTime.now().year;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: TripplyPalette.heroGradient,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: TripplyPalette.sunset.withValues(alpha: .28),
            blurRadius: 30,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            top: -60,
            right: -40,
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: .10),
              ),
            ),
          ),
          Positioned(
            bottom: -70,
            left: -30,
            child: Container(
              width: 160,
              height: 160,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: .08),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .18),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: .28),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.calendar_today_rounded,
                        color: Colors.white,
                        size: 14,
                      ),
                      const SizedBox(width: 6),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 260),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, animation) => FadeTransition(
                          opacity: animation,
                          child: ScaleTransition(
                            scale: Tween(
                              begin: .92,
                              end: 1.0,
                            ).animate(animation),
                            child: child,
                          ),
                        ),
                        child: Text(
                          'Wrapped $wrappedYear',
                          key: ValueKey(wrappedYear),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            letterSpacing: .1,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  tr('Tus recuerdos de viaje'),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  tr(
                    'Encuentra los viajes de tus fotos o añade los que recuerdes.',
                  ),
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: Colors.white.withValues(alpha: .88),
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilledButton.icon(
                      onPressed: busy ? null : onGenerate,
                      icon: const Icon(Icons.auto_awesome_rounded, size: 19),
                      label: Text(tr('Generar Wrapped')),
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: TripplyPalette.deepEmber,
                        disabledBackgroundColor: Colors.white.withValues(
                          alpha: .35,
                        ),
                        disabledForegroundColor: Colors.white.withValues(
                          alpha: .8,
                        ),
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: busy ? null : onChooseYear,
                      icon: const Icon(Icons.edit_calendar_outlined, size: 19),
                      label: Text(tr('Cambiar año')),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        disabledForegroundColor: Colors.white54,
                        backgroundColor: Colors.white.withValues(alpha: .14),
                        side: BorderSide(
                          color: Colors.white.withValues(alpha: .35),
                        ),
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _HomeStatPill(
                      icon: Icons.today_rounded,
                      label: isCurrentYear
                          ? tr('Año actual')
                          : tr('Año seleccionado'),
                    ),
                    _HomeStatPill(
                      icon: Icons.luggage_rounded,
                      label:
                          '$savedCount ${savedCount == 1 ? tr('viaje confirmado') : tr('viajes confirmados')}',
                    ),
                    _HomeStatPill(
                      icon: Icons.photo_library_rounded,
                      label:
                          '$photoCount ${photoCount == 1 ? tr('foto') : tr('fotos')}',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeStatPill extends StatelessWidget {
  const _HomeStatPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white.withValues(alpha: .9), size: 13),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: .94),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
