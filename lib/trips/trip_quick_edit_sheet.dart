import 'package:flutter/material.dart';

import 'trip.dart';
import '../l10n/tripply_strings.dart';

class TripQuickEditResult {
  const TripQuickEditResult.save(this.trip) : delete = false;
  const TripQuickEditResult.delete() : trip = null, delete = true;

  final Trip? trip;
  final bool delete;
}

Future<TripQuickEditResult?> showTripQuickEditSheet(
  BuildContext context, {
  required Trip trip,
}) => showModalBottomSheet<TripQuickEditResult>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _TripQuickEditSheet(trip: trip),
);

class _TripQuickEditSheet extends StatefulWidget {
  const _TripQuickEditSheet({required this.trip});

  final Trip trip;

  @override
  State<_TripQuickEditSheet> createState() => _TripQuickEditSheetState();
}

class _TripQuickEditSheetState extends State<_TripQuickEditSheet> {
  late final TextEditingController _destination;
  late DateTime _start;
  late DateTime _end;
  String? _error;

  @override
  void initState() {
    super.initState();
    _destination = TextEditingController(text: widget.trip.destination);
    _start = widget.trip.startDate;
    _end = widget.trip.endDate;
  }

  @override
  void dispose() {
    _destination.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool start}) async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: start ? _start : _end,
      firstDate: DateTime(1900),
      lastDate: now,
    );
    if (selected == null || !mounted) return;
    setState(() {
      if (start) {
        _start = selected;
        if (_end.isBefore(_start)) _end = _start;
      } else {
        _end = selected.isBefore(_start) ? _start : selected;
      }
    });
  }

  void _save() {
    final destination = _destination.text.trim();
    if (destination.isEmpty) {
      setState(() => _error = tr('Escribe un destino.'));
      return;
    }
    Navigator.of(context).pop(
      TripQuickEditResult.save(
        widget.trip.withDetails(
          destination: destination,
          startDate: _start,
          endDate: _end,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final media = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tr('Corregir viaje'),
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: tr('Cerrar'),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                key: const ValueKey('quick-edit-destination'),
                controller: _destination,
                textCapitalization: TextCapitalization.words,
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                decoration: InputDecoration(
                  labelText: tr('Destino'),
                  errorText: _error,
                  prefixIcon: const Icon(Icons.place_outlined),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const ValueKey('quick-edit-start'),
                      onPressed: () => _pickDate(start: true),
                      icon: const Icon(Icons.calendar_today_rounded, size: 18),
                      label: Text(
                        '${_start.day}/${_start.month}/${_start.year}',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const ValueKey('quick-edit-end'),
                      onPressed: () => _pickDate(start: false),
                      icon: const Icon(Icons.calendar_today_rounded, size: 18),
                      label: Text('${_end.day}/${_end.month}/${_end.year}'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  TextButton.icon(
                    key: const ValueKey('quick-edit-delete'),
                    onPressed: () => Navigator.of(
                      context,
                    ).pop(const TripQuickEditResult.delete()),
                    style: TextButton.styleFrom(foregroundColor: colors.error),
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: Text(tr('Borrar')),
                  ),
                  const Spacer(),
                  FilledButton.icon(
                    key: const ValueKey('quick-edit-save'),
                    onPressed: _save,
                    icon: const Icon(Icons.check_rounded),
                    label: Text(tr('Guardar')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
