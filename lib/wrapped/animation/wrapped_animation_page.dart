import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../ads/ad_information.dart';
import '../../ads/ad_support.dart';
import '../../theme/tripply_theme.dart';
import '../music/audio_track_pcm.dart';
import '../music/local_music_decoder.dart';
import '../music/music_preview_player.dart';
import '../music/music_selection.dart';
import '../music/music_selection_store.dart';
import '../travel_wrapped.dart';
import '../wrapped_options_tip.dart';
import '../video/watermark_purchase.dart';
import '../video/wrapped_clip.dart';
import '../video/wrapped_clip_store.dart';
import '../video/wrapped_video_options.dart';
import '../video/wrapped_video_options_store.dart';
import 'journey_renderer.dart';
import 'journey_timeline.dart';
import 'social_share_service.dart';
import 'world_map.dart';
import 'wrapped_clips_sheet.dart';
import 'wrapped_export_dialog.dart';
import 'wrapped_music_sheet.dart';
import 'wrapped_profile_dialog.dart';
import 'wrapped_share_sheet.dart';
import 'video_gallery_service.dart';
import 'wrapped_video_exporter.dart';
import 'wrapped_video_settings_sheet.dart';
import '../../l10n/tripply_strings.dart';

class WrappedAnimationPage extends StatefulWidget {
  const WrappedAnimationPage({
    super.key,
    required this.wrapped,
    this.example = false,
    this.videoOptionsStore,
    this.optionsTipStore,
  });

  final TravelWrapped wrapped;
  final WrappedVideoOptionsStore? videoOptionsStore;
  final WrappedOptionsTipStore? optionsTipStore;

  /// Sample mode used from onboarding: plays silently and never saves data
  /// or exposes export/music options.
  final bool example;

  @override
  State<WrappedAnimationPage> createState() => _WrappedAnimationPageState();
}

class _WrappedAnimationPageState extends State<WrappedAnimationPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _playback = AnimationController(vsync: this)
    ..addStatusListener((status) {
      if (!mounted) return;
      if (status == AnimationStatus.completed) {
        unawaited(_guardPreview(_preview.pause));
      }
      setState(() {});
    });
  final _exporter = WrappedVideoExporter();
  final _watermark = WatermarkPurchase.instance;
  final _musicStore = MusicSelectionStore();
  late final WrappedVideoOptionsStore _videoOptionsStore =
      widget.videoOptionsStore ?? WrappedVideoOptionsStore();
  late final WrappedOptionsTipStore _optionsTipStore =
      widget.optionsTipStore ?? WrappedOptionsTipStore();
  final _optionsTipKey = GlobalKey();
  bool _optionsTipPending = false;
  bool _showOptionsTip = false;
  Rect? _optionsTipRect;
  final MusicPreviewPlayer _preview = JustAudioPreviewPlayer();
  final _localDecoder = LocalMusicDecoder();
  final _socialShare = const MethodChannelSocialShareService();
  final _videoGallery = const MethodChannelVideoGalleryService();
  bool _savingToGallery = false;
  JourneyRenderer? _renderer;
  File? _video;
  bool _loading = true;
  bool _exporting = false;
  bool _choosingExport = false;
  bool _preparingExportAudio = false;
  bool _cancelled = false;
  final _progress = ValueNotifier<double>(0);
  MusicSelection _music = MusicSelection.none;
  WrappedVideoOptions _videoOptions = const WrappedVideoOptions();
  final Set<int> _loadingMoments = {};
  Set<int> _keptMoments = {};
  String? _previewLoadedKey;
  String? _previewLoadingKey;
  bool _previewFailed = false;
  int _previewToken = 0;

  @override
  void initState() {
    super.initState();
    _playback.addListener(_onPlaybackTick);
    if (!widget.example) {
      _watermark.addListener(_applyWatermark);
      unawaited(_checkOptionsTip());
    }
    _prepare();
  }

  Future<void> _checkOptionsTip() async {
    var seen = true;
    try {
      seen = await _optionsTipStore.hasSeen();
    } catch (_) {
      // Si falla la preferencia, es mejor no repetir la pista en cada visita.
    }
    if (!mounted || seen) return;
    _optionsTipPending = true;
    _maybeShowOptionsTip();
  }

  void _maybeShowOptionsTip() {
    if (!mounted ||
        widget.example ||
        !_optionsTipPending ||
        _showOptionsTip ||
        _renderer == null ||
        _loading) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_optionsTipPending || _showOptionsTip) return;
      final box =
          _optionsTipKey.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) {
        _maybeShowOptionsTip();
        return;
      }
      final rect = box.localToGlobal(Offset.zero) & box.size;
      setState(() {
        _optionsTipPending = false;
        _optionsTipRect = rect;
        _showOptionsTip = true;
      });
      unawaited(_optionsTipStore.markSeen());
      unawaited(_dismissOptionsTipLater());
    });
  }

  Future<void> _dismissOptionsTipLater() async {
    await Future<void>.delayed(const Duration(seconds: 9));
    if (mounted && _showOptionsTip) _dismissOptionsTip();
  }

  void _dismissOptionsTip() {
    if (!mounted || !_showOptionsTip) return;
    setState(() => _showOptionsTip = false);
  }

  Future<void> _prepare({Map<String, WrappedClip>? updatedClips}) async {
    setState(() => _loading = true);
    _previewToken++;
    _previewLoadedKey = null;
    _previewLoadingKey = null;
    _previewFailed = false;
    _loadingMoments.clear();
    _keptMoments = {};
    unawaited(_guardPreview(_preview.stop));
    JourneyRenderer? renderer;
    try {
      final previous = _renderer;
      final savedMusic = updatedClips != null
          ? _music
          : widget.example
          ? MusicSelection.none
          : await _musicStore.load();
      final savedOptions = updatedClips != null
          ? _videoOptions
          : widget.example
          ? const WrappedVideoOptions()
          : (await _videoOptionsStore.load(
              widget.wrapped.id,
            )).sanitizedFor(widget.wrapped);
      final clips =
          updatedClips ??
          (widget.example
              ? const <String, WrappedClip>{}
              : await const WrappedClipStore().load(widget.wrapped));
      final map = previous?.map ?? await WorldMap.load();
      final timeline = await JourneyTimeline.prepare(
        wrapped: previous?.timeline.wrapped ?? widget.wrapped,
        map: map,
        clips: clips,
      );
      renderer = JourneyRenderer(
        timeline: timeline,
        map: map,
        options: savedOptions,
      );
      await renderer.prepareMoment(0);
      renderer.showWatermark = widget.example || _watermark.showWatermark;
      final video = widget.example ? null : await _savedVideo(renderer);
      if (!mounted) {
        renderer.dispose();
        return;
      }
      _renderer?.dispose();
      setState(() {
        _renderer = renderer;
        _video = video;
        _loading = false;
        _playback.duration = timeline.duration;
        _playback.value = 0;
        _music = savedMusic;
        _videoOptions = savedOptions;
      });
      _playback.forward();
      _applyWatermark();
      _maybeShowOptionsTip();
      if (!widget.example) unawaited(_syncPreview());
    } catch (_) {
      renderer?.dispose();
      if (mounted) setState(() => _loading = false);
    }
  }

  Set<int> _momentsToKeep(JourneyRenderer renderer, double time) {
    final frame = renderer.timeline.at(time);
    final current = frame.index;
    final next = current + 1 < renderer.timeline.moments.length
        ? current + 1
        : null;
    final keep = <int>{current, if (next != null) next};
    final elapsedUs = (frame.moment.duration.inMicroseconds * frame.progress)
        .round();
    if (current > 0 &&
        elapsedUs <
            JourneyRenderer.sceneTransitionDuration.inMicroseconds +
                const Duration(milliseconds: 80).inMicroseconds) {
      keep.add(current - 1);
    }
    return keep;
  }

  bool _sameMoments(Set<int> a, Set<int> b) =>
      a.length == b.length && a.containsAll(b);

  void _onPlaybackTick() {
    final renderer = _renderer;
    if (renderer == null || _loading) return;
    final frame = renderer.timeline.at(_playback.value);
    final current = frame.index;
    final next = current + 1 < renderer.timeline.moments.length
        ? current + 1
        : null;
    final keep = _momentsToKeep(renderer, _playback.value);
    if (!_sameMoments(keep, _keptMoments)) {
      _keptMoments = keep;
      renderer.retainMoments(keep);
    }
    _ensureMoment(current);
    if (next != null && frame.progress >= .35) {
      _ensureMoment(next);
    }
  }

  void _ensureMoment(int index) {
    final renderer = _renderer;
    if (renderer == null || renderer.hasMomentResources(index)) return;
    if (!_loadingMoments.add(index)) return;
    unawaited(_loadMoment(index));
  }

  Future<void> _loadMoment(int index) async {
    final renderer = _renderer;
    if (renderer == null) {
      _loadingMoments.remove(index);
      return;
    }
    try {
      await renderer.prepareMoment(index);
    } catch (_) {
      // Missing photos fall back to themed placeholders.
    }
    _loadingMoments.remove(index);
    if (!mounted || _exporting) return;
    final keep = _momentsToKeep(renderer, _playback.value);
    _keptMoments = keep;
    renderer.retainMoments(keep);
    setState(() {});
  }

  Future<File?> _savedVideo(JourneyRenderer renderer) async {
    try {
      final output = await _exporter.outputFile(
        widget.wrapped,
        showWatermark: renderer.showWatermark,
        profileRevision: renderer.options.profile?.revision,
        clipRevision: renderer.timeline.clipRevision,
      );
      if (await output.exists() && await output.length() > 0) return output;
    } catch (_) {
      // Playback remains available without a previous export.
    }
    return null;
  }

  void _applyWatermark() {
    final renderer = _renderer;
    final visible = _watermark.showWatermark;
    if (widget.example ||
        _exporting ||
        renderer == null ||
        renderer.showWatermark == visible) {
      return;
    }
    setState(() {
      renderer.showWatermark = visible;
      _video = null;
    });
    unawaited(_restoreVideoForMode(renderer, visible));
  }

  Future<void> _restoreVideoForMode(
    JourneyRenderer renderer,
    bool visible,
  ) async {
    final revision = renderer.options.profile?.revision;
    final video = await _savedVideo(renderer);
    if (mounted &&
        !_exporting &&
        identical(renderer, _renderer) &&
        renderer.options.profile?.revision == revision &&
        renderer.showWatermark == visible &&
        _video == null) {
      setState(() => _video = video);
    }
  }

  void _applyVideoOptions(WrappedVideoOptions next) {
    final renderer = _renderer;
    if (renderer == null || next == _videoOptions) return;
    setState(() => _videoOptions = next);
    renderer.updateOptions(next);
    _keptMoments = {};
    final frame = renderer.timeline.at(_playback.value);
    final nextIndex = frame.index + 1 < renderer.timeline.moments.length
        ? frame.index + 1
        : null;
    _loadingMoments.removeWhere((i) => i == frame.index || i == nextIndex);
    _ensureMoment(frame.index);
    if (nextIndex != null) _ensureMoment(nextIndex);
  }

  Future<void> _changeWatermark() async {
    if (widget.example || _exporting || _savingToGallery) return;
    if (_watermark.owned) {
      await _watermark.setVisible(!_watermark.showWatermark);
      return;
    }

    final wasPlaying = _playback.isAnimating;
    if (wasPlaying) _togglePlayback();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: const WatermarkSettings(),
        ),
      ),
    );
    if (mounted && wasPlaying && !_exporting) _togglePlayback();
  }

  Widget _watermarkButton() {
    return ListenableBuilder(
      listenable: _watermark,
      builder: (context, _) {
        final visible = _watermark.showWatermark;
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        return FilledButton.icon(
          key: const ValueKey('preview-watermark'),
          onPressed: _exporting || _savingToGallery ? null : _changeWatermark,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
            backgroundColor: visible ? colors.primary : colors.primaryContainer,
            foregroundColor: visible
                ? colors.onPrimary
                : colors.onPrimaryContainer,
            textStyle: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          icon: Icon(
            visible ? Icons.auto_fix_high_outlined : Icons.visibility_outlined,
            size: 22,
          ),
          label: Text(
            visible
                ? tr('Quitar marca de agua')
                : tr('Mostrar Made With Tripply'),
            textAlign: TextAlign.center,
          ),
        );
      },
    );
  }

  Future<void> _editProfile() async {
    final renderer = _renderer;
    if (renderer == null || _exporting || _savingToGallery) return;
    final wasPlaying = _playback.isAnimating;
    if (wasPlaying) _togglePlayback();
    final next = await showDialog<WrappedVideoOptions>(
      context: context,
      builder: (_) => WrappedProfileDialog(options: _videoOptions),
    );
    if (!mounted) return;
    if (next != null && next != _videoOptions) {
      _applyVideoOptions(next);
      setState(() => _video = null);
      unawaited(_restoreVideoForMode(renderer, renderer.showWatermark));
      unawaited(_videoOptionsStore.save(widget.wrapped.id, next));
      _playback.value = 0;
      _ensureMoment(0);
      _togglePlayback();
    } else if (wasPlaying) {
      _togglePlayback();
    }
  }

  Widget _profileButton() {
    final profile = _videoOptions.profile;
    return OutlinedButton.icon(
      key: const ValueKey('preview-profile'),
      onPressed: _savingToGallery ? null : _editProfile,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 50),
        padding: const EdgeInsets.symmetric(horizontal: 12),
      ),
      icon: profile == null
          ? const Icon(Icons.person_add_alt_1_outlined)
          : CircleAvatar(
              radius: 13,
              backgroundImage: MemoryImage(profile.avatar),
            ),
      label: Text(tr('Perfil')),
    );
  }

  Future<void> _editClips() async {
    final renderer = _renderer;
    if (renderer == null || _exporting || _savingToGallery) return;
    final wasPlaying = _playback.isAnimating;
    if (wasPlaying) _togglePlayback();
    Map<String, WrappedClip>? updated;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      enableDrag: false,
      isDismissible: false,
      builder: (context) => WrappedClipsSheet(
        wrapped: widget.wrapped,
        clips: renderer.timeline.clips,
        onChanged: (value) => updated = value,
      ),
    );
    if (!mounted) return;
    if (updated != null) {
      await _prepare(updatedClips: updated);
    } else if (wasPlaying) {
      _togglePlayback();
    }
  }

  Future<void> _openVideoSettings() async {
    if (widget.example || _exporting || _renderer == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => WrappedVideoSettingsSheet(
        wrapped: widget.wrapped,
        initialOptions: _videoOptions,
        onChanged: _applyVideoOptions,
      ),
    );
    unawaited(_videoOptionsStore.save(widget.wrapped.id, _videoOptions));
  }

  Future<void> _guardPreview(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      // Audio is best-effort: preview and export work silently without it.
    }
  }

  Future<void> _syncPreview() async {
    final selection = _music;
    final renderer = _renderer;
    if (selection is NoMusicSelection || renderer == null) {
      _previewToken++;
      _previewLoadedKey = null;
      _previewLoadingKey = null;
      _previewFailed = false;
      await _guardPreview(_preview.stop);
      if (mounted) setState(() {});
      return;
    }
    if (_previewLoadedKey == selection.identityKey && !_previewFailed) {
      if (_playback.isAnimating) await _playPreviewFromCurrentPosition();
      return;
    }
    final token = ++_previewToken;
    _previewLoadedKey = null;
    _previewLoadingKey = selection.identityKey;
    _previewFailed = false;
    if (mounted) setState(() {});
    try {
      await _guardPreview(_preview.pause);
      switch (selection) {
        case BundledMusicSelection():
          await _preview.loadAsset(selection.assetPath);
        case LocalMusicSelection():
          await _preview.loadFile(selection.path);
        case NoMusicSelection():
          return;
      }
      if (token != _previewToken || !mounted) return;
      _previewLoadedKey = selection.identityKey;
      _previewLoadingKey = null;
      setState(() {});
      if (_playback.isAnimating) {
        await _playPreviewFromCurrentPosition();
      }
    } catch (_) {
      if (token != _previewToken || !mounted) return;
      _previewLoadedKey = null;
      _previewLoadingKey = null;
      _previewFailed = true;
      setState(() {});
    }
  }

  Future<void> _playPreviewFromCurrentPosition() async {
    final renderer = _renderer;
    if (renderer == null ||
        _music is NoMusicSelection ||
        _previewLoadedKey == null) {
      return;
    }
    final duration = renderer.timeline.duration;
    final position = Duration(
      microseconds: (duration.inMicroseconds * _playback.value)
          .clamp(0, duration.inMicroseconds)
          .round(),
    );
    try {
      await _preview.playFrom(position);
    } catch (_) {
      if (mounted && !_previewFailed) {
        setState(() => _previewFailed = true);
      }
    }
  }

  void _togglePlayback() {
    if (_playback.isAnimating) {
      _playback.stop();
      unawaited(_guardPreview(_preview.pause));
    } else {
      if (_playback.isCompleted) _playback.value = 0;
      _playback.forward();
      unawaited(_playPreviewFromCurrentPosition());
    }
    setState(() {});
  }

  Future<void> _chooseMusic() async {
    if (widget.example || _exporting) return;
    final wasPlaying = _playback.isAnimating;
    _playback.stop();
    await _guardPreview(_preview.pause);
    if (!mounted) return;
    final chosen = await showModalBottomSheet<MusicSelection>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => WrappedMusicSheet(
        selected: _music,
        onPickLocalFile: _pickLocalFileFromDevice,
      ),
    );
    if (!mounted) return;
    if (chosen == null || chosen.identityKey == _music.identityKey) {
      if (wasPlaying) _togglePlayback();
      return;
    }
    final previous = _music;
    setState(() {
      _music = chosen;
      _previewLoadedKey = null;
      _previewLoadingKey = null;
      _previewFailed = false;
    });
    unawaited(_musicStore.save(chosen));
    unawaited(_cleanupManagedFile(previous));
    if (!mounted) return;
    _playback.value = 0;
    _playback.forward();
    unawaited(_syncPreview());
  }

  Future<LocalMusicSelection?> _pickLocalFileFromDevice() async {
    try {
      final picked = await FilePicker.pickFile(type: FileType.audio);
      final sourcePath = picked?.path;
      if (picked == null || sourcePath == null || sourcePath.isEmpty) {
        return null;
      }
      final documents = await getApplicationDocumentsDirectory();
      final directory = Directory('${documents.path}/wrapped_music');
      await directory.create(recursive: true);
      final originalName = picked.name.isEmpty ? 'cancion' : picked.name;
      final dotIndex = originalName.lastIndexOf('.');
      final extension = dotIndex > 0 ? originalName.substring(dotIndex) : '';
      final safeExtension = RegExp(r'^\.[a-zA-Z0-9]{1,5}$').hasMatch(extension)
          ? extension.toLowerCase()
          : '';
      final destination = File(
        '${directory.path}/local_${DateTime.now().microsecondsSinceEpoch}$safeExtension',
      );
      await File(sourcePath).copy(destination.path);
      return LocalMusicSelection(
        path: destination.path,
        fileName: originalName,
      );
    } catch (_) {
      if (mounted) {
        _message(tr('No se pudo copiar la canción seleccionada.'));
      }
      return null;
    }
  }

  Future<void> _cleanupManagedFile(MusicSelection previous) async {
    if (previous is! LocalMusicSelection) return;
    final current = _music;
    if (current is LocalMusicSelection && current.path == previous.path) {
      return;
    }
    try {
      final file = File(previous.path);
      if (file.parent.uri.pathSegments.where((s) => s.isNotEmpty).last !=
          'wrapped_music') {
        return;
      }
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Cleanup is best-effort.
    }
  }

  Future<void> _export() async {
    if (widget.example ||
        _choosingExport ||
        _exporting ||
        _savingToGallery ||
        _renderer == null) {
      return;
    }
    if (!Platform.isAndroid && !Platform.isIOS) {
      _message(tr('La exportación de vídeo está disponible en Android e iOS.'));
      return;
    }
    final wasPlaying = _playback.isAnimating;
    _playback.stop();
    unawaited(_guardPreview(_preview.pause));
    if (!_watermark.owned) {
      _choosingExport = true;
      final create = await showDialog<bool>(
        context: context,
        builder: (_) => const WrappedExportDialog(),
      );
      if (!mounted) return;
      if (create != true) {
        _choosingExport = false;
        if (wasPlaying) _togglePlayback();
        return;
      }
      if (_watermark.owned) {
        await _watermark.setVisible(false);
        if (!mounted) return;
      }
      _choosingExport = false;
    }
    setState(() {
      _exporting = true;
      _preparingExportAudio = false;
      _cancelled = false;
      _progress.value = 0;
    });
    try {
      Uint8List? audioPcm;
      var audioSkipped = false;
      final selection = _music;
      if (selection.exportable) {
        setState(() => _preparingExportAudio = true);
        try {
          final duration = _renderer!.timeline.duration;
          final totalSamples = WrappedVideoExporter.audioSampleCountFor(
            duration,
          );
          final decoded = await switch (selection) {
            BundledMusicSelection() => _localDecoder.decodeAssetToPcm(
              selection.assetPath,
              maxDuration: duration,
            ),
            LocalMusicSelection() => _localDecoder.decodeToPcm(
              selection.path,
              maxDuration: duration,
            ),
            NoMusicSelection() => throw StateError('Missing audio track'),
          };
          if (_cancelled || !mounted) throw const VideoExportCancelled();
          final pcm = await Isolate.run(
            () => AudioTrackPcm.build(decoded, totalSamples: totalSamples),
          );
          if (_cancelled || !mounted) throw const VideoExportCancelled();
          audioPcm = pcm;
        } on VideoExportCancelled {
          rethrow;
        } catch (_) {
          audioSkipped = true;
        }
        if (mounted) setState(() => _preparingExportAudio = false);
      }
      if (_cancelled) throw const VideoExportCancelled();
      final video = await _exporter.export(
        _renderer!,
        audioPcm: audioPcm,
        onProgress: (progress) {
          if (mounted) _progress.value = progress;
        },
        isCancelled: () => _cancelled || !mounted,
      );
      if (!mounted) return;
      setState(() => _video = video);
      if (audioSkipped) {
        _message(
          tr('Vídeo guardado sin música: no se pudo leer el archivo de audio.'),
        );
      } else {
        _message(
          tr('Vídeo exportado. Puedes compartirlo o guardarlo en la galería.'),
        );
      }
    } on VideoExportCancelled {
      if (mounted) _message(tr('Exportación cancelada.'));
    } catch (_) {
      if (mounted) {
        _message(tr('No se pudo exportar el vídeo. Inténtalo de nuevo.'));
      }
    } finally {
      if (mounted) {
        setState(() {
          _exporting = false;
          _preparingExportAudio = false;
        });
        _applyWatermark();
        _keptMoments = {};
        _onPlaybackTick();
      }
    }
  }

  void _message(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _saveToGallery() async {
    if (_savingToGallery || _exporting) return;
    final file = _video;
    if (file == null || !await file.exists()) {
      if (mounted) setState(() => _video = null);
      return;
    }
    setState(() => _savingToGallery = true);
    try {
      final saved = await _videoGallery.saveVideoToGallery(
        file.path,
        displayName: wrappedGalleryFileName(
          year: widget.wrapped.year,
          timestamp: DateTime.now(),
        ),
      );
      if (!mounted) return;
      _message(
        saved
            ? tr('Vídeo guardado en la galería.')
            : tr(
                'No se pudo guardar el vídeo en la galería. Revisa los permisos de fotos y vídeos.',
              ),
      );
    } catch (_) {
      if (mounted) {
        _message(
          tr(
            'No se pudo guardar el vídeo en la galería. Revisa los permisos de fotos y vídeos.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _savingToGallery = false);
    }
  }

  Future<bool> _videoFileReady() async {
    final file = _video;
    if (file == null || !await file.exists()) {
      if (mounted) setState(() => _video = null);
      return false;
    }
    return true;
  }

  Future<void> _shareVideo(BuildContext buttonContext) async {
    if (!await _videoFileReady()) return;
    final targets = await _socialShare.availableTargets();
    final available = <SocialTarget>{
      for (final entry in targets.entries)
        if (entry.value) entry.key,
    };
    if (!mounted) return;
    if (available.isEmpty) {
      await _shareGeneric(buttonContext);
      return;
    }
    final choice = await showModalBottomSheet<ShareSheetChoice>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => WrappedShareSheet(available: available),
    );
    if (!mounted || choice == null) return;
    if (choice == ShareSheetChoice.more) {
      await _shareGeneric(buttonContext);
      return;
    }
    final target = choice == ShareSheetChoice.instagram
        ? SocialTarget.instagram
        : SocialTarget.tiktok;
    final shared = await _socialShare.shareTo(target, _video!.path);
    if (!mounted) return;
    if (!shared) {
      _message(tr('No se pudo abrir . Se abrirá el menú para compartir.'));
      await _shareGeneric(buttonContext);
    }
  }

  Future<void> _shareGeneric(BuildContext buttonContext) async {
    if (!await _videoFileReady()) return;
    final file = _video!;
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
      if (mounted) _message(tr('No se pudo compartir el vídeo.'));
    }
  }

  @override
  void dispose() {
    if (!widget.example) _watermark.removeListener(_applyWatermark);
    _cancelled = true;
    _previewToken++;
    _playback.dispose();
    _progress.dispose();
    _renderer?.dispose();
    unawaited(_guardPreview(_preview.dispose));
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
              tr('Preparando mapa y fotografías…'),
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
                tr('No se pudo preparar la animación.'),
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.tonalIcon(
                onPressed: _prepare,
                icon: const Icon(Icons.refresh_rounded),
                label: Text(tr('Reintentar')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _musicArtwork(MusicSelection selection, ColorScheme colors) {
    final local = selection is LocalMusicSelection;
    final color = local ? colors.tertiary : colors.primary;
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        gradient: selection is NoMusicSelection
            ? null
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [color, Color.lerp(color, Colors.black, .32)!],
              ),
        color: selection is NoMusicSelection
            ? colors.surfaceContainerHigh
            : null,
        borderRadius: BorderRadius.circular(15),
        boxShadow: selection is NoMusicSelection
            ? null
            : [
                BoxShadow(
                  color: color.withValues(alpha: .28),
                  blurRadius: 12,
                  offset: const Offset(0, 5),
                ),
              ],
      ),
      child: Icon(
        switch (selection) {
          NoMusicSelection() => Icons.music_off_rounded,
          LocalMusicSelection() => Icons.audio_file_rounded,
          BundledMusicSelection() => Icons.music_note_rounded,
        },
        color: selection is NoMusicSelection
            ? colors.onSurfaceVariant
            : Colors.white,
        size: 23,
      ),
    );
  }

  Widget _buildMusicSelector(ThemeData theme, ColorScheme colors) {
    final selection = _music;
    final hasMusic = selection is! NoMusicSelection;
    final accent = selection is LocalMusicSelection
        ? colors.tertiary
        : colors.primary;
    final preparing = hasMusic && _previewLoadingKey == selection.identityKey;
    final failed = hasMusic && _previewFailed && !preparing;
    final subtitle = preparing
        ? tr('Cargando preview…')
        : failed
        ? tr('No se pudo reproducir el preview')
        : selection.displaySubtitle;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _exporting ? null : _chooseMusic,
            child: Container(
              padding: const EdgeInsets.fromLTRB(10, 9, 12, 9),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: hasMusic
                      ? accent.withValues(alpha: .38)
                      : colors.outlineVariant,
                ),
              ),
              child: Row(
                children: [
                  _musicArtwork(selection, colors),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Text(
                              tr('MÚSICA DE FONDO'),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.onSurfaceVariant,
                                fontWeight: FontWeight.w800,
                                letterSpacing: .9,
                              ),
                            ),
                            if (hasMusic) ...[
                              const SizedBox(width: 8),
                              AnimatedBuilder(
                                animation: _playback,
                                builder: (context, _) => _LevelBars(
                                  progress: _playback.value,
                                  active:
                                      _playback.isAnimating &&
                                      _previewLoadedKey != null &&
                                      !_previewFailed,
                                  color: accent,
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 240),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          transitionBuilder: (child, animation) =>
                              FadeTransition(
                                opacity: animation,
                                child: SlideTransition(
                                  position: Tween(
                                    begin: const Offset(0, .25),
                                    end: Offset.zero,
                                  ).animate(animation),
                                  child: child,
                                ),
                              ),
                          child: Text(
                            selection.displayTitle,
                            key: ValueKey(selection.identityKey),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        if (selection.exportable) ...[
                          const SizedBox(height: 7),
                          const MusicBadge.exported(),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHigh,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.chevron_right_rounded,
                      color: colors.onSurfaceVariant,
                      size: 20,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (selection is LocalMusicSelection) ...[
          const SizedBox(height: 6),
          _MusicNotice(
            icon: Icons.warning_amber_rounded,
            text: musicLocalRightsWarning,
            color: colors.onSurfaceVariant,
          ),
        ],
      ],
    );
  }

  Widget _buildControls(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final timeline = _renderer!.timeline;
    final selection = _music;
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
                      onChangeStart: _exporting
                          ? null
                          : (_) {
                              _playback.stop();
                              unawaited(_guardPreview(_preview.pause));
                            },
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
          if (widget.example) ...[
            const SizedBox(height: 10),
            _buildExampleNotice(theme, colors),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: () => Navigator.of(context).maybePop(),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
              ),
              icon: const Icon(Icons.arrow_back_rounded),
              label: Text(tr('Volver al tutorial')),
            ),
          ] else ...[
            if (!_exporting) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: _watermarkButton()),
                  const SizedBox(width: 8),
                  _profileButton(),
                ],
              ),
            ],
            const SizedBox(height: 10),
            _buildMusicSelector(theme, colors),
            const SizedBox(height: 10),
            Text(
              tr('Vista previa idéntica al MP4 · {0} · {1} · {2} {3}', [
                _videoOptions.style.name,
                _videoOptions.mapStyle.name,
                _videoOptions.format.name.toLowerCase(),
                _videoOptions.format.aspectLabel,
              ]),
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
                    ValueListenableBuilder<double>(
                      valueListenable: _progress,
                      builder: (context, progress, _) => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              value: _preparingExportAudio ? null : progress,
                              minHeight: 7,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _preparingExportAudio
                                ? tr('Preparando la canción…')
                                : tr('Exportando MP4 · {0} %', [
                                    (progress * 100).round(),
                                  ]),
                            textAlign: TextAlign.center,
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (selection.exportable) ...[
                      const SizedBox(height: 3),
                      Text(
                        tr('Con música · {0}', [selection.displayTitle]),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    TextButton(
                      onPressed: _cancelled
                          ? null
                          : () => setState(() => _cancelled = true),
                      child: Text(
                        _cancelled ? tr('Cancelando…') : tr('Cancelar'),
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (_video != null) ...[
              Builder(
                builder: (context) => FilledButton.icon(
                  onPressed: () => _shareVideo(context),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  icon: const Icon(Icons.share_outlined),
                  label: Text(tr('Compartir vídeo')),
                ),
              ),
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                key: const ValueKey('save-video-to-gallery'),
                onPressed: _savingToGallery || _exporting
                    ? null
                    : _saveToGallery,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                icon: _savingToGallery
                    ? SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: colors.primary,
                        ),
                      )
                    : const Icon(Icons.download_rounded),
                label: Text(
                  _savingToGallery
                      ? tr('Guardando en la galería…')
                      : tr('Guardar en la galería'),
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _export,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                icon: const Icon(Icons.refresh_rounded),
                label: Text(tr('Volver a exportar')),
              ),
            ] else
              FilledButton.icon(
                onPressed: _export,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                icon: const Icon(Icons.video_file_outlined),
                label: Text(tr('Crear Wrapped')),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildExampleNotice(ThemeData theme, ColorScheme colors) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.auto_awesome_rounded, size: 18, color: colors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              tr(
                'Así se verá tu Wrapped: portada, recorridos, llegada a cada destino y estadísticas. Los viajes son de ejemplo.',
              ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_exporting,
    child: Stack(
      children: [
        Scaffold(
          appBar: AppBar(
            title: Text(
              widget.example
                  ? tr('Ejemplo de Wrapped')
                  : tr('Viajes {0}', [widget.wrapped.year]),
            ),
            actions: widget.example
                ? null
                : [
                    if (AdInformation.lastFor(AdPlacement.rewarded)
                        case final ad?)
                      IconButton(
                        key: const ValueKey('rewarded-ad-report'),
                        tooltip: tr('Denunciar anuncio'),
                        icon: const Icon(Icons.flag_outlined),
                        onPressed: () => showAdSupport(
                          context,
                          ad: ad,
                          placement: AdPlacement.rewarded,
                          report: true,
                        ),
                      ),
                    IconButton(
                      key: const ValueKey('preview-clips'),
                      onPressed:
                          _exporting ||
                              _savingToGallery ||
                              _loading ||
                              _renderer == null
                          ? null
                          : _editClips,
                      tooltip: tr('Clips de vídeo'),
                      icon: const Icon(Icons.video_library_outlined),
                    ),
                    IconButton(
                      key: _optionsTipKey,
                      onPressed: _exporting || _loading || _renderer == null
                          ? null
                          : _openVideoSettings,
                      tooltip: tr('Personalizar vídeo'),
                      icon: const Icon(Icons.tune_rounded),
                    ),
                    const SizedBox(width: 8),
                  ],
          ),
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
                              aspectRatio: _renderer!.width / _renderer!.height,
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(28),
                                  gradient: const LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      Color(0xFF3A2418),
                                      Color(0xFF17100C),
                                    ],
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: TripplyPalette.deepEmber
                                          .withValues(alpha: .32),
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
                                          revision: _renderer!.revision,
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
                      if (!widget.example) _buildReviewNotice(context),
                      _buildControls(context),
                    ],
                  ),
          ),
        ),
        if (_showOptionsTip && _optionsTipRect != null)
          Positioned.fill(
            child: WrappedOptionsTipOverlay(
              targetRect: _optionsTipRect!,
              onDismiss: _dismissOptionsTip,
            ),
          ),
      ],
    ),
  );

  Widget _buildReviewNotice(BuildContext context) {
    final renderer = _renderer;
    if (renderer == null) return const SizedBox.shrink();
    final discarded = renderer.timeline.scenes.fold<int>(
      0,
      (sum, scene) => sum + scene.discardedStops.length,
    );
    if (discarded <= 0) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.location_off_outlined, size: 18, color: colors.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                discarded == 1
                    ? tr(
                        'Se ha ignorado 1 ubicación dudosa en la ruta y las estadísticas. Tus fotos no se han modificado.',
                      )
                    : tr(
                        'Se han ignorado {0} ubicaciones dudosas en la ruta y las estadísticas. Tus fotos no se han modificado.',
                        [discarded],
                      ),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.playing, required this.onPressed});

  final bool playing;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
      message: playing ? tr('Pausar') : tr('Reproducir'),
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

class _LevelBars extends StatelessWidget {
  const _LevelBars({
    required this.progress,
    required this.active,
    required this.color,
  });

  final double progress;
  final bool active;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 16,
      height: 12,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (var i = 0; i < 3; i++)
            Container(
              width: 3,
              height: active
                  ? 4 +
                        8 *
                            (0.5 +
                                    .5 *
                                        math.sin(
                                          progress * 2 * math.pi * 36 + i * 1.9,
                                        ))
                                .abs()
                  : 4,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
        ],
      ),
    );
  }
}

class _MusicNotice extends StatelessWidget {
  const _MusicNotice({
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(
              color: color,
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }
}
