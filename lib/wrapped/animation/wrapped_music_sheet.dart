import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/tripply_theme.dart';
import '../music/itunes_music_search.dart';
import '../music/music_selection.dart';
import '../../l10n/tripply_strings.dart';

String get musicLocalRightsWarning => tr(
  'Al compartir en redes, la plataforma puede silenciar el vídeo por derechos de autor.',
);

String get musicItunesExportNotice => tr(
  'El vídeo se exporta sin música. Añádela en Instagram o TikTok al publicarlo.',
);

/// Small pill that tells the user where the selected music will end up.
class MusicBadge extends StatelessWidget {
  const MusicBadge.exported({super.key}) : external = false;

  const MusicBadge.external({super.key}) : external = true;

  String get label => external ? MusicBadges.external : MusicBadges.exported;
  final bool external;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = external ? colors.primary : colors.tertiary;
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
          Icon(
            external ? Icons.music_note_rounded : Icons.check_circle_rounded,
            size: 12,
            color: color,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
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

/// Bottom sheet to choose the Wrapped music: silence, a local audio file, or
/// an iTunes preview reference (which is never embedded in the MP4).
class WrappedMusicSheet extends StatefulWidget {
  const WrappedMusicSheet({
    super.key,
    required this.selected,
    required this.search,
    required this.onPickLocalFile,
  });

  final MusicSelection selected;
  final MusicSearchService? search;
  final Future<LocalMusicSelection?> Function() onPickLocalFile;

  @override
  State<WrappedMusicSheet> createState() => _WrappedMusicSheetState();
}

class _WrappedMusicSheetState extends State<WrappedMusicSheet> {
  MusicSearchService? get _search =>
      MusicSelection.supportsItunes ? widget.search : null;

  static const _debounceDelay = Duration(milliseconds: 450);

  final _controller = TextEditingController();
  Timer? _debounce;
  List<ItunesTrack> _results = const [];
  String? _error;
  bool _searching = false;
  bool _pickingFile = false;
  int _searchToken = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final query = value.trim();
    if (query.length < 2) {
      _searchToken++;
      setState(() {
        _results = const [];
        _error = null;
        _searching = false;
      });
      return;
    }
    setState(() {});
    _debounce = Timer(_debounceDelay, () => _runSearch(query));
  }

  Future<void> _runSearch(String term) async {
    final search = _search;
    final query = term.trim();
    if (search == null || query.length < 2) return;
    final token = ++_searchToken;
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final results = await search.search(query);
      if (!mounted || token != _searchToken) return;
      setState(() {
        _results = results;
        _searching = false;
      });
    } on ItunesSearchException catch (error) {
      if (!mounted || token != _searchToken) return;
      setState(() {
        _error = error.message;
        _searching = false;
      });
    } catch (_) {
      if (!mounted || token != _searchToken) return;
      setState(() {
        _error = tr('No se pudo buscar la canción. Inténtalo de nuevo.');
        _searching = false;
      });
    }
  }

  Future<void> _pickLocalFile() async {
    if (_pickingFile) return;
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
    return Padding(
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
                        if (_search != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            tr(
                              'Elige qué suena en tu Wrapped o añade una canción al publicarlo.',
                            ),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              height: 1.35,
                            ),
                          ),
                        ],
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
            if (_search != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: TextField(
                  controller: _controller,
                  onChanged: _onQueryChanged,
                  onSubmitted: (value) {
                    _debounce?.cancel();
                    _runSearch(value);
                  },
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: tr('Busca una canción o artista'),
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _controller.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: tr('Borrar búsqueda'),
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () {
                              _controller.clear();
                              _onQueryChanged('');
                            },
                          ),
                  ),
                ),
              ),
            Expanded(child: _buildBody(theme, colors)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(ThemeData theme, ColorScheme colors) {
    final query = _controller.text.trim();
    final children = <Widget>[];
    if (query.isEmpty) {
      children.addAll(_defaultOptions(theme, colors));
    } else if (query.length < 2) {
      children.add(
        _InfoMessage(
          icon: Icons.search_rounded,
          text: tr('Escribe al menos 2 letras para buscar canciones.'),
        ),
      );
    } else if (_searching && _results.isEmpty) {
      children.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 44),
          child: Column(
            children: [
              const CircularProgressIndicator(strokeWidth: 3),
              const SizedBox(height: 14),
              Text(
                tr('Buscando canciones…'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      );
    } else if (_error != null && _results.isEmpty) {
      children.add(
        _SearchError(message: _error!, onRetry: () => _runSearch(query)),
      );
    } else if (_results.isEmpty && !_searching) {
      children.add(
        _InfoMessage(
          icon: Icons.music_off_rounded,
          text: tr(
            'No se encontraron canciones para «{0}». Prueba con otro título o artista.',
            [query],
          ),
        ),
      );
    } else {
      children.add(
        Row(
          children: [
            Expanded(
              child: Text(
                tr('Resultados'),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 8),
            const MusicBadge.external(),
          ],
        ),
      );
      if (_searching) {
        children.add(const SizedBox(height: 8));
        children.add(const LinearProgressIndicator(minHeight: 2));
      }
      if (_error != null) {
        children.add(const SizedBox(height: 10));
        children.add(
          _SearchError(
            message: _error!,
            onRetry: () => _runSearch(query),
            compact: true,
          ),
        );
      }
      const SizedBox(height: 10);
      for (final track in _results) {
        final selected =
            widget.selected is ItunesMusicSelection &&
            (widget.selected as ItunesMusicSelection).trackId == track.trackId;
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _TrackTile(
              track: track,
              selected: selected,
              onTap: () => _select(track.toSelection()),
            ),
          ),
        );
      }
      children.add(
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            tr(
              'Previews de 30 s en streaming. No se descargan ni se incluyen en el vídeo. Resultados de iTunes Search API.',
            ),
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.35,
            ),
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      children: children,
    );
  }

  List<Widget> _defaultOptions(ThemeData theme, ColorScheme colors) {
    final selected = widget.selected.forCurrentPlatform;
    final localSelected = selected is LocalMusicSelection ? selected : null;
    return [
      if (selected is ItunesMusicSelection) ...[
        _SheetOption(
          leading: _Artwork(
            artworkUrl: selected.artworkUrl,
            size: 44,
            radius: 14,
            placeholderIcon: Icons.music_note_rounded,
          ),
          title: selected.title,
          subtitle: selected.artist,
          selected: true,
          badge: const MusicBadge.external(),
          onTap: () => _select(selected),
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
      if (_search != null) ...[
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.lightbulb_outline_rounded,
              size: 17,
              color: colors.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                tr(
                  'Busca arriba para escuchar un preview de 30 s mientras ves la animación.',
                ),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ],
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

class _TrackTile extends StatelessWidget {
  const _TrackTile({
    required this.track,
    required this.selected,
    required this.onTap,
  });

  final ItunesTrack track;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: selected
          ? colors.primaryContainer.withValues(alpha: .55)
          : colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? colors.primary : colors.outlineVariant,
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Row(
            children: [
              _Artwork(
                artworkUrl: track.artworkUrl,
                size: 52,
                radius: 12,
                placeholderIcon: Icons.music_note_rounded,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      track.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.play_circle_outline_rounded,
                size: 22,
                color: selected ? colors.primary : colors.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Artwork extends StatelessWidget {
  const _Artwork({
    required this.artworkUrl,
    required this.size,
    required this.radius,
    required this.placeholderIcon,
  });

  final String? artworkUrl;
  final double size;
  final double radius;
  final IconData placeholderIcon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final placeholder = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(
        placeholderIcon,
        color: colors.onPrimaryContainer,
        size: size * .48,
      ),
    );
    final url = artworkUrl;
    if (url == null || url.isEmpty) return placeholder;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => placeholder,
      ),
    );
  }
}

class _InfoMessage extends StatelessWidget {
  const _InfoMessage({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 12),
      child: Column(
        children: [
          Icon(icon, size: 34, color: colors.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(
            text,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchError extends StatelessWidget {
  const _SearchError({
    required this.message,
    required this.onRetry,
    this.compact = false,
  });

  final String message;
  final VoidCallback onRetry;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: EdgeInsets.all(compact ? 10 : 16),
      decoration: BoxDecoration(
        color: colors.errorContainer.withValues(alpha: .55),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.cloud_off_rounded, size: 18, color: colors.error),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 4),
                TextButton(
                  onPressed: onRetry,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 30),
                  ),
                  child: Text(tr('Reintentar')),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Short guide shown after exporting a Wrapped that references an iTunes
/// preview, explaining how to add the chosen song inside Instagram or TikTok.
Future<void> showItunesMusicGuide(
  BuildContext context,
  ItunesMusicSelection selection,
) {
  final theme = Theme.of(context);
  final colors = theme.colorScheme;
  Widget step(int number, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            shape: BoxShape.circle,
          ),
          child: Text(
            '$number',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: colors.onPrimaryContainer,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
          ),
        ),
      ],
    ),
  );
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
      title: Text(
        tr('Añade la canción en Instagram o TikTok'),
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w800,
        ),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.primaryContainer.withValues(alpha: .5),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  _Artwork(
                    artworkUrl: selection.artworkUrl,
                    size: 42,
                    radius: 10,
                    placeholderIcon: Icons.music_note_rounded,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          selection.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          selection.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(
              tr(
                'El vídeo se ha exportado sin música. Para usar esta canción al publicarlo:',
              ),
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            step(1, tr('Abre Instagram o TikTok y elige el vídeo exportado.')),
            step(
              2,
              tr('En el paso de edición, pulsa «Música» o «Añadir sonido».'),
            ),
            step(
              3,
              tr('Busca «{0}» de {1} y selecciónala.', [
                selection.title,
                selection.artist,
              ]),
            ),
            step(4, tr('Publica el vídeo con la canción de fondo.')),
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(tr('Entendido')),
        ),
      ],
    ),
  );
}
