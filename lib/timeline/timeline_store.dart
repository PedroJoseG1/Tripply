import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'timeline_history.dart';
import '../l10n/tripply_strings.dart';

class TimelineStore {
  Future<File> _file() async {
    final directory = await getApplicationSupportDirectory();
    return File('${directory.path}/google_timeline_v1.json');
  }

  Future<TimelineHistory?> load() async {
    final file = await _file();
    if (!await file.exists()) return null;
    return compute(TimelineHistory.decode, await file.readAsString());
  }

  Future<TimelineHistory?> importFromPicker() async {
    final picked = await FilePicker.pickFile(
      dialogTitle: tr('Importar Cronología de Google Maps'),
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (picked == null) return null;
    return _importBytes(await picked.readAsBytes());
  }

  Future<TimelineHistory> importFromSharedFile(String path) async {
    final file = File(path);
    try {
      return await _importBytes(await file.readAsBytes());
    } finally {
      if (await file.exists()) await file.delete();
    }
  }

  Future<TimelineHistory> _importBytes(Uint8List bytes) async {
    final history = await compute(parseTimelineBytes, bytes);
    final target = await _file();
    await target.parent.create(recursive: true);
    final temporary = File('${target.path}.tmp');
    try {
      await temporary.writeAsString(
        await compute(_encode, history),
        flush: true,
      );
      await temporary.rename(target.path);
    } finally {
      if (await temporary.exists()) await temporary.delete();
    }
    return history;
  }

  Future<void> remove() async {
    final file = await _file();
    if (await file.exists()) await file.delete();
  }
}

String _encode(TimelineHistory history) => history.encode();
