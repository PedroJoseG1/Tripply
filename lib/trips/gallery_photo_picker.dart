import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

import '../theme/tripply_empty_state.dart';
import 'photo_thumbnail.dart';
import '../l10n/tripply_strings.dart';

const _galleryPermission = PermissionRequestOption(
  androidPermission: AndroidPermission(
    type: RequestType.image,
    mediaLocation: false,
  ),
);

Future<List<String>?> pickGalleryPhotos(
  BuildContext context, {
  Set<String> alreadyInTrip = const {},
}) {
  return Navigator.of(context).push<List<String>>(
    MaterialPageRoute(
      builder: (_) => GalleryPhotoPickerPage(alreadyInTrip: alreadyInTrip),
    ),
  );
}

/// Simple multi-select grid over the device gallery used to add extra photos to
/// a trip. It uses the system photo picker permissions already used by Tripply.
class GalleryPhotoPickerPage extends StatefulWidget {
  const GalleryPhotoPickerPage({super.key, this.alreadyInTrip = const {}});

  final Set<String> alreadyInTrip;

  @override
  State<GalleryPhotoPickerPage> createState() => _GalleryPhotoPickerPageState();
}

class _GalleryPhotoPickerPageState extends State<GalleryPhotoPickerPage> {
  static const _pageSize = 60;

  final _scroll = ScrollController();
  final _selected = <String>{};
  final _assets = <AssetEntity>[];
  int _total = 0;
  int _page = 0;
  bool _loading = true;
  bool _loadingMore = false;
  bool _denied = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _denied = false;
      _failed = false;
    });
    try {
      final permission = await PhotoManager.requestPermissionExtend(
        requestOption: _galleryPermission,
      );
      if (!permission.hasAccess && !permission.isLimited) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _denied = true;
        });
        return;
      }
      final total = await PhotoManager.getAssetCount(type: RequestType.image);
      final assets = total == 0
          ? <AssetEntity>[]
          : await PhotoManager.getAssetListPaged(
              page: 0,
              pageCount: _pageSize,
              type: RequestType.image,
            );
      if (!mounted) return;
      setState(() {
        _total = total;
        _assets
          ..clear()
          ..addAll(assets);
        _page = 1;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _onScroll() {
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 320) {
      _loadMore();
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || _assets.length >= _total) return;
    setState(() => _loadingMore = true);
    try {
      final assets = await PhotoManager.getAssetListPaged(
        page: _page,
        pageCount: _pageSize,
        type: RequestType.image,
      );
      if (!mounted) return;
      setState(() {
        _page++;
        _assets.addAll(
          assets.where((asset) => !_assets.any((item) => item.id == asset.id)),
        );
        _loadingMore = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _toggle(String id) {
    if (widget.alreadyInTrip.contains(id)) return;
    setState(() {
      if (!_selected.remove(id)) _selected.add(id);
    });
  }

  void _confirm() {
    if (_selected.isEmpty) return;
    Navigator.of(context).pop(_selected.toList(growable: false));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Añadir fotos'))),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: _buildBody(theme, colors),
          ),
        ),
      ),
      bottomNavigationBar: _assets.isEmpty
          ? null
          : SafeArea(
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                    child: FilledButton.icon(
                      onPressed: _selected.isEmpty ? null : _confirm,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(54),
                      ),
                      icon: const Icon(Icons.check_rounded),
                      label: Text(
                        _selected.isEmpty
                            ? tr('Selecciona fotos')
                            : tr('Añadir {0} {1}', [
                                _selected.length,
                                _selected.length == 1
                                    ? tr('foto')
                                    : tr('fotos'),
                              ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildBody(ThemeData theme, ColorScheme colors) {
    if (_loading) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(
            tr('Cargando fotos…'),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      );
    }
    if (_denied) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: TripplyEmptyState(
          icon: Icons.lock_outline_rounded,
          title: tr('Permiso de galería necesario'),
          message: tr(
            'Para añadir fotos de tu galería a este viaje, permite el acceso a las fotos en Ajustes.',
          ),
          actionLabel: tr('Abrir Ajustes'),
          onAction: () async {
            try {
              await PhotoManager.openSetting();
            } catch (_) {
              // The system settings screen may not be available.
            }
          },
          secondaryLabel: tr('Volver'),
          onSecondary: () => Navigator.of(context).maybePop(),
        ),
      );
    }
    if (_failed) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: TripplyEmptyState(
          icon: Icons.cloud_off_rounded,
          title: tr('No se pudieron cargar las fotos'),
          message: tr(
            'Comprueba los permisos de la galería e inténtalo de nuevo.',
          ),
          actionLabel: tr('Reintentar'),
          onAction: _load,
          secondaryLabel: tr('Volver'),
          onSecondary: () => Navigator.of(context).maybePop(),
        ),
      );
    }
    if (_assets.isEmpty) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: TripplyEmptyState(
          icon: Icons.photo_library_outlined,
          title: tr('No hay fotos en tu galería'),
          message: tr(
            'Guarda alguna foto en el dispositivo y vuelve a intentarlo para añadirla al viaje.',
          ),
          actionLabel: tr('Reintentar'),
          onAction: _load,
          secondaryLabel: tr('Volver'),
          onSecondary: () => Navigator.of(context).maybePop(),
        ),
      );
    }
    return Column(
      children: [
        Expanded(
          child: GridView.builder(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
            ),
            itemCount: _assets.length,
            itemBuilder: (context, index) {
              final asset = _assets[index];
              return _GalleryPickerTile(
                key: ValueKey('gallery-photo-${asset.id}'),
                id: asset.id,
                selected: _selected.contains(asset.id),
                alreadyAdded: widget.alreadyInTrip.contains(asset.id),
                onTap: () => _toggle(asset.id),
              );
            },
          ),
        ),
        if (_loadingMore)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: LinearProgressIndicator(minHeight: 2),
          ),
      ],
    );
  }
}

class _GalleryPickerTile extends StatelessWidget {
  const _GalleryPickerTile({
    super.key,
    required this.id,
    required this.selected,
    required this.alreadyAdded,
    required this.onTap,
  });

  final String id;
  final bool selected;
  final bool alreadyAdded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final borderRadius = BorderRadius.circular(16);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          border: Border.all(
            color: selected ? colors.primary : colors.outlineVariant,
            width: selected ? 3 : 1,
          ),
        ),
        padding: const EdgeInsets.all(2),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(13),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Opacity(
                opacity: alreadyAdded ? .5 : 1,
                child: PhotoThumbnail(id: id, size: 300),
              ),
              if (alreadyAdded)
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: .62),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      tr('Ya añadida'),
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                )
              else
                Positioned(
                  top: 6,
                  right: 6,
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: selected
                          ? colors.primary
                          : Colors.black.withValues(alpha: .35),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: Icon(
                      selected ? Icons.check_rounded : Icons.add_rounded,
                      color: Colors.white,
                      size: 16,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
