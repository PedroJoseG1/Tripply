import 'dart:convert';

import '../../l10n/tripply_strings.dart';

abstract final class MusicBadges {
  static String get exported => tr('Queda en el vídeo');
}

sealed class MusicSelection {
  const MusicSelection();

  static const MusicSelection none = NoMusicSelection();

  bool get exportable => this is! NoMusicSelection;

  /// Stable key used to know which preview is currently loaded.
  String get identityKey;

  String get displayTitle;

  String get displaySubtitle;

  Map<String, dynamic> toJson();

  String encode() => jsonEncode(toJson());

  static MusicSelection decode(String? raw) {
    if (raw == null || raw.isEmpty) return none;
    try {
      final value = jsonDecode(raw);
      if (value is Map<String, dynamic>) return MusicSelection.fromJson(value);
      if (value is Map) {
        return MusicSelection.fromJson(value.cast<String, dynamic>());
      }
    } catch (_) {
      // Fall through to silence on corrupt preferences.
    }
    return none;
  }

  factory MusicSelection.fromJson(Map<String, dynamic> json) {
    switch (json['kind']) {
      case 'bundled':
        for (final track in BundledMusicSelection.library) {
          if (track.id == json['id']) return track;
        }
        return none;
      case 'local':
        final path = json['path'];
        final fileName = json['fileName'];
        if (path is! String || path.isEmpty || fileName is! String) {
          return none;
        }
        return LocalMusicSelection(
          path: path,
          fileName: fileName.isEmpty
              ? path.split(RegExp(r'[/\\]')).last
              : fileName,
        );
      default:
        return none;
    }
  }
}

final class NoMusicSelection extends MusicSelection {
  const NoMusicSelection();

  @override
  String get identityKey => 'none';

  @override
  String get displayTitle => tr('Sin música');

  @override
  String get displaySubtitle => tr('Vídeo en silencio');

  @override
  Map<String, dynamic> toJson() => const {'kind': 'none'};
}

/// Only known IDs can resolve to packaged audio. Stored preferences never
/// supply an asset path or a network URL.
final class BundledMusicSelection extends MusicSelection {
  const BundledMusicSelection._(
    this.id,
    this.displayTitle,
    this.displaySubtitle,
    this.style,
  );

  static const library = [
    BundledMusicSelection._(
      'cool-happy-instrumental',
      'Cool Happy Instrumental',
      'Seth_Makes_Sounds',
      'Instrumental',
    ),
    BundledMusicSelection._(
      'a-ukulele-tune',
      'A Ukulele Tune',
      'shaunhillyard',
      'Acústica',
    ),
    BundledMusicSelection._('finis', 'Finis', 'Vrymaa', 'Chillwave'),
    BundledMusicSelection._(
      'rock-song',
      'Rock Song Short 32',
      'bainmack',
      'Rock',
    ),
    BundledMusicSelection._(
      'lil-dance',
      'Lil Dance Instrumental',
      'Seth_Makes_Sounds',
      'Dance',
    ),
    BundledMusicSelection._(
      'acid-jazz',
      'Acid Jazz Loop',
      'gulyas25',
      'Acid jazz',
    ),
    BundledMusicSelection._(
      'lofi-piano',
      'Lofi Piano Loop With Vibes',
      'holizna',
      'Lo-fi',
    ),
    BundledMusicSelection._(
      'calming-piano',
      'Calming Piano Loop',
      'Seth_Makes_Sounds',
      'Piano',
    ),
    BundledMusicSelection._(
      'orchestral-waltz',
      'Orchestral Waltz',
      'dominictreis',
      'Orquestal',
    ),
  ];

  final String id;
  final String style;
  @override
  final String displayTitle;
  @override
  final String displaySubtitle;

  String get assetPath => 'assets/music/$id.mp3';

  @override
  String get identityKey => 'bundled:$id';

  @override
  Map<String, dynamic> toJson() => {'kind': 'bundled', 'id': id};
}

final class LocalMusicSelection extends MusicSelection {
  const LocalMusicSelection({required this.path, required this.fileName});

  /// Path inside the app sandbox (copied from the system picker).
  final String path;
  final String fileName;

  @override
  String get identityKey => 'local:$path';

  @override
  String get displayTitle => fileName;

  @override
  String get displaySubtitle => tr('Archivo de tu dispositivo');

  @override
  Map<String, dynamic> toJson() => {
    'kind': 'local',
    'path': path,
    'fileName': fileName,
  };
}
