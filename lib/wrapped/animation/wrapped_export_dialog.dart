import 'package:flutter/material.dart';

import '../../ads/admob_service.dart';
import '../../ads/ad_information.dart';
import '../../ads/ad_support.dart';
import '../../ads/rewarded_export_ad.dart';
import '../../l10n/tripply_strings.dart';
import '../video/watermark_purchase.dart';
import 'wrapped_video_settings_sheet.dart';

class WrappedExportDialog extends StatefulWidget {
  const WrappedExportDialog({super.key});

  @override
  State<WrappedExportDialog> createState() => _WrappedExportDialogState();
}

class _WrappedExportDialogState extends State<WrappedExportDialog> {
  final _purchase = WatermarkPurchase.instance;
  bool _watching = false;
  ExportAdResult? _result;

  @override
  void initState() {
    super.initState();
    _purchase.addListener(_onPurchase);
    if (_purchase.owned) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _onPurchase());
    }
  }

  @override
  void dispose() {
    _purchase.removeListener(_onPurchase);
    super.dispose();
  }

  void _onPurchase() {
    if (_purchase.owned && !_watching) _create();
  }

  void _create() {
    if (mounted && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _watchAd() async {
    if (_watching || _purchase.busy) return;
    setState(() => _watching = true);
    final result = await RewardedExportAd.show(
      canShow: () =>
          mounted &&
          !_purchase.owned &&
          ModalRoute.of(context)?.isCurrent == true,
    );
    if (!mounted) return;
    if (_purchase.owned || result == ExportAdResult.earned) {
      _create();
      return;
    }
    setState(() {
      _watching = false;
      _result = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr('Crear Wrapped'), textAlign: TextAlign.center),
      scrollable: true,
      content: ListenableBuilder(
        listenable: Listenable.merge([_purchase, AdMobService.adsReady]),
        builder: (context, _) {
          if (_watching) {
            return const LinearProgressIndicator();
          }
          final available =
              RewardedExportAd.available &&
              _result != ExportAdResult.unavailable;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const WatermarkSettings(forExport: true),
              const Divider(height: 32),
              Text(
                available
                    ? tr(
                        'Mira un anuncio para crear este Wrapped con marca de agua.',
                      )
                    : tr(
                        'No hay anuncios disponibles. Puedes crear este Wrapped con marca de agua.',
                      ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: available && _purchase.busy
                    ? null
                    : (available ? _watchAd : _create),
                icon: Icon(
                  available ? Icons.ondemand_video : Icons.movie_outlined,
                ),
                label: Text(
                  available ? tr('Ver anuncio') : tr('Crear con marca de agua'),
                ),
              ),
              if (available && _result == ExportAdResult.dismissed)
                Text(
                  tr(
                    'El anuncio se cerró antes de obtener la recompensa. Puedes volver a intentarlo.',
                  ),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              if (AdInformation.lastFor(AdPlacement.rewarded) case final ad?)
                AdSupportActions(ad: ad, placement: AdPlacement.rewarded),
            ],
          );
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(tr('Cancelar')),
        ),
      ],
    );
  }
}
