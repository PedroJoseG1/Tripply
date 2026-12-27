import 'package:flutter/material.dart';

import 'social_share_service.dart';
import '../../l10n/tripply_strings.dart';

enum ShareSheetChoice { instagram, tiktok, more }

/// Share destination chooser shown when Instagram and/or TikTok are installed.
class WrappedShareSheet extends StatelessWidget {
  const WrappedShareSheet({super.key, required this.available});

  final Set<SocialTarget> available;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .86,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFFFF9A45), Color(0xFFE8480B)],
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.ios_share_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('Compartir vídeo'),
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tr(
                            'Elige dónde publicarlo o usa el menú del teléfono.',
                          ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (available.contains(SocialTarget.instagram)) ...[
                _ShareOption(
                  key: const ValueKey('share-instagram'),
                  icon: Icons.photo_camera_rounded,
                  gradient: const [
                    Color(0xFF833AB4),
                    Color(0xFFE1306C),
                    Color(0xFFF77737),
                  ],
                  title: 'Instagram',
                  subtitle: tr('Abrir Instagram para compartir el vídeo'),
                  onTap: () =>
                      Navigator.of(context).pop(ShareSheetChoice.instagram),
                ),
                const SizedBox(height: 10),
              ],
              if (available.contains(SocialTarget.tiktok)) ...[
                _ShareOption(
                  key: const ValueKey('share-tiktok'),
                  icon: Icons.music_note_rounded,
                  gradient: const [Color(0xFF111111), Color(0xFF25F4EE)],
                  title: 'TikTok',
                  subtitle: tr('Abrir TikTok para compartir el vídeo'),
                  onTap: () =>
                      Navigator.of(context).pop(ShareSheetChoice.tiktok),
                ),
                const SizedBox(height: 10),
              ],
              _ShareOption(
                key: const ValueKey('share-more'),
                icon: Icons.share_outlined,
                gradient: [colors.primary, colors.tertiary],
                title: tr('Más apps'),
                subtitle: tr('Usar el menú para compartir del teléfono'),
                onTap: () => Navigator.of(context).pop(ShareSheetChoice.more),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShareOption extends StatelessWidget {
  const _ShareOption({
    super.key,
    required this.icon,
    required this.gradient,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final List<Color> gradient;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: gradient,
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right_rounded, color: colors.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
