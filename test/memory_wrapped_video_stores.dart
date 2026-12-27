import 'package:tripply/wrapped/video/wrapped_video_options.dart';
import 'package:tripply/wrapped/video/wrapped_video_options_store.dart';
import 'package:tripply/wrapped/video/wrapped_video_preferences.dart';

class MemoryWrappedVideoPreferencesStore extends WrappedVideoPreferencesStore {
  MemoryWrappedVideoPreferencesStore([
    this.preferences = const WrappedVideoPreferences(),
  ]);

  WrappedVideoPreferences preferences;
  int saveCount = 0;

  @override
  Future<WrappedVideoPreferences> load() async => preferences;

  @override
  Future<void> save(WrappedVideoPreferences value) async {
    preferences = value;
    saveCount++;
  }
}

class MemoryWrappedVideoOptionsStore extends WrappedVideoOptionsStore {
  final Map<String, WrappedVideoOptions> values = {};

  @override
  Future<WrappedVideoOptions> load(String wrappedId) async =>
      values[wrappedId] ?? const WrappedVideoOptions();

  @override
  Future<void> save(String wrappedId, WrappedVideoOptions options) async {
    values[wrappedId] = options;
  }
}
