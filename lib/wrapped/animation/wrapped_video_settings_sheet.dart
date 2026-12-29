import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/tripply_theme.dart';
import '../../trips/photo_thumbnail.dart';
import '../travel_wrapped.dart';
import '../video/watermark_purchase.dart';
import '../video/wrapped_video_format.dart';
import '../video/wrapped_video_options.dart';
import '../video/wrapped_video_preferences.dart';
import '../video/wrapped_video_style.dart';
import '../video/wrapped_video_theme.dart';
import '../wrapped_style_preferences_sheet.dart';
import '../../l10n/tripply_strings.dart';

/// Bottom sheet to edit cover title, cover photo and visual theme with live
/// updates in the animation preview.
class WrappedVideoSettingsSheet extends StatefulWidget {
  const WrappedVideoSettingsSheet({
    super.key,
    required this.wrapped,
    required this.initialOptions,
    required this.onChanged,
    this.preferencesStore,
  });

  final TravelWrapped wrapped;
  final WrappedVideoOptions initialOptions;
  final ValueChanged<WrappedVideoOptions> onChanged;
  final WrappedVideoPreferencesStore? preferencesStore;

  @override
  State<WrappedVideoSettingsSheet> createState() =>
      _WrappedVideoSettingsSheetState();
}

class _WrappedVideoSettingsSheetState extends State<WrappedVideoSettingsSheet> {
  late final TextEditingController _titleController;
  late WrappedVideoOptions _options;
  late final List<String> _photoIds;
  late final WrappedVideoPreferencesStore _preferencesStore =
      widget.preferencesStore ?? WrappedVideoPreferencesStore();
  WrappedVideoPreferences _preferences = const WrappedVideoPreferences();
  bool _preferencesLoaded = false;

  @override
  void initState() {
    super.initState();
    _options = widget.initialOptions.sanitizedFor(widget.wrapped);
    _photoIds = wrappedPhotoIds(widget.wrapped);
    _titleController = TextEditingController(
      text: _options.titleOrDefault(widget.wrapped.year),
    );
    unawaited(_loadPreferences());
  }

  Future<void> _loadPreferences() async {
    final loaded = await _preferencesStore.load();
    if (!mounted) return;
    setState(() {
      _preferences = loaded;
      _preferencesLoaded = true;
    });
  }

  void _updatePreferences(WrappedVideoPreferences next) {
    if (next == _preferences) return;
    setState(() => _preferences = next);
    unawaited(_preferencesStore.save(next));
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  void _update(WrappedVideoOptions next) {
    if (next == _options) return;
    setState(() => _options = next);
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final media = MediaQuery.of(context);
    final maxHeight = math.min(
      media.size.height * .9,
      media.size.height - media.viewInsets.bottom - 24,
    );
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SizedBox(
        height: math.max(280, maxHeight),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 8, 8),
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
                      Icons.tune_rounded,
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
                          tr('Personalizar vídeo'),
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tr(
                            'Estilo, portada, tema y formato. Se aplica igual en la vista previa y en el MP4.',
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
                children: [
                  _SectionTitle(text: tr('PORTADA')),
                  const SizedBox(height: 8),
                  TextField(
                    key: const ValueKey('video-title-field'),
                    controller: _titleController,
                    maxLength: WrappedVideoOptions.maxTitleLength,
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(
                        WrappedVideoOptions.maxTitleLength,
                      ),
                    ],
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (value) {
                      _update(_options.withTitle(value));
                    },
                    decoration: InputDecoration(
                      labelText: tr('Título de la portada'),
                      helperText: tr(
                        'Por defecto: Mi {0}. Si lo dejas vacío se usará ese título.',
                        [widget.wrapped.year],
                      ),
                      helperMaxLines: 2,
                      counterText: '',
                      prefixIcon: const Icon(Icons.title_rounded),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    tr('Foto de portada'),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_photoIds.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: colors.outlineVariant),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            size: 18,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              tr(
                                'Este Wrapped no tiene fotos disponibles; se usará una portada con el tema elegido.',
                              ),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    SizedBox(
                      height: 148,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _photoIds.length + 1,
                        separatorBuilder: (_, _) => const SizedBox(width: 10),
                        itemBuilder: (context, index) {
                          if (index == 0) {
                            return _CoverTile(
                              key: const ValueKey('cover-photo-auto'),
                              selected: _options.coverPhotoId == null,
                              label: tr('Automática'),
                              onTap: () =>
                                  _update(_options.withCoverPhoto(null)),
                              preview: Container(
                                decoration: BoxDecoration(
                                  gradient: TripplyPalette.heroGradient,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: const Icon(
                                  Icons.auto_awesome_rounded,
                                  color: Colors.white,
                                  size: 28,
                                ),
                              ),
                            );
                          }
                          final photoId = _photoIds[index - 1];
                          final selected = _options.coverPhotoId == photoId;
                          return _CoverTile(
                            key: ValueKey('cover-photo-$photoId'),
                            selected: selected,
                            label: tr('Foto {0}', [index.clamp(1, 99)]),
                            onTap: () =>
                                _update(_options.withCoverPhoto(photoId)),
                            preview: PhotoThumbnail(id: photoId, size: 220),
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 20),
                  _SectionTitle(text: tr('TEMA VISUAL')),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < wrappedVideoThemes.length; i++) ...[
                        if (i > 0) const SizedBox(width: 10),
                        Expanded(
                          child: _ThemeTile(
                            key: ValueKey(
                              'video-theme-${wrappedVideoThemes[i].id}',
                            ),
                            theme: wrappedVideoThemes[i],
                            selected:
                                _options.themeId == wrappedVideoThemes[i].id,
                            onTap: () => _update(
                              _options.withTheme(wrappedVideoThemes[i].id),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: colors.primaryContainer,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.palette_outlined,
                            size: 18,
                            color: colors.onPrimaryContainer,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _options.theme.name,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _options.theme.description,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  _SectionTitle(text: tr('FORMATO')),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < wrappedVideoFormats.length; i++) ...[
                        if (i > 0) const SizedBox(width: 10),
                        Expanded(
                          child: _FormatTile(
                            key: ValueKey(
                              'video-format-${wrappedVideoFormats[i].id}',
                            ),
                            format: wrappedVideoFormats[i],
                            selected:
                                _options.formatId == wrappedVideoFormats[i].id,
                            onTap: () => _update(
                              _options.withFormat(wrappedVideoFormats[i].id),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 20),
                  _SectionTitle(text: tr('MARCA DE AGUA')),
                  const SizedBox(height: 10),
                  const WatermarkSettings(),
                  const SizedBox(height: 20),
                  _SectionTitle(text: tr('ESTILO DE VÍDEO')),
                  const SizedBox(height: 10),
                  for (var i = 0; i < wrappedVideoStyles.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    _StyleTile(
                      key: ValueKey('video-style-${wrappedVideoStyles[i].id}'),
                      style: wrappedVideoStyles[i],
                      selected: _options.styleId == wrappedVideoStyles[i].id,
                      onTap: () =>
                          _update(_options.withStyle(wrappedVideoStyles[i].id)),
                    ),
                  ],
                  const SizedBox(height: 20),
                  _SectionTitle(text: tr('ESTILO DE MAPA')),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (
                        var i = 0;
                        i < wrappedVideoMapStyles.length;
                        i++
                      ) ...[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(
                          child: _MapStyleTile(
                            key: ValueKey(
                              'map-style-${wrappedVideoMapStyles[i].id}',
                            ),
                            mapStyle: wrappedVideoMapStyles[i],
                            selected:
                                _options.mapStyleId ==
                                wrappedVideoMapStyles[i].id,
                            onTap: () => _update(
                              _options.withMapStyle(
                                wrappedVideoMapStyles[i].id,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 20),
                  _SectionTitle(text: tr('AL GENERAR UN NUEVO WRAPPED')),
                  const SizedBox(height: 10),
                  if (_preferencesLoaded)
                    WrappedStylePreferencesSection(
                      preferences: _preferences,
                      onChanged: _updatePreferences,
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        tr('Cargando preferencias…'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class WatermarkSettings extends StatelessWidget {
  const WatermarkSettings({super.key, this.forExport = false});

  final bool forExport;

  @override
  Widget build(BuildContext context) {
    final purchase = WatermarkPurchase.instance;
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: purchase,
      builder: (context, _) {
        final price = purchase.price;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (purchase.owned)
              SwitchListTile(
                key: const ValueKey('watermark-visible'),
                contentPadding: EdgeInsets.zero,
                title: Text(tr('Mostrar Made With Tripply')),
                subtitle: Text(tr('Se aplica a todos tus vídeos.')),
                value: purchase.showWatermark,
                onChanged: purchase.setVisible,
              )
            else ...[
              if (price != null) ...[
                Text(
                  price,
                  key: const ValueKey('watermark-price'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineLarge?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
              ],
              Text(
                forExport
                    ? tr(
                        'Pago único para crear todos tus Wrapped sin marca de agua y sin ver este anuncio.',
                      )
                    : tr(
                        'Pago único para quitar la marca de agua de todos tus vídeos.',
                      ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                key: const ValueKey('watermark-buy'),
                onPressed: purchase.busy || purchase.pending || price == null
                    ? null
                    : purchase.buy,
                icon: const Icon(Icons.auto_fix_high_outlined),
                label: Text(
                  forExport ? tr('Comprar y crear Wrapped') : tr('Comprar'),
                ),
              ),
              TextButton(
                key: const ValueKey('watermark-restore'),
                onPressed: purchase.busy ? null : purchase.restore,
                child: Text(tr('Restaurar compra')),
              ),
            ],
            if (purchase.busy)
              const LinearProgressIndicator(minHeight: 3)
            else if (purchase.pending || purchase.message != null)
              Text(
                purchase.pending
                    ? tr('Compra pendiente de confirmación por la tienda.')
                    : purchase.message!,
                style: theme.textTheme.bodySmall,
              ),
          ],
        );
      },
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
      style: theme.textTheme.labelSmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.1,
      ),
    );
  }
}

class _StyleTile extends StatelessWidget {
  const _StyleTile({
    super.key,
    required this.style,
    required this.selected,
    required this.onTap,
  });

  final WrappedVideoStyle style;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final appTheme = Theme.of(context);
    final colors = appTheme.colorScheme;
    final previewTheme = wrappedVideoThemeById(style.recommendedThemeId);
    final previewMap = wrappedVideoMapStyleById(style.recommendedMapStyleId);
    final icon = switch (style.layout) {
      WrappedVideoPhotoLayout.fullscreen => Icons.movie_filter_rounded,
      WrappedVideoPhotoLayout.polaroid => Icons.photo_library_rounded,
      WrappedVideoPhotoLayout.splitMapPhoto => Icons.map_rounded,
    };
    return Material(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? colors.primary : colors.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 66,
                height: 66,
                decoration: BoxDecoration(
                  gradient: previewTheme.backgroundGradient,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Icon(icon, color: previewTheme.accent, size: 26),
                    ),
                    Positioned(
                      left: 6,
                      right: 6,
                      bottom: 7,
                      child: Container(
                        height: 5,
                        decoration: BoxDecoration(
                          color: previewMap.land,
                          borderRadius: BorderRadius.circular(3),
                          border: Border.all(
                            color: previewMap.shore.withValues(alpha: .7),
                            width: .8,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      style.name,
                      style: appTheme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: selected ? colors.primary : colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      style.description,
                      style: appTheme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: selected ? colors.primary : colors.outline,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MapStyleTile extends StatelessWidget {
  const _MapStyleTile({
    super.key,
    required this.mapStyle,
    required this.selected,
    required this.onTap,
  });

  final WrappedVideoMapStyle mapStyle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final appTheme = Theme.of(context);
    final colors = appTheme.colorScheme;
    return Material(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? colors.primary : colors.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 56,
                decoration: BoxDecoration(
                  color: mapStyle.ocean,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Stack(
                  children: [
                    Positioned(
                      left: 12,
                      top: 16,
                      child: Container(
                        width: 44,
                        height: 24,
                        decoration: BoxDecoration(
                          color: mapStyle.land,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: mapStyle.shore, width: 1),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 12,
                      bottom: 12,
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: mapStyle.ocean,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: mapStyle.routeBase.withValues(alpha: .9),
                            width: 1.4,
                          ),
                        ),
                      ),
                    ),
                    if (selected)
                      Positioned(
                        top: 4,
                        right: 4,
                        child: Icon(
                          Icons.check_circle_rounded,
                          color: mapStyle.shore,
                          size: 16,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                mapStyle.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: appTheme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: selected ? colors.primary : colors.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CoverTile extends StatelessWidget {
  const _CoverTile({
    super.key,
    required this.selected,
    required this.label,
    required this.onTap,
    required this.preview,
  });

  final bool selected;
  final String label;
  final VoidCallback onTap;
  final Widget preview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SizedBox(
      width: 86,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              height: 110,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: selected ? colors.primary : colors.outlineVariant,
                  width: selected ? 2.4 : 1.2,
                ),
                color: colors.surfaceContainerHigh,
              ),
              padding: const EdgeInsets.all(4),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(13),
                    child: preview,
                  ),
                  if (selected)
                    Positioned(
                      top: 4,
                      right: 4,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: colors.primary,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: const Icon(
                          Icons.check_rounded,
                          color: Colors.white,
                          size: 13,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: selected ? colors.primary : colors.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ThemeTile extends StatelessWidget {
  const _ThemeTile({
    super.key,
    required this.theme,
    required this.selected,
    required this.onTap,
  });

  final WrappedVideoTheme theme;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final appTheme = Theme.of(context);
    final colors = appTheme.colorScheme;
    return Material(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? colors.primary : colors.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              Container(
                height: 74,
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: theme.backgroundGradient,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Stack(
                  children: [
                    Positioned(
                      top: -18,
                      right: -18,
                      child: Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: theme.accent.withValues(alpha: .35),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    Positioned(
                      left: 8,
                      bottom: 8,
                      child: Text(
                        'Aa',
                        style: TextStyle(
                          fontFamily: theme.displayFontFamily,
                          fontSize: 28,
                          fontWeight: theme.titleWeight,
                          color: theme.textPrimary,
                          height: 1,
                        ),
                      ),
                    ),
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        width: 22,
                        height: 6,
                        decoration: BoxDecoration(
                          color: theme.accent,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                    if (selected)
                      Positioned(
                        top: 4,
                        right: 4,
                        child: Icon(
                          Icons.check_circle_rounded,
                          color: theme.accent,
                          size: 18,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                theme.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: appTheme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: selected ? colors.primary : colors.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FormatTile extends StatelessWidget {
  const _FormatTile({
    super.key,
    required this.format,
    required this.selected,
    required this.onTap,
  });

  final WrappedVideoFormat format;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final appTheme = Theme.of(context);
    final colors = appTheme.colorScheme;
    final icon = switch (format.id) {
      'square' => Icons.crop_square_rounded,
      'landscape' => Icons.landscape_rounded,
      _ => Icons.smartphone_rounded,
    };
    return Material(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? colors.primary : colors.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              SizedBox(
                height: 52,
                child: Center(
                  child: AspectRatio(
                    aspectRatio: format.aspectRatio,
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: TripplyPalette.heroGradient,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Icon(icon, color: Colors.white, size: 20),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                format.aspectLabel,
                style: appTheme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: selected ? colors.primary : colors.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                format.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: appTheme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
