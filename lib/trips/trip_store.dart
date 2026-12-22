import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'trip.dart';

class TripStore {
  static const _key = 'tripply.trips.v1';

  final SharedPreferencesAsync _preferences = SharedPreferencesAsync();

  Future<List<Trip>> load() async {
    final value = await _preferences.getString(_key);
    if (value == null) return [];
    return (jsonDecode(value) as List<dynamic>)
        .map((item) => Trip.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<void> save(List<Trip> trips) => _preferences.setString(
    _key,
    jsonEncode(trips.map((trip) => trip.toJson()).toList()),
  );
}
