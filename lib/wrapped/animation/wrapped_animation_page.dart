import 'dart:io';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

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

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_exporting,
    child: Scaffold(
      appBar: AppBar(title: Text('Viajes ${widget.wrapped.year}')),
      body: SafeArea(
        child: _loading
            ? const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text('Preparando mapa y fotografías…'),
                  ],
                ),
              )
            : _renderer == null
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('No se pudo preparar la animación.'),
                    TextButton(
                      onPressed: _prepare,
                      child: const Text('Reintentar'),
                    ),
                  ],
                ),
              )
            : Column(
                children: [
                  Expanded(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: AspectRatio(
                          aspectRatio: 9 / 16,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(20),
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
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: AnimatedBuilder(
                      animation: _playback,
                      builder: (context, child) => Row(
                        children: [
                          IconButton(
                            onPressed: _exporting ? null : _togglePlayback,
                            tooltip: _playback.isAnimating
                                ? 'Pausar'
                                : 'Reproducir',
                            icon: Icon(
                              _playback.isAnimating
                                  ? Icons.pause
                                  : Icons.play_arrow,
                            ),
                          ),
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
                          Text(
                            '${(_playback.value * _renderer!.timeline.duration.inSeconds).round()} s / ${_renderer!.timeline.duration.inSeconds} s',
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Recorridos y medios de transporte estimados · vídeo vertical 9:16',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        if (_exporting) ...[
                          LinearProgressIndicator(value: _progress),
                          const SizedBox(height: 8),
                          Text(
                            'Exportando MP4 · ${(_progress * 100).round()} %',
                            textAlign: TextAlign.center,
                          ),
                          TextButton(
                            onPressed: _cancelled
                                ? null
                                : () => setState(() => _cancelled = true),
                            child: Text(
                              _cancelled ? 'Cancelando…' : 'Cancelar',
                            ),
                          ),
                        ] else ...[
                          if (_video != null)
                            Builder(
                              builder: (context) => FilledButton.icon(
                                onPressed: () => _share(context),
                                icon: const Icon(Icons.share_outlined),
                                label: const Text('Compartir vídeo'),
                              ),
                            ),
                          if (_video == null)
                            FilledButton.icon(
                              onPressed: _export,
                              icon: const Icon(Icons.video_file_outlined),
                              label: const Text('Exportar vídeo MP4'),
                            )
                          else
                            OutlinedButton.icon(
                              onPressed: _export,
                              icon: const Icon(Icons.refresh),
                              label: const Text('Volver a exportar'),
                            ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
      ),
    ),
  );
}
