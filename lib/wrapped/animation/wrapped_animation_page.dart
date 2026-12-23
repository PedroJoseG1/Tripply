import 'dart:io';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../theme/tripply_theme.dart';
import '../travel_wrapped.dart';
import 'journey_timeline.dart';
import 'journey_renderer.dart';
import 'world_map.dart';
import 'wrapped_video_exporter.dart';

class WrappedAnimationPage extends StatefulWidget {
  const WrappedAnimationPage({super.key, required this.wrapped});

  final TravelWrapped wrapped;

  @override
  State<WrappedAnimationPage> createState() => _WrappedAnimationPageState();
}

class _WrappedAnimationPageState extends State<WrappedAnimationPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _playback = AnimationController(vsync: this)
    ..addStatusListener((_) {
      if (mounted) setState(() {});
    });
  final _exporter = WrappedVideoExporter();
  JourneyRenderer? _renderer;
  File? _video;
  bool _loading = true;
  bool _exporting = false;
  bool _cancelled = false;
  double _progress = 0;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    setState(() => _loading = true);
    JourneyRenderer? renderer;
    try {
      final map = await WorldMap.load();
      final timeline = JourneyTimeline(wrapped: widget.wrapped, map: map);
      renderer = JourneyRenderer(
        timeline: timeline,
        map: map,
        photos: await loadJourneyPhotos(timeline),
      );
      File? video;
      try {
        final output = await _exporter.outputFile(widget.wrapped);
        if (await output.exists() && await output.length() > 0) video = output;
      } catch (_) {
        // Preview remains available on platforms without a video output path.
      }
      if (!mounted) {
        renderer.dispose();
        return;
      }
      setState(() {
        _renderer = renderer;
        _video = video;
        _loading = false;
        _playback.duration = timeline.duration;
      });
      _playback.forward();
    } catch (_) {
      renderer?.dispose();
      if (mounted) setState(() => _loading = false);
    }
  }

  void _togglePlayback() {
    if (_playback.isAnimating) {
      _playback.stop();
    } else {
      if (_playback.isCompleted) _playback.value = 0;
      _playback.forward();
    }
    setState(() {});
  }

  Future<void> _export() async {
    if (_exporting || _renderer == null) return;
    _playback.stop();
    if (!Platform.isAndroid && !Platform.isIOS) {
      _message('La exportación de vídeo está disponible en Android e iOS.');
      return;
    }
    setState(() {
      _exporting = true;
      _cancelled = false;
      _progress = 0;
    });
    try {
      final video = await _exporter.export(
        _renderer!,
        onProgress: (progress) {
          if (mounted) setState(() => _progress = progress);
        },
        isCancelled: () => _cancelled || !mounted,
      );
      if (mounted) {
        setState(() => _video = video);
        _message('Vídeo MP4 guardado en tu dispositivo.');
      }
    } on VideoExportCancelled {
      if (mounted) _message('Exportación cancelada.');
    } catch (_) {
      if (mounted) {
        _message('No se pudo exportar el vídeo. Inténtalo de nuevo.');
      }
    } finally {
      if (mounted) {
        setState(() => _exporting = false);
      }
    }
  }

  void _message(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _share(BuildContext buttonContext) async {
    final file = _video;
    if (file == null || !await file.exists()) {
      if (mounted) setState(() => _video = null);
      return;
    }
    if (!buttonContext.mounted) return;
    final box = buttonContext.findRenderObject() as RenderBox?;
    final origin = box == null
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'video/mp4')],
          sharePositionOrigin: origin,
        ),
      );
    } catch (_) {
      if (mounted) _message('No se pudo compartir el vídeo.');
    }
  }

  @override
  void dispose() {
    _cancelled = true;
    _playback.dispose();
    _renderer?.dispose();
    super.dispose();
  }

  Widget _buildLoading(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 86,
              height: 86,
              decoration: BoxDecoration(
                gradient: TripplyPalette.heroGradient,
                borderRadius: BorderRadius.circular(28),
                boxShadow: [
                  BoxShadow(
                    color: TripplyPalette.orange.withValues(alpha: .32),
                    blurRadius: 26,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: const Icon(
                Icons.play_circle_fill_rounded,
                color: Colors.white,
                size: 42,
              ),
            ),
            const SizedBox(height: 24),
            SizedBox.square(
              dimension: 26,
              child: CircularProgressIndicator(
                strokeWidth: 3,
                color: colors.primary,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Preparando mapa y fotografías…',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildError(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.cloud_off_rounded,
                  color: colors.onPrimaryContainer,
                  size: 32,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'No se pudo preparar la animación.',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.tonalIcon(
                onPressed: _prepare,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildControls(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final timeline = _renderer!.timeline;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(8, 6, 14, 6),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: AnimatedBuilder(
              animation: _playback,
              builder: (context, child) => Row(
                children: [
                  _PlayButton(
                    playing: _playback.isAnimating,
                    onPressed: _exporting ? null : _togglePlayback,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Slider(
                      value: _playback.value,
                      onChanged: _exporting
                          ? null
                          : (value) {
                              _playback.stop();
                              _playback.value = value;
                            },
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${(_playback.value * timeline.duration.inSeconds).round()} s / ${timeline.duration.inSeconds} s',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Recorridos y medios de transporte estimados · vídeo vertical 9:16',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 12),
          if (_exporting) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: _progress,
                      minHeight: 7,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Exportando MP4 · ${(_progress * 100).round()} %',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  TextButton(
                    onPressed: _cancelled
                        ? null
                        : () => setState(() => _cancelled = true),
                    child: Text(_cancelled ? 'Cancelando…' : 'Cancelar'),
                  ),
                ],
              ),
            ),
          ] else if (_video != null) ...[
            Builder(
              builder: (context) => FilledButton.icon(
                onPressed: () => _share(context),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                icon: const Icon(Icons.share_outlined),
                label: const Text('Compartir vídeo'),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _export,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Volver a exportar'),
            ),
          ] else
            FilledButton.icon(
              onPressed: _export,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              icon: const Icon(Icons.video_file_outlined),
              label: const Text('Exportar vídeo MP4'),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_exporting,
    child: Scaffold(
      appBar: AppBar(title: Text('Viajes ${widget.wrapped.year}')),
      body: SafeArea(
        child: _loading
            ? _buildLoading(context)
            : _renderer == null
            ? _buildError(context)
            : Column(
                children: [
                  Expanded(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                        child: AspectRatio(
                          aspectRatio: 9 / 16,
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(28),
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFF3A2418), Color(0xFF17100C)],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: TripplyPalette.deepEmber.withValues(
                                    alpha: .32,
                                  ),
                                  blurRadius: 30,
                                  offset: const Offset(0, 16),
                                ),
                              ],
                            ),
                            padding: const EdgeInsets.all(5),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(23),
                              child: RepaintBoundary(
                                child: AnimatedBuilder(
                                  animation: _playback,
                                  builder: (context, child) => CustomPaint(
                                    painter: JourneyPainter(
                                      _renderer!,
                                      _playback.value,
                                    ),
                                    size: Size.infinite,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  _buildControls(context),
                ],
              ),
      ),
    ),
  );
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.playing, required this.onPressed});

  final bool playing;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
      message: playing ? 'Pausar' : 'Reproducir',
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Ink(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              gradient: onPressed == null ? null : TripplyPalette.heroGradient,
              color: onPressed == null ? colors.surfaceContainerHigh : null,
              shape: BoxShape.circle,
              boxShadow: onPressed == null
                  ? null
                  : [
                      BoxShadow(
                        color: TripplyPalette.orange.withValues(alpha: .34),
                        blurRadius: 12,
                        offset: const Offset(0, 5),
                      ),
                    ],
            ),
            child: Icon(
              playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              color: onPressed == null ? colors.onSurfaceVariant : Colors.white,
              size: 26,
            ),
          ),
        ),
      ),
    );
  }
}
