import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'travel_wrapped.dart';
import 'video/wrapped_clip_store.dart';

class WrappedStore {
  static const _key = 'tripply.wrappeds.v1';

  final SharedPreferencesAsync _preferences = SharedPreferencesAsync();

  Future<List<TravelWrapped>> load() async {
    final value = await _preferences.getString(_key);
    if (value == null) return [];
    return (jsonDecode(value) as List<dynamic>)
        .map((item) => TravelWrapped.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<void> save(TravelWrapped wrapped) async {
    final existing = await load();
    final updated = existing.where((item) => item.id != wrapped.id).toList()
      ..add(wrapped);
    await _preferences.setString(
      _key,
      jsonEncode(updated.map((item) => item.toJson()).toList()),
    );
  }

  Future<void> delete(String id) async {
    final existing = await load();
    final updated = existing.where((item) => item.id != id).toList();
    await _preferences.setString(
      _key,
      jsonEncode(updated.map((item) => item.toJson()).toList()),
    );
    for (final wrapped in existing.where((item) => item.id == id)) {
      for (final trip in wrapped.trips) {
        try {
          await const WrappedClipStore().remove(id, trip.id);
        } on Exception {
          // The Wrapped is already removed from the library.
        }
      }
    }
  }
}
