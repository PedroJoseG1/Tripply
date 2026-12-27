import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'wrapped_video_style.dart';

/// Global preferences used when generating a new Wrapped video.
class WrappedVideoPreferences {
  const WrappedVideoPreferences({
    this.defaultStyleId = defaultVideoStyleId,
    this.askStyleOnGenerate = true,
  });

  final String defaultStyleId;

  /// When true, "Generar Wrapped" opens the setup screen (destinations and
  /// style) every time. When false, all destinations and the habitual style
  /// are used without asking.
  final bool askStyleOnGenerate;

  WrappedVideoStyle get defaultStyle => wrappedVideoStyleById(defaultStyleId);

  WrappedVideoPreferences withDefaultStyle(String styleId) =>
      WrappedVideoPreferences(
        defaultStyleId: wrappedVideoStyleById(styleId).id,
        askStyleOnGenerate: askStyleOnGenerate,
      );

  WrappedVideoPreferences withAskStyleOnGenerate(bool value) =>
      WrappedVideoPreferences(
        defaultStyleId: defaultStyleId,
        askStyleOnGenerate: value,
      );

  Map<String, dynamic> toJson() => {
    'defaultStyleId': defaultStyleId,
    'askStyleOnGenerate': askStyleOnGenerate,
  };

  factory WrappedVideoPreferences.fromJson(Map<String, dynamic> json) {
    final rawStyle = json['defaultStyleId'];
    return WrappedVideoPreferences(
      defaultStyleId: wrappedVideoStyleById(
        rawStyle is String ? rawStyle : null,
      ).id,
      askStyleOnGenerate: json['askStyleOnGenerate'] as bool? ?? true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is WrappedVideoPreferences &&
      other.defaultStyleId == defaultStyleId &&
      other.askStyleOnGenerate == askStyleOnGenerate;

  @override
  int get hashCode => Object.hash(defaultStyleId, askStyleOnGenerate);
}

/// Local sidecar JSON for the global style preference. Does not use the
/// database or shared_preferences.
class WrappedVideoPreferencesStore {
  WrappedVideoPreferencesStore({
    Future<Directory> Function()? directoryProvider,
  }) : _directoryProvider =
           directoryProvider ?? getApplicationDocumentsDirectory;

  static const fileName = 'preferences.json';

  final Future<Directory> Function() _directoryProvider;

  Future<File> _file() async {
    final root = await _directoryProvider();
    final directory = Directory('${root.path}/wrapped_video_settings');
    return File('${directory.path}/$fileName');
  }

  Future<WrappedVideoPreferences> load() async {
    try {
      final file = await _file();
      if (!await file.exists()) return const WrappedVideoPreferences();
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return const WrappedVideoPreferences();
      return WrappedVideoPreferences.fromJson(decoded.cast<String, dynamic>());
    } catch (_) {
      return const WrappedVideoPreferences();
    }
  }

  Future<void> save(WrappedVideoPreferences preferences) async {
    try {
      final file = await _file();
      await file.parent.create(recursive: true);
      final staging = File(
        '${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
      );
      await staging.writeAsString(
        jsonEncode(preferences.toJson()),
        flush: true,
      );
      try {
        await staging.rename(file.path);
      } catch (_) {
        if (await file.exists()) await file.delete();
        await staging.rename(file.path);
      }
    } catch (_) {
      // Preference persistence is best-effort.
    }
  }
}
