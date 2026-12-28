import 'dart:io';

/// Paths in Tripply's private storage for a single Wrapped.
class WrappedFiles {
  WrappedFiles(this.root, this.wrappedId)
    : _id = wrappedId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');

  static const settingsFolder = 'wrapped_video_settings';
  final Directory root;
  final String wrappedId;
  final String _id;

  File get settings => File('${root.path}/$settingsFolder/$_id.json');

  Directory get clips => Directory(
    '${root.path}/wrapped_clips/w-${Uri.encodeComponent(wrappedId)}',
  );

  File video({
    required bool showWatermark,
    int? profileRevision,
    int? clipRevision,
  }) {
    final folder = showWatermark ? 'wrappeds' : 'wrappeds/without-watermark';
    final profile = profileRevision == null ? '' : '-profile-$profileRevision';
    final clips = clipRevision == null ? '' : '-clips-$clipRevision';
    return File('${root.path}/$folder/$_id$profile$clips.mp4');
  }

  File stamps(String formatId) =>
      File('${root.path}/tripply_sellos_${_id}_$formatId.png');

  Future<void> deleteAll(Directory cache) async {
    if (_id.isEmpty || _id == 'preferences') {
      throw ArgumentError.value(wrappedId, 'wrappedId');
    }
    // Match complete filenames, including previous revisions and interrupted
    // exports. A prefix match would also remove e.g. wrapped-12 for wrapped-1.
    final id = RegExp.escape(_id);
    final videos = RegExp(
      '^$id'
      r'(?:-profile-\d+)?(?:-clips-\d+)?\.mp4(?:\.\d+\.partial\.mp4)?$',
    );
    final options = RegExp(
      '^$id'
      r'\.json(?:\.\d+\.tmp)?$',
    );
    final stamps = RegExp(
      '^tripply_sellos_${id}_'
      r'(?:vertical|square|landscape)\.png$',
    );
    await _deleteMatching(Directory('${root.path}/wrappeds'), videos);
    await _deleteMatching(
      Directory('${root.path}/wrappeds/without-watermark'),
      videos,
    );
    await _deleteMatching(Directory('${cache.path}/wrapped_share'), videos);
    await _deleteMatching(cache, stamps);
    await _deleteMatching(settings.parent, options);
    if (await _isDirectory(clips)) {
      await clips.delete(recursive: true);
    }
  }

  static Future<bool> _isDirectory(Directory directory) async {
    final type = await FileSystemEntity.type(
      directory.path,
      followLinks: false,
    );
    if (type == FileSystemEntityType.notFound) return false;
    if (type != FileSystemEntityType.directory) {
      throw FileSystemException('Unexpected storage type', directory.path);
    }
    return true;
  }

  static Future<void> _deleteMatching(Directory directory, RegExp names) async {
    if (!await _isDirectory(directory)) return;
    await for (final entry in directory.list(followLinks: false)) {
      if (entry is File && names.hasMatch(entry.uri.pathSegments.last)) {
        await entry.delete();
      }
    }
  }
}
