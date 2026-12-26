import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'wrapped_video_options.dart';

/// Stores per-Wrapped video customization in a sidecar JSON file inside the
/// app sandbox. Existing stores and shared preferences are left untouched.
class WrappedVideoOptionsStore {
  WrappedVideoOptionsStore({Future<Directory> Function()? directoryProvider})
    : _directoryProvider =
          directoryProvider ?? getApplicationDocumentsDirectory;

  static const folderName = 'wrapped_video_settings';

  final Future<Directory> Function() _directoryProvider;

  Future<File> _fileFor(String wrappedId) async {
    final root = await _directoryProvider();
    final directory = Directory('${root.path}/$folderName');
    final safeId = wrappedId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return File('${directory.path}/$safeId.json');
  }

  Future<WrappedVideoOptions> load(String wrappedId) async {
    try {
      final file = await _fileFor(wrappedId);
      if (!await file.exists()) return const WrappedVideoOptions();
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const WrappedVideoOptions();
      return WrappedVideoOptions.fromJson(decoded.cast<String, dynamic>());
    } catch (_) {
      return const WrappedVideoOptions();
    }
  }

  Future<void> save(String wrappedId, WrappedVideoOptions options) async {
    try {
      final file = await _fileFor(wrappedId);
      await file.parent.create(recursive: true);
      final staging = File(
        '${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
      );
      await staging.writeAsString(jsonEncode(options.toJson()), flush: true);
      try {
        await staging.rename(file.path);
      } catch (_) {
        if (await file.exists()) {
          await file.delete();
          await staging.rename(file.path);
        } else {
          rethrow;
        }
      }
    } catch (_) {
      // Saving customization is best-effort.
    }
  }
}
