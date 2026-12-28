import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../l10n/tripply_strings.dart';

/// Badge copy shown in the music picker so users always know whether the
/// chosen track will travel inside the exported MP4 or only in the preview.
abstract final class MusicBadges {
  static String get exported => tr('Queda en el vídeo');
  static String get external => tr('Se añade en Instagram/TikTok');
}

/// The music choice for a Wrapped video.
///
/// Only [LocalMusicSelection] is exportable: commercial previews from the
/// iTunes Search API may be streamed for preview, but are never downloaded,
/// cached or muxed into the exported file.
sealed class MusicSelection {
  const MusicSelection();

  static const MusicSelection none = NoMusicSelection();

  static bool get supportsItunes => defaultTargetPlatform != TargetPlatform.iOS;

  MusicSelection get forCurrentPlatform =>
      this is ItunesMusicSelection && !supportsItunes ? none : this;

  /// Whether the audio can be embedded in the exported MP4.
  bool get exportable => false;

  /// Stable key used to know which preview is currently loaded.
  String get identityKey;

  String get displayTitle;

  String get displaySubtitle;

  String? get artworkUrl => null;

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
      case 'itunes':
        final trackId = json['trackId'];
        final title = json['title'];
        final artist = json['artist'];
        final previewUrl = json['previewUrl'];
        if (trackId is! num ||
            title is! String ||
            title.isEmpty ||
            artist is! String ||
            artist.isEmpty ||
            previewUrl is! String ||
            previewUrl.isEmpty) {
          return none;
        }
        final artwork = json['artworkUrl'];
        final collection = json['collectionName'];
        return ItunesMusicSelection(
          trackId: trackId.toInt(),
          title: title,
          artist: artist,
          previewUrl: previewUrl,
          artworkUrl: artwork is String && artwork.isNotEmpty ? artwork : null,
          collectionName: collection is String && collection.isNotEmpty
              ? collection
              : null,
        );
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

final class ItunesMusicSelection extends MusicSelection {
  const ItunesMusicSelection({
    required this.trackId,
    required this.title,
    required this.artist,
    required this.previewUrl,
    this.artworkUrl,
    this.collectionName,
  });

  final int trackId;
  final String title;
  final String artist;

  /// 30-second streaming preview. Never downloaded or embedded.
  final String previewUrl;
  @override
  final String? artworkUrl;
  final String? collectionName;

  @override
  String get identityKey => 'itunes:$trackId:$previewUrl';

  @override
  String get displayTitle => title;

  @override
  String get displaySubtitle => artist;

  @override
  Map<String, dynamic> toJson() => {
    'kind': 'itunes',
    'trackId': trackId,
    'title': title,
    'artist': artist,
    'previewUrl': previewUrl,
    if (artworkUrl != null) 'artworkUrl': artworkUrl,
    if (collectionName != null) 'collectionName': collectionName,
  };
}

final class LocalMusicSelection extends MusicSelection {
  const LocalMusicSelection({required this.path, required this.fileName});

  /// Path inside the app sandbox (copied from the system picker).
  final String path;
  final String fileName;

  @override
  bool get exportable => true;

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
