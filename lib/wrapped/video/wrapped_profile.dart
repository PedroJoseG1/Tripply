import 'dart:convert';
import 'dart:typed_data';

/// A local thumbnail and handle for one Wrapped cover.
class WrappedProfile {
  WrappedProfile({required this.username, required this.avatar})
    : revision = DateTime.now().microsecondsSinceEpoch;

  WrappedProfile._(this.username, this.avatar, this.revision);

  final String username;
  final Uint8List avatar;
  final int revision;

  String get handle => '@$username';

  Map<String, Object> toJson() => {
    'username': username,
    'avatar': base64Encode(avatar),
    'revision': revision,
  };

  static WrappedProfile? fromJson(Object? value) {
    if (value is! Map) return null;
    final username = value['username'];
    final avatar = value['avatar'];
    final revision = value['revision'];
    if (username is! String ||
        username.trim().isEmpty ||
        avatar is! String ||
        avatar.isEmpty ||
        revision is! int) {
      return null;
    }
    try {
      return WrappedProfile._(username, base64Decode(avatar), revision);
    } on FormatException {
      return null;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is WrappedProfile &&
      other.revision == revision &&
      other.username == username;

  @override
  int get hashCode => Object.hash(username, revision);
}
