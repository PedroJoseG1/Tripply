import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../travel_wrapped.dart';
import '../video/wrapped_video_format.dart';
import '../video/wrapped_video_options.dart';
import '../video/wrapped_video_options_store.dart';
import 'passport_stamps_renderer.dart';
import '../../l10n/tripply_strings.dart';

/// Preview and share sheet for the standalone passport stamps image.
class PassportStampsPage extends StatefulWidget {
  const PassportStampsPage({super.key, required this.wrapped});

  final TravelWrapped wrapped;

  @override
  State<PassportStampsPage> createState() => _PassportStampsPageState();
}

class _PassportStampsPageState extends State<PassportStampsPage> {
  final _optionsStore = WrappedVideoOptionsStore();
  WrappedVideoOptions _options = const WrappedVideoOptions();
  Future<Uint8List>? _png;
  bool _sharing = false;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    var options = const WrappedVideoOptions();
    try {
      options = (await _optionsStore.load(
        widget.wrapped.id,
      )).sanitizedFor(widget.wrapped);
    } catch (_) {
      // Defaults still produce a valid summary image.
    }
    if (!mounted) return;
    setState(() {
      _options = options;
      _png = _render(options);
    });
  }

  Future<Uint8List> _render(WrappedVideoOptions options) =>
      PassportStampsRenderer.renderPng(widget.wrapped, options: options);

  void _selectFormat(String formatId) {
    if (_options.formatId == formatId) return;
    final next = _options.withFormat(formatId);
    setState(() {
      _options = next;
      _png = _render(next);
    });
  }

  Future<void> _share(BuildContext buttonContext) async {
    final png = _png;
    if (_sharing || png == null) return;
    setState(() => _sharing = true);
    try {
      final bytes = await png;
      final directory = await getTemporaryDirectory();
      final safeId = widget.wrapped.id.replaceAll(
        RegExp(r'[^a-zA-Z0-9_-]'),
        '_',
      );
      final file = File(
        '${directory.path}/tripply_sellos_${safeId}_${_options.formatId}.png',
      );
      await file.writeAsBytes(bytes, flush: true);
      final box = buttonContext.findRenderObject() as RenderBox?;
      final origin = box == null
          ? null
          : box.localToGlobal(Offset.zero) & box.size;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
          text: tr('Mis sellos de viaje {0} · Tripply', [widget.wrapped.year]),
          sharePositionOrigin: origin,
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('No se pudo compartir la imagen de sellos.')),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final size = PassportStampsRenderer.sizeForFormat(_options.format);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Sellos de pasaporte'))),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.center,
                    children: [
                      for (final format in wrappedVideoFormats)
                        ChoiceChip(
                          key: ValueKey('passport-format-${format.id}'),
                          label: Text(format.aspectLabel),
                          selected: _options.formatId == format.id,
                          onSelected: _sharing
                              ? null
                              : (_) => _selectFormat(format.id),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: FutureBuilder<Uint8List>(
                    future: _png,
                    builder: (context, snapshot) {
                      if (_png == null ||
                          snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      if (snapshot.hasError || snapshot.data == null) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.style_outlined,
                                  size: 40,
                                  color: colors.error,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  tr(
                                    'No se pudieron generar los sellos de pasaporte.',
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        );
                      }
                      final bytes = snapshot.data!;
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                        child: InteractiveViewer(
                          minScale: .9,
                          maxScale: 3,
                          child: Center(
                            child: AspectRatio(
                              aspectRatio: size.width / size.height,
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(24),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: .2),
                                      blurRadius: 26,
                                      offset: const Offset(0, 12),
                                    ),
                                  ],
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: Image.memory(
                                  bytes,
                                  fit: BoxFit.contain,
                                  gaplessPlayback: true,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        tr(
                          'La vista previa es exactamente la imagen PNG que se comparte.',
                        ),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Builder(
                        builder: (context) => FilledButton.icon(
                          key: const ValueKey('passport-stamps-share'),
                          onPressed: _sharing || _png == null
                              ? null
                              : () => _share(context),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                          ),
                          icon: _sharing
                              ? SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: colors.onPrimary,
                                  ),
                                )
                              : const Icon(Icons.ios_share_rounded),
                          label: Text(
                            _sharing
                                ? tr('Preparando imagen…')
                                : tr('Compartir imagen'),
                          ),
                        ),
                      ),
                    ],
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
