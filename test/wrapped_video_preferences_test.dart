import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/wrapped/video/wrapped_video_preferences.dart';

void main() {
  test('preferences JSON roundtrip and unknown styles fall back', () {
    const preferences = WrappedVideoPreferences(
      defaultStyleId: 'polaroid',
      askStyleOnGenerate: false,
    );
    expect(WrappedVideoPreferences.fromJson(preferences.toJson()), preferences);

    const legacy = WrappedVideoPreferences();
    expect(legacy.defaultStyleId, 'cinematic');
    expect(legacy.askStyleOnGenerate, isTrue);

    final unknown = WrappedVideoPreferences.fromJson({
      'defaultStyleId': 'missing',
      'askStyleOnGenerate': false,
    });
    expect(unknown.defaultStyleId, 'cinematic');
    expect(unknown.askStyleOnGenerate, isFalse);
  });

  test('preferences store saves and loads the global preference', () async {
    final root = await Directory.systemTemp.createTemp('tripply-prefs-');
    addTearDown(() => root.delete(recursive: true));
    final store = WrappedVideoPreferencesStore(
      directoryProvider: () async => root,
    );

    expect(await store.load(), const WrappedVideoPreferences());
    const updated = WrappedVideoPreferences(
      defaultStyleId: 'darkMap',
      askStyleOnGenerate: false,
    );
    await store.save(updated);
    expect(await store.load(), updated);
  });
}
