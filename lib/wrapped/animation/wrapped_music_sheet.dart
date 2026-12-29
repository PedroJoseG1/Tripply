import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/tripply_theme.dart';
import '../music/music_preview_player.dart';
import '../music/music_selection.dart';
import '../../l10n/tripply_strings.dart';

String get musicLocalRightsWarning => tr(
  'Al compartir en redes, la plataforma puede silenciar el vídeo por derechos de autor.',
);

/// Indicates that the selected track will be embedded in the exported video.
class MusicBadge extends StatelessWidget {
  const MusicBadge.exported({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = colors.tertiary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: .35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_circle_rounded, size: 12, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              MusicBadges.exported,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: color,
                letterSpacing: .1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Select a public-domain track, a device file or silence.
class WrappedMusicSheet extends StatefulWidget {
  const WrappedMusicSheet({
    super.key,
    required this.selected,
    required this.onPickLocalFile,
    this.previewPlayer,
  });

  final MusicSelection selected;
  final Future<LocalMusicSelection?> Function() onPickLocalFile;
  final MusicPreviewPlayer? previewPlayer;

  @override
  State<WrappedMusicSheet> createState() => _WrappedMusicSheetState();
}

class _WrappedMusicSheetState extends State<WrappedMusicSheet>
    with WidgetsBindingObserver {
  late final _player = widget.previewPlayer ?? JustAudioPreviewPlayer();
  BundledMusicSelection? _previewTrack;
  bool _playing = false;
  bool _loading = false;
  bool _pickingFile = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _stopPreview();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_player.dispose().catchError((_) {}));
    super.dispose();
  }

  Future<void> _togglePreview(BundledMusicSelection track) async {
    if (_loading || _pickingFile) return;
    final sameTrack = _previewTrack == track;
    final pause = sameTrack && _playing;
    setState(() {
      _previewTrack = track;
      _loading = true;
      _playing = false;
    });
    try {
      if (pause) {
        await _player.pause();
      } else if (sameTrack) {
        await _player.resume();
      } else {
        await _player.pause();
        if (!mounted || _previewTrack != track) return;
        await _player.loadAsset(track.assetPath);
        if (!mounted || _previewTrack != track) return;
        await _player.playFrom(Duration.zero);
      }
      if (!mounted || _previewTrack != track) return;
      setState(() {
        _loading = false;
        _playing = !pause;
      });
    } catch (_) {
      if (!mounted || _previewTrack != track) return;
      _stopPreview();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('No se pudo reproducir la canción.'))),
      );
    }
  }

  void _stopPreview() {
    if (_previewTrack == null) return;
    setState(() {
      _previewTrack = null;
      _loading = false;
      _playing = false;
    });
    unawaited(_player.stop().catchError((_) {}));
  }

  Widget _previewButton(BundledMusicSelection track) {
    final active = _previewTrack == track;
    final playing = active && _playing;
    return IconButton.filledTonal(
      key: ValueKey('preview-${track.id}'),
      tooltip:
          '${tr(playing ? 'Pausar' : 'Reproducir')} · ${track.displayTitle}',
      onPressed: _loading || _pickingFile ? null : () => _togglePreview(track),
      icon: active && _loading
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
    );
  }

  Future<void> _pickLocalFile() async {
    if (_pickingFile) return;
    _stopPreview();
    setState(() => _pickingFile = true);
    try {
      final selection = await widget.onPickLocalFile();
      if (!mounted) return;
      if (selection != null) {
        Navigator.of(context).pop(selection);
        return;
      }
    } finally {
      if (mounted) setState(() => _pickingFile = false);
    }
  }

  void _select(MusicSelection selection) {
    Navigator.of(context).pop(selection);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final media = MediaQuery.of(context);
    final maxHeight = math.min(
      media.size.height * .88,
      media.size.height - media.viewInsets.bottom - 24,
    );
    return PopScope<MusicSelection>(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _stopPreview();
      },
      child: Padding(
        padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
        child: SizedBox(
          height: math.max(260, maxHeight),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 8, 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        gradient: TripplyPalette.heroGradient,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: TripplyPalette.orange.withValues(alpha: .3),
                            blurRadius: 14,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.music_note_rounded,
                        color: Colors.white,
                        size: 23,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('Música de fondo'),
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            tr(
                              'Escucha una pista y toca su título para elegirla.',
                            ),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      tooltip: tr('Cerrar'),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                  children: _options(theme, colors),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _options(ThemeData theme, ColorScheme colors) {
    final selected = widget.selected;
    final localSelected = selected is LocalMusicSelection ? selected : null;
    return [
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(
          tr('Pistas de dominio público · CC0'),
          style: theme.textTheme.labelLarge,
        ),
      ),
      for (final track in BundledMusicSelection.library) ...[
        _SheetOption(
          leading: _previewButton(track),
          title: track.displayTitle,
          subtitle: '${tr(track.style)} · ${track.displaySubtitle}',
          selected: selected.identityKey == track.identityKey,
          onTap: () => _select(track),
        ),
        const SizedBox(height: 10),
      ],
      _SheetOption(
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: colors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(
            Icons.music_off_rounded,
            color: colors.onSurfaceVariant,
            size: 22,
          ),
        ),
        title: tr('Sin música'),
        subtitle: tr('El vídeo se exporta sin pista de audio.'),
        selected: selected is NoMusicSelection,
        onTap: () => _select(MusicSelection.none),
      ),
      const SizedBox(height: 10),
      _SheetOption(
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                colors.tertiary,
                Color.lerp(colors.tertiary, Colors.black, .3)!,
              ],
            ),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(
            localSelected == null
                ? Icons.folder_open_rounded
                : Icons.audio_file_rounded,
            color: Colors.white,
            size: 22,
          ),
        ),
        title:
            localSelected?.fileName ?? tr('Elegir canción de mi dispositivo'),
        subtitle: localSelected == null
            ? tr('Selecciona un archivo de audio de tu dispositivo.')
            : tr('Archivo copiado a la app · se incluirá en el vídeo.'),
        selected: localSelected != null,
        trailing: _pickingFile
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Text(
                localSelected == null ? tr('Elegir') : tr('Cambiar'),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.tertiary,
                  fontWeight: FontWeight.w700,
                ),
              ),
        badge: const MusicBadge.exported(),
        onTap: _pickingFile ? null : _pickLocalFile,
      ),
      const SizedBox(height: 8),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colors.secondaryContainer.withValues(alpha: .45),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.warning_amber_rounded,
              size: 17,
              color: colors.onSecondaryContainer,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                musicLocalRightsWarning,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    ];
  }
}

class _SheetOption extends StatelessWidget {
  const _SheetOption({
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
    this.trailing,
    this.badge,
  });

  final Widget leading;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final Widget? badge;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: selected
          ? colors.primaryContainer.withValues(alpha: .55)
          : colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? colors.primary : colors.outlineVariant,
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              leading,
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (trailing != null)
                          trailing!
                        else
                          Icon(
                            selected
                                ? Icons.check_circle_rounded
                                : Icons.radio_button_unchecked_rounded,
                            size: 20,
                            color: selected ? colors.primary : colors.outline,
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                    if (badge != null) ...[const SizedBox(height: 8), badge!],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
