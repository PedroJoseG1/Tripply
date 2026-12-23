import 'package:flutter/material.dart';

import 'place_resolver.dart';
import 'trip.dart';

class TripForm extends StatefulWidget {
  const TripForm({super.key, this.trip, this.wrappedYear});

  final Trip? trip;
  final int? wrappedYear;

  @override
  State<TripForm> createState() => _TripFormState();
}

class _TripFormState extends State<TripForm> {
  final _formKey = GlobalKey<FormState>();
  late final _destination = TextEditingController(
    text: widget.trip?.destination,
  );
  late final _origin = TextEditingController(text: widget.trip?.origin);
  late DateTime _start = DateUtils.dateOnly(
    widget.trip?.startDate ??
        (widget.wrappedYear != null && widget.wrappedYear != DateTime.now().year
            ? DateTime(widget.wrappedYear!)
            : DateTime.now()),
  );
  late DateTime _end = DateUtils.dateOnly(widget.trip?.endDate ?? _start);
  bool _saving = false;

  @override
  void dispose() {
    _destination.dispose();
    _origin.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool start}) async {
    final selected = await showDatePicker(
      context: context,
      initialDate: start ? _start : _end,
      firstDate: start ? DateTime(1900) : _start,
      lastDate: DateTime.now(),
    );
    if (selected == null || !mounted) return;
    setState(() {
      if (start) {
        _start = selected;
        if (_end.isBefore(_start)) _end = _start;
      } else {
        _end = selected;
      }
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() => _saving = true);

    final destination = _destination.text.trim();
    final origin = _origin.text.trim();
    final previous = widget.trip;
    var stops = previous?.stops ?? <GeoPoint>[];
    var originPoint = previous?.originPoint;
    final resolver = PlaceResolver();

    if ((previous?.source != TripSource.gallery ||
            (previous?.photoIds.isEmpty == true &&
                previous?.timelinePhotoCount == 0)) &&
        (stops.isEmpty || previous?.destination != destination)) {
      final point = await resolver.coordinatesFor(destination);
      stops = point == null ? [] : [point];
    }
    if (previous?.origin != origin ||
        (origin.isNotEmpty && originPoint == null)) {
      originPoint = await resolver.coordinatesFor(origin);
    }

    if (!mounted) return;
    Navigator.of(context).pop(
      Trip(
        id: previous?.id ?? 'manual-${DateTime.now().microsecondsSinceEpoch}',
        destination: destination,
        origin: origin,
        startDate: _start,
        endDate: _end,
        source: previous?.source ?? TripSource.manual,
        originPoint: originPoint,
        stops: stops,
        photoIds: previous?.photoIds ?? [],
        confirmedPhotos: previous?.confirmedPhotos ?? [],
        albumName: previous?.albumName,
        albumPhotoIds: previous?.albumPhotoIds ?? [],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.trip == null ? 'Nuevo viaje' : 'Editar viaje'),
        ),
        body: SafeArea(
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                TextFormField(
                  controller: _destination,
                  enabled: !_saving,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Destino',
                    hintText: 'Ej. Lisboa, Portugal',
                    prefixIcon: Icon(Icons.location_on_outlined),
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Introduce el destino de tu viaje.'
                      : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _origin,
                  enabled: !_saving,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Origen (opcional)',
                    hintText: 'Ej. Madrid, España',
                    prefixIcon: Icon(Icons.my_location_outlined),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 24),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.calendar_today_outlined),
                  title: const Text('Fecha de inicio'),
                  subtitle: Text(localizations.formatMediumDate(_start)),
                  trailing: const Icon(Icons.chevron_right),
                  enabled: !_saving,
                  onTap: () => _pickDate(start: true),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event_outlined),
                  title: const Text('Fecha de fin'),
                  subtitle: Text(localizations.formatMediumDate(_end)),
                  trailing: const Icon(Icons.chevron_right),
                  enabled: !_saving,
                  onTap: () => _pickDate(start: false),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check),
                  label: Text(_saving ? 'Guardando…' : 'Guardar viaje'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
