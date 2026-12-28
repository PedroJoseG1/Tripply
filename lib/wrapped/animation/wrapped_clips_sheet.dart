import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../l10n/tripply_strings.dart';
import '../travel_wrapped.dart';
import '../video/wrapped_clip.dart';
import '../video/wrapped_clip_store.dart';
import 'journey_renderer.dart' show formatTripDates;

class WrappedClipsSheet extends StatefulWidget {
  const WrappedClipsSheet({
    super.key,
    required this.wrapped,
    required this.clips,
    required this.onChanged,
  });

  final TravelWrapped wrapped;
  final Map<String, WrappedClip> clips;
  final ValueChanged<Map<String, WrappedClip>> onChanged;

  @override
  State<WrappedClipsSheet> createState() => _WrappedClipsSheetState();
}

class _WrappedClipsSheetState extends State<WrappedClipsSheet> {
  static const _store = WrappedClipStore();
  late final _clips = Map.of(widget.clips);
  String? _busyTrip;
  String? _error;

  Future<void> _change(String tripId, {bool remove = false}) async {
    if (_busyTrip != null) return;
    setState(() {
      _busyTrip = tripId;
      _error = null;
    });
    try {
      if (remove) {
        await _store.remove(widget.wrapped.id, tripId);
        _clips.remove(tripId);
      } else {
        final file = await FilePicker.pickFile(type: FileType.video);
        if (file == null || !mounted) return;
        final path = file.path;
        if (path == null || path.isEmpty) throw const FormatException();
        _clips[tripId] = await _store.importVideo(
          widget.wrapped.id,
          tripId,
          path,
        );
      }
      widget.onChanged(Map.unmodifiable(_clips));
    } catch (_) {
      _error = tr('No se pudo actualizar el clip. Inténtalo de nuevo.');
    } finally {
      if (mounted) setState(() => _busyTrip = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final busy = _busyTrip != null;
    return PopScope(
      canPop: !busy,
      child: SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          children: [
            Text(tr('Clips de vídeo'), style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              tr(
                'Elige un vídeo por viaje. Se mostrarán los primeros 2 segundos sin sonido después de las fotos.',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            for (final trip in widget.wrapped.trips) ...[
              const Divider(height: 24),
              Text(trip.destination, style: theme.textTheme.titleMedium),
              Text(formatTripDates(trip.startDate, trip.endDate)),
              const SizedBox(height: 8),
              if (_busyTrip == trip.id)
                const LinearProgressIndicator()
              else
                Row(
                  children: [
                    if (_clips[trip.id] case final clip?) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.memory(
                          clip.frames.first,
                          width: 52,
                          height: 52,
                          fit: BoxFit.cover,
                          cacheWidth: 120,
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: busy ? null : () => _change(trip.id),
                        icon: const Icon(Icons.video_library_outlined),
                        label: Text(
                          _clips.containsKey(trip.id)
                              ? tr('Cambiar vídeo')
                              : tr('Añadir vídeo'),
                        ),
                      ),
                    ),
                    if (_clips.containsKey(trip.id))
                      IconButton(
                        tooltip: tr('Quitar'),
                        icon: const Icon(Icons.delete_outline),
                        onPressed: busy
                            ? null
                            : () => _change(trip.id, remove: true),
                      ),
                  ],
                ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: busy ? null : () => Navigator.pop(context),
              child: Text(tr('Cerrar')),
            ),
          ],
        ),
      ),
    );
  }
}
