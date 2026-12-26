import '../travel_wrapped.dart';
import 'wrapped_video_format.dart';
import 'wrapped_video_theme.dart';

/// Editable presentation options for a Wrapped video.
class WrappedVideoOptions {
  const WrappedVideoOptions({
    this.title,
    this.coverPhotoId,
    this.themeId = defaultThemeId,
    this.formatId = defaultVideoFormatId,
  });

  static const defaultThemeId = 'atardecer';
  static const maxTitleLength = 28;

  /// Custom title. `null` means the default `Mi <año>`.
  final String? title;

  /// Chosen cover photo id. `null` picks the first available automatically.
  final String? coverPhotoId;

  final String themeId;
  final String formatId;

  WrappedVideoTheme get theme => wrappedVideoThemeById(themeId);

  WrappedVideoFormat get format => wrappedVideoFormatById(formatId);

  String titleOrDefault(int year) {
    final custom = title?.trim();
    if (custom == null || custom.isEmpty) return 'Mi $year';
    return custom;
  }

  WrappedVideoOptions withTitle(String? value) {
    final trimmed = value?.trim();
    return WrappedVideoOptions(
      title: (trimmed == null || trimmed.isEmpty)
          ? null
          : trimmed.substring(
              0,
              trimmed.length > maxTitleLength ? maxTitleLength : trimmed.length,
            ),
      coverPhotoId: coverPhotoId,
      themeId: themeId,
      formatId: formatId,
    );
  }

  WrappedVideoOptions withCoverPhoto(String? photoId) => WrappedVideoOptions(
    title: title,
    coverPhotoId: (photoId == null || photoId.isEmpty) ? null : photoId,
    themeId: themeId,
    formatId: formatId,
  );

  WrappedVideoOptions withTheme(String id) => WrappedVideoOptions(
    title: title,
    coverPhotoId: coverPhotoId,
    themeId: _knownThemeId(id),
    formatId: formatId,
  );

  WrappedVideoOptions withFormat(String id) => WrappedVideoOptions(
    title: title,
    coverPhotoId: coverPhotoId,
    themeId: themeId,
    formatId: wrappedVideoFormatById(id).id,
  );

  /// Keeps only options that make sense for [wrapped].
  WrappedVideoOptions sanitizedFor(TravelWrapped wrapped) {
    final ids = wrappedPhotoIds(wrapped);
    return WrappedVideoOptions(
      title: title,
      coverPhotoId: coverPhotoId != null && ids.contains(coverPhotoId)
          ? coverPhotoId
          : null,
      themeId: _knownThemeId(themeId),
    );
  }

  Map<String, dynamic> toJson() => {
    if (title != null) 'title': title,
    if (coverPhotoId != null) 'coverPhotoId': coverPhotoId,
    'themeId': themeId,
    'formatId': formatId,
  };

  factory WrappedVideoOptions.fromJson(Map<String, dynamic> json) {
    final rawTitle = json['title'];
    final rawCover = json['coverPhotoId'];
    final rawTheme = json['themeId'];
    final rawFormat = json['formatId'];
    return WrappedVideoOptions(
      title: rawTitle is String && rawTitle.trim().isNotEmpty
          ? rawTitle.trim()
          : null,
      coverPhotoId: rawCover is String && rawCover.isNotEmpty ? rawCover : null,
      themeId: rawTheme is String ? _knownThemeId(rawTheme) : defaultThemeId,
      formatId: rawFormat is String
          ? wrappedVideoFormatById(rawFormat).id
          : defaultVideoFormatId,
    );
  }

  static String _knownThemeId(String? id) {
    for (final theme in wrappedVideoThemes) {
      if (theme.id == id) return theme.id;
    }
    return defaultThemeId;
  }

  @override
  bool operator ==(Object other) =>
      other is WrappedVideoOptions &&
      other.title == title &&
      other.coverPhotoId == coverPhotoId &&
      other.themeId == themeId &&
      other.formatId == formatId;

  @override
  int get hashCode => Object.hash(title, coverPhotoId, themeId, formatId);
}

/// All photo ids in the Wrapped, preserving order and removing duplicates.
List<String> wrappedPhotoIds(TravelWrapped wrapped) {
  final seen = <String>{};
  final ids = <String>[];
  for (final trip in wrapped.trips) {
    for (final id in trip.allPhotoIds) {
      if (seen.add(id)) ids.add(id);
    }
  }
  return ids;
}

/// Resolves the cover photo: explicit valid choice or first available photo.
String? resolveCoverPhotoId(TravelWrapped wrapped, String? preferred) {
  final ids = wrappedPhotoIds(wrapped);
  if (ids.isEmpty) return null;
  if (preferred != null && ids.contains(preferred)) return preferred;
  return ids.first;
}
