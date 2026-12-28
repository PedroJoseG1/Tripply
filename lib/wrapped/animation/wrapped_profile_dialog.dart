import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../l10n/tripply_strings.dart';
import '../video/wrapped_profile.dart';
import '../video/wrapped_video_options.dart';

class WrappedProfileDialog extends StatefulWidget {
  const WrappedProfileDialog({super.key, required this.options});

  final WrappedVideoOptions options;

  @override
  State<WrappedProfileDialog> createState() => _WrappedProfileDialogState();
}

class _WrappedProfileDialogState extends State<WrappedProfileDialog> {
  late String _username = widget.options.profile?.username ?? '';
  late Uint8List? _avatar = widget.options.profile?.avatar;
  bool _picking = false;
  bool _failed = false;

  Future<void> _pickPhoto() async {
    setState(() {
      _picking = true;
      _failed = false;
    });
    try {
      final file = await FilePicker.pickFile(type: FileType.image);
      if (file == null || !mounted) return;
      final thumbnail = await _thumbnail(await file.readAsBytes());
      if (mounted) setState(() => _avatar = thumbnail);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<Uint8List> _thumbnail(Uint8List bytes) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (width, height) {
        if (width <= 320 && height <= 320) return const ui.TargetImageSize();
        return width >= height
            ? const ui.TargetImageSize(width: 320)
            : const ui.TargetImageSize(height: 320);
      },
    );
    try {
      final image = (await codec.getNextFrame()).image;
      try {
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        if (png == null) throw StateError('Invalid image');
        return png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
      } finally {
        image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }

  void _save() {
    final current = widget.options.profile;
    final profile = current?.username == _username && current?.avatar == _avatar
        ? current
        : WrappedProfile(username: _username, avatar: _avatar!);
    Navigator.pop(context, widget.options.withProfile(profile));
  }

  @override
  Widget build(BuildContext context) {
    final avatar = _avatar;
    final valid = _username.isNotEmpty && !RegExp(r'[\s@]').hasMatch(_username);
    return AlertDialog(
      title: Text(tr('Perfil del Wrapped')),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 46,
            backgroundImage: avatar == null ? null : MemoryImage(avatar),
            child: avatar == null
                ? const Icon(Icons.person_outline, size: 44)
                : null,
          ),
          TextButton.icon(
            onPressed: _picking ? null : _pickPhoto,
            icon: const Icon(Icons.photo_library_outlined),
            label: Text(
              avatar == null
                  ? tr('Elegir foto de la galería')
                  : tr('Cambiar foto'),
            ),
          ),
          if (_picking) const LinearProgressIndicator(),
          if (_failed)
            Text(
              tr('No se pudo leer la foto. Elige otra.'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const SizedBox(height: 12),
          TextFormField(
            initialValue: _username,
            maxLength: 31,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: tr('Nombre de usuario'),
              errorText: _username.isNotEmpty && !valid
                  ? tr('Escribe tu usuario sin espacios ni @.')
                  : null,
            ),
            onChanged: (value) => setState(() {
              _username = value.trim().replaceFirst(RegExp(r'^@'), '');
            }),
          ),
        ],
      ),
      actions: [
        if (widget.options.profile != null)
          TextButton(
            onPressed: _picking
                ? null
                : () =>
                      Navigator.pop(context, widget.options.withProfile(null)),
            child: Text(tr('Quitar perfil')),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancelar')),
        ),
        FilledButton(
          onPressed: valid && avatar != null && !_picking ? _save : null,
          child: Text(tr('Guardar')),
        ),
      ],
    );
  }
}
