import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/tripply_strings.dart';
import '../legal/legal_links.dart';
import 'ad_information.dart';
import 'admob_config.dart';
import 'admob_service.dart';

Future<void> showAdSupport(
  BuildContext context, {
  AdInformation? ad,
  AdPlacement? placement,
  bool report = false,
}) => showDialog<void>(
  context: context,
  builder: (_) =>
      _AdSupportDialog(ad: ad, placement: placement, report: report),
);

class AdSupportActions extends StatelessWidget {
  const AdSupportActions({
    super.key,
    required this.ad,
    required this.placement,
  });

  final AdInformation? ad;
  final AdPlacement placement;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 8,
    children: [
      TextButton.icon(
        icon: const Icon(Icons.info_outline, size: 18),
        label: Text(tr('¿Por qué este anuncio?')),
        onPressed: () => showAdSupport(context, ad: ad, placement: placement),
      ),
      TextButton.icon(
        icon: const Icon(Icons.flag_outlined, size: 18),
        label: Text(tr('Denunciar anuncio')),
        onPressed: () =>
            showAdSupport(context, ad: ad, placement: placement, report: true),
      ),
    ],
  );
}

class _AdSupportDialog extends StatefulWidget {
  const _AdSupportDialog({
    required this.ad,
    required this.placement,
    required this.report,
  });

  final AdInformation? ad;
  final AdPlacement? placement;
  final bool report;

  @override
  State<_AdSupportDialog> createState() => _AdSupportDialogState();
}

class _AdSupportDialogState extends State<_AdSupportDialog> {
  static const _reasons = [
    'Contenido inapropiado',
    'No apto para menores',
    'Anuncio engañoso',
    'Otro motivo',
  ];

  late final _recent = AdInformation.recent;
  late AdInformation? _ad =
      widget.ad ?? (widget.placement == null ? _recent.firstOrNull : null);
  late bool _report = widget.report;
  final _details = TextEditingController();
  String _reason = _reasons.first;
  bool _busy = false;
  String? _feedback;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  String get _body => [
    tr(_reason),
    if (_ad != null || widget.placement != null)
      (_ad?.placement ?? widget.placement!).label,
    if (_ad != null) _ad!.shownAt.toIso8601String(),
    if (_ad?.source != null) tr('Fuente: {0}', [_ad!.source]),
    if (_ad?.responseId != null) tr('ID de respuesta: {0}', [_ad!.responseId]),
    if (_details.text.trim().isNotEmpty) _details.text.trim(),
  ].join('\n');

  Future<void> _prepareReport({required bool copy}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _feedback = null;
    });
    try {
      if (copy) {
        await Clipboard.setData(ClipboardData(text: _body));
        _feedback = tr('Denuncia copiada.');
      } else {
        final email = Uri(
          scheme: 'mailto',
          path: LegalLinks.contactEmail,
          query:
              'subject=${Uri.encodeComponent('Tripply · ${tr('Denunciar anuncio')}')}'
              '&body=${Uri.encodeComponent(_body)}',
        );
        final opened = await launchUrl(
          email,
          mode: LaunchMode.externalApplication,
        );
        if (opened && mounted) {
          Navigator.pop(context);
          return;
        }
        _feedback = tr(
          'No se pudo abrir el correo. Copia la denuncia y envíala a la dirección indicada.',
        );
      }
    } catch (_) {
      _feedback = tr('No se pudo preparar la denuncia. Inténtalo de nuevo.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    final placement = ad?.placement ?? widget.placement;
    return AlertDialog(
      scrollable: true,
      title: Text(tr(_report ? 'Denunciar anuncio' : '¿Por qué este anuncio?')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.placement == null && _recent.isNotEmpty)
            DropdownButton<AdInformation?>(
              isExpanded: true,
              value: ad,
              onChanged: _busy ? null : (value) => setState(() => _ad = value),
              items: [
                for (final item in _recent)
                  DropdownMenuItem(
                    value: item,
                    child: Text(item.placement.label),
                  ),
                DropdownMenuItem(value: null, child: Text(tr('Otro anuncio'))),
              ],
            )
          else if (placement != null)
            Text(
              placement.label,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          if (ad?.source != null) Text(tr('Fuente: {0}', [ad!.source])),
          if (ad?.responseId != null)
            SelectableText(tr('ID de respuesta: {0}', [ad!.responseId])),
          if (placement != null) const SizedBox(height: 12),
          if (_report) ...[
            DropdownButtonFormField<String>(
              initialValue: _reason,
              isExpanded: true,
              decoration: InputDecoration(labelText: tr('Motivo')),
              items: [
                for (final reason in _reasons)
                  DropdownMenuItem(value: reason, child: Text(tr(reason))),
              ],
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _reason = value!),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _details,
              enabled: !_busy,
              maxLines: 3,
              maxLength: 400,
              decoration: InputDecoration(
                labelText: tr('Describe el anuncio (opcional)'),
              ),
            ),
            Text(
              tr('Revisa y envía el correo a {0}.', [LegalLinks.contactEmail]),
            ),
            if (_feedback != null) ...[
              const SizedBox(height: 8),
              Text(_feedback!, style: Theme.of(context).textTheme.bodySmall),
            ],
          ] else ...[
            Text(
              AdMobConfig.request.nonPersonalizedAds == true
                  ? tr(
                      'Tripply solicita anuncios no personalizados. Google puede usar el contexto de la app y tu ubicación aproximada, estimada a partir de la dirección IP.',
                    )
                  : tr(
                      'Google puede usar el contexto de la app, tu ubicación aproximada y, según tus permisos, tus intereses y actividad anterior.',
                    ),
            ),
            const SizedBox(height: 12),
            Text(
              tr(
                'Tripply no envía tus fotos, viajes ni ubicaciones GPS a AdMob. Google no indica qué señales concretas determinaron este anuncio.',
              ),
            ),
            if (AdMobService.privacyRequired.value)
              TextButton(
                onPressed: () async {
                  final ok = await AdMobService.showPrivacyOptions();
                  if (mounted && !ok) {
                    setState(
                      () => _feedback = tr(
                        'No se pudieron abrir las opciones de privacidad.',
                      ),
                    );
                  }
                },
                child: Text(tr('Privacidad de los anuncios')),
              ),
            if (_feedback != null) Text(_feedback!),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(tr('Cerrar')),
        ),
        if (_report)
          TextButton(
            onPressed: _busy ? null : () => _prepareReport(copy: true),
            child: Text(tr('Copiar denuncia')),
          ),
        FilledButton(
          onPressed: _busy
              ? null
              : _report
              ? () => _prepareReport(copy: false)
              : () => setState(() {
                  _report = true;
                  _feedback = null;
                }),
          child: Text(tr(_report ? 'Abrir correo' : 'Denunciar anuncio')),
        ),
      ],
    );
  }
}
