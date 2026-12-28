import '../travel_wrapped.dart';
import 'wrapped_profile.dart';
import 'wrapped_video_format.dart';
import 'wrapped_video_style.dart';
import 'wrapped_video_theme.dart';
import '../../l10n/tripply_strings.dart';

/// Editable presentation options for a Wrapped video.
class WrappedVideoOptions {
  const WrappedVideoOptions({
    this.title,
    this.coverPhotoId,
    this.profile,
    this.themeId = defaultThemeId,
    this.formatId = defaultVideoFormatId,
    this.styleId = defaultVideoStyleId,
    this.mapStyleId = defaultMapStyleId,
  });

  static const defaultThemeId = 'atardecer';
  static const maxTitleLength = 28;

  /// Custom title. `null` means the default `Mi <año>`.
  final String? title;

  /// Chosen cover photo id. `null` picks the first available automatically.
  final String? coverPhotoId;
  final WrappedProfile? profile;

  final String themeId;
  final String formatId;
  final String styleId;
  final String mapStyleId;

  WrappedVideoTheme get theme => wrappedVideoThemeById(themeId);
  WrappedVideoFormat get format => wrappedVideoFormatById(formatId);
  WrappedVideoStyle get style => wrappedVideoStyleById(styleId);
  WrappedVideoMapStyle get mapStyle => wrappedVideoMapStyleById(mapStyleId);

  String titleOrDefault(int year) {
    final custom = title?.trim();
    if (custom == null || custom.isEmpty) return tr('Mi {0}', [year]);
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
      profile: profile,
      themeId: themeId,
      formatId: formatId,
      styleId: styleId,
      mapStyleId: mapStyleId,
    );
  }

  WrappedVideoOptions withCoverPhoto(String? photoId) => WrappedVideoOptions(
    title: title,
    profile: profile,
    coverPhotoId: (photoId == null || photoId.isEmpty) ? null : photoId,
    themeId: themeId,
    formatId: formatId,
    styleId: styleId,
    mapStyleId: mapStyleId,
  );

  WrappedVideoOptions withProfile(WrappedProfile? value) => WrappedVideoOptions(
    title: title,
    coverPhotoId: coverPhotoId,
    profile: value,
    themeId: themeId,
    formatId: formatId,
    styleId: styleId,
    mapStyleId: mapStyleId,
  );

  WrappedVideoOptions withTheme(String id) => WrappedVideoOptions(
    title: title,
    profile: profile,
    coverPhotoId: coverPhotoId,
    themeId: _knownThemeId(id),
    formatId: formatId,
    styleId: styleId,
    mapStyleId: mapStyleId,
  );

  WrappedVideoOptions withFormat(String id) => WrappedVideoOptions(
    title: title,
    profile: profile,
    coverPhotoId: coverPhotoId,
    themeId: themeId,
    formatId: wrappedVideoFormatById(id).id,
    styleId: styleId,
    mapStyleId: mapStyleId,
  );

  /// Selecting a complete style also picks its matching theme and map look.
  WrappedVideoOptions withStyle(String id) {
    final style = wrappedVideoStyleById(id);
    return WrappedVideoOptions(
      title: title,
      profile: profile,
      coverPhotoId: coverPhotoId,
      themeId: _knownThemeId(style.recommendedThemeId),
      formatId: formatId,
      styleId: style.id,
      mapStyleId: wrappedVideoMapStyleById(style.recommendedMapStyleId).id,
    );
  }

  WrappedVideoOptions withMapStyle(String id) => WrappedVideoOptions(
    title: title,
    profile: profile,
    coverPhotoId: coverPhotoId,
    themeId: themeId,
    formatId: formatId,
    styleId: styleId,
    mapStyleId: wrappedVideoMapStyleById(id).id,
  );

  /// Keeps only options that make sense for [wrapped].
  WrappedVideoOptions sanitizedFor(TravelWrapped wrapped) {
    final ids = wrappedPhotoIds(wrapped);
    return WrappedVideoOptions(
      title: title,
      profile: profile,
      coverPhotoId: coverPhotoId != null && ids.contains(coverPhotoId)
          ? coverPhotoId
          : null,
      themeId: _knownThemeId(themeId),
      formatId: wrappedVideoFormatById(formatId).id,
      styleId: wrappedVideoStyleById(styleId).id,
      mapStyleId: wrappedVideoMapStyleById(mapStyleId).id,
    );
  }

  Map<String, dynamic> toJson() => {
    if (title != null) 'title': title,
    if (coverPhotoId != null) 'coverPhotoId': coverPhotoId,
    if (profile != null) 'profile': profile!.toJson(),
    'themeId': themeId,
    'formatId': formatId,
    'styleId': styleId,
    'mapStyleId': mapStyleId,
  };

  factory WrappedVideoOptions.fromJson(Map<String, dynamic> json) {
    final rawTitle = json['title'];
    final rawCover = json['coverPhotoId'];
    final rawTheme = json['themeId'];
    final rawFormat = json['formatId'];
    final rawStyle = json['styleId'];
    final rawMapStyle = json['mapStyleId'];
    return WrappedVideoOptions(
      title: rawTitle is String && rawTitle.trim().isNotEmpty
          ? rawTitle.trim()
          : null,
      coverPhotoId: rawCover is String && rawCover.isNotEmpty ? rawCover : null,
      profile: WrappedProfile.fromJson(json['profile']),
      themeId: rawTheme is String ? _knownThemeId(rawTheme) : defaultThemeId,
      formatId: rawFormat is String
          ? wrappedVideoFormatById(rawFormat).id
          : defaultVideoFormatId,
      styleId: rawStyle is String
          ? wrappedVideoStyleById(rawStyle).id
          : defaultVideoStyleId,
      mapStyleId: rawMapStyle is String
          ? wrappedVideoMapStyleById(rawMapStyle).id
          : defaultMapStyleId,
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
      other.profile == profile &&
      other.themeId == themeId &&
      other.formatId == formatId &&
      other.styleId == styleId &&
      other.mapStyleId == mapStyleId;

  @override
  int get hashCode => Object.hash(
    title,
    coverPhotoId,
    profile,
    themeId,
    formatId,
    styleId,
    mapStyleId,
  );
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
