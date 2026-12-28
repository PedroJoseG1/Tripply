import 'dart:convert';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'travel_wrapped.dart';
import 'video/wrapped_files.dart';

class WrappedStore {
  static const _key = 'tripply.wrappeds.v1';

  final SharedPreferencesAsync _preferences = SharedPreferencesAsync();
  Future<void> _pendingWrite = Future.value();

  Future<List<TravelWrapped>> load() async {
    final value = await _preferences.getString(_key);
    if (value == null) return [];
    return (jsonDecode(value) as List<dynamic>)
        .map((item) => TravelWrapped.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  // Serialize changes to the shared library index while files are being removed.
  Future<void> _write(Future<void> Function() operation) {
    final result = _pendingWrite.then((_) => operation());
    _pendingWrite = result.catchError((Object _) {});
    return result;
  }

  Future<void> save(TravelWrapped wrapped) => _write(() async {
    final existing = await load();
    final updated = existing.where((item) => item.id != wrapped.id).toList()
      ..add(wrapped);
    await _preferences.setString(
      _key,
      jsonEncode(updated.map((item) => item.toJson()).toList()),
    );
  });

  Future<void> delete(String id) => _write(() async {
    final existing = await load();
    if (!existing.any((wrapped) => wrapped.id == id)) return;
    // Keep the entry available for a retry if any file cannot be removed.
    final files = WrappedFiles(await getApplicationDocumentsDirectory(), id);
    await files.deleteAll(await getTemporaryDirectory());
    final updated = existing.where((item) => item.id != id).toList();
    await _preferences.setString(
      _key,
      jsonEncode(updated.map((item) => item.toJson()).toList()),
    );
  });
}
