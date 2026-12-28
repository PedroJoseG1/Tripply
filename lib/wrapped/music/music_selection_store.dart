import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import 'music_selection.dart';

/// Persists the last music choice for Wrapped videos.
class MusicSelectionStore {
  MusicSelectionStore({SharedPreferencesAsync? preferences})
    : _preferences = preferences ?? SharedPreferencesAsync();

  static const preferenceKey = 'tripply.wrapped.music.v2';

  final SharedPreferencesAsync _preferences;

  Future<MusicSelection> load() async {
    try {
      final raw = await _preferences.getString(preferenceKey);
      final selection = MusicSelection.decode(raw).forCurrentPlatform;
      if (selection is LocalMusicSelection &&
          !File(selection.path).existsSync()) {
        return MusicSelection.none;
      }
      return selection;
    } catch (_) {
      return MusicSelection.none;
    }
  }

  Future<void> save(MusicSelection selection) async {
    try {
      await _preferences.setString(
        preferenceKey,
        selection.forCurrentPlatform.encode(),
      );
    } catch (_) {
      // Remembering the choice is best-effort.
    }
  }
}
