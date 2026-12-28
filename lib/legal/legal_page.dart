import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../ads/admob_service.dart';
import '../ads/admob_config.dart';
import '../ads/ad_support.dart';
import '../app_version.dart';
import '../l10n/tripply_strings.dart';
import '../theme/tripply_theme.dart';
import 'legal_links.dart';

typedef ExternalLinkOpener = Future<bool> Function(Uri uri);

/// Pantalla «Acerca de» y enlaces legales exigidos por las tiendas de apps.
class LegalPage extends StatelessWidget {
  const LegalPage({super.key, this.openExternal});

  /// Permite sustituir la apertura de enlaces en pruebas.
  final ExternalLinkOpener? openExternal;

  Future<void> _open(BuildContext context, Uri uri) async {
    final opener = openExternal ?? _openExternally;
    var opened = false;
    try {
      opened = await opener(uri);
    } catch (_) {
      opened = false;
    }
    if (opened || !context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(tr('No se pudo abrir el enlace.'))));
  }

  static Future<bool> _openExternally(Uri uri) =>
      launchUrl(uri, mode: LaunchMode.externalApplication);

  Future<void> _showPrivacyOptions(BuildContext context) async {
    final success = await AdMobService.showPrivacyOptions();
    if (success || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(tr('No se pudieron abrir las opciones de privacidad.')),
      ),
    );
  }

  Future<void> _showLicenses(BuildContext context) async {
    final version = await AppVersion.current;
    if (!context.mounted) return;
    showLicensePage(
      context: context,
      applicationName: 'Tripply',
      applicationVersion: version,
      applicationLegalese: '© 2026 ${LegalLinks.studioName}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Legal y privacidad'))),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 36),
              children: [
                _AboutHeader(theme: theme),
                const SizedBox(height: 16),
                _InfoCard(
                  key: const ValueKey('legal-about-tripply'),
                  title: tr('Sobre Tripply'),
                  text: tr(
                    'Tus fotos, viajes y vídeos se procesan en tu dispositivo. No necesitas cuenta ni enviamos tus recuerdos a servidores propios.',
                  ),
                ),
                const SizedBox(height: 12),
                _InfoCard(
                  key: const ValueKey('legal-about-studio'),
                  title: tr('Sobre Pibardos Labs'),
                  text: tr(
                    'Pibardos Labs es el estudio independiente que crea Tripply. Puedes escribirnos para dudas, sugerencias o incidencias.',
                  ),
                  leading: ClipOval(
                    child: Image.asset(
                      'assets/brand/pibardos-labs.png',
                      width: 46,
                      height: 46,
                      fit: BoxFit.cover,
                      semanticLabel: 'Logo de Pibardos Labs',
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                _LinksCard(
                  children: [
                    _LegalTile(
                      key: const ValueKey('legal-privacy'),
                      icon: Icons.privacy_tip_outlined,
                      title: tr('Política de privacidad'),
                      onTap: () =>
                          _open(context, Uri.parse(LegalLinks.privacyUrl())),
                    ),
                    _LegalTile(
                      key: const ValueKey('legal-terms'),
                      icon: Icons.description_outlined,
                      title: tr('Términos de uso'),
                      onTap: () =>
                          _open(context, Uri.parse(LegalLinks.termsUrl())),
                    ),
                    _LegalTile(
                      key: const ValueKey('legal-notice'),
                      icon: Icons.info_outline_rounded,
                      title: tr('Aviso legal y soporte'),
                      onTap: () => _open(
                        context,
                        Uri.parse(LegalLinks.legalNoticeUrl()),
                      ),
                    ),
                    _LegalTile(
                      key: const ValueKey('legal-email'),
                      icon: Icons.mail_outline_rounded,
                      title: tr('Escríbenos por correo electrónico'),
                      subtitle: LegalLinks.contactEmail,
                      onTap: () => _open(context, LegalLinks.contactUri),
                    ),
                    _LegalTile(
                      key: const ValueKey('legal-website'),
                      icon: Icons.language_rounded,
                      title: tr('Sitio web'),
                      subtitle: LegalLinks.websiteUrl,
                      onTap: () => _open(context, LegalLinks.websiteUri),
                    ),
                  ],
                ),
                if (AdMobConfig.bannerUnitId != null ||
                    AdMobConfig.rewardedUnitId != null) ...[
                  const SizedBox(height: 16),
                  _LinksCard(
                    children: [
                      _LegalTile(
                        key: const ValueKey('legal-ad-information'),
                        icon: Icons.info_outline,
                        title: tr('¿Por qué este anuncio?'),
                        onTap: () => showAdSupport(context),
                        external: false,
                      ),
                      _LegalTile(
                        key: const ValueKey('legal-ad-report'),
                        icon: Icons.flag_outlined,
                        title: tr('Denunciar anuncio'),
                        onTap: () => showAdSupport(context, report: true),
                        external: false,
                      ),
                    ],
                  ),
                ],
                ValueListenableBuilder<bool>(
                  valueListenable: AdMobService.privacyRequired,
                  builder: (context, privacyRequired, _) {
                    if (!privacyRequired) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: _LinksCard(
                        children: [
                          _LegalTile(
                            key: const ValueKey('legal-ad-privacy'),
                            icon: Icons.shield_outlined,
                            title: tr('Privacidad de los anuncios'),
                            onTap: () => _showPrivacyOptions(context),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 16),
                _LinksCard(
                  children: [
                    _LegalTile(
                      key: const ValueKey('legal-licenses'),
                      icon: Icons.article_outlined,
                      title: tr('Licencias de código abierto'),
                      onTap: () => _showLicenses(context),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Text(
                  '© 2026 ${LegalLinks.studioName}',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AboutHeader extends StatelessWidget {
  const _AboutHeader({required this.theme});

  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: TripplyPalette.heroGradient,
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: TripplyPalette.sunset.withValues(alpha: .24),
            blurRadius: 26,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 58,
            height: 58,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .92),
              borderRadius: BorderRadius.circular(18),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.asset(
                'assets/brand/tripply-icon.png',
                fit: BoxFit.cover,
                semanticLabel: 'Icono de Tripply',
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tripply',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                AppVersionLabel(
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: Colors.white.withValues(alpha: .82),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  tr(
                    'Tripply es una app de Pibardos Labs para convertir tus recuerdos de viaje en vídeos Wrapped.',
                  ),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: Colors.white.withValues(alpha: .92),
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    super.key,
    required this.title,
    required this.text,
    this.leading,
  });

  final String title;
  final String text;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: .7)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 14)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  text,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LinksCard extends StatelessWidget {
  const _LinksCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: .7)),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: children),
    );
  }
}

class _LegalTile extends StatelessWidget {
  const _LegalTile({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.external = true,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final bool external;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      leading: Icon(icon, color: colors.primary),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: Icon(
        external ? Icons.open_in_new_rounded : Icons.chevron_right_rounded,
        size: 18,
        color: colors.onSurfaceVariant,
      ),
      onTap: onTap,
    );
  }
}
