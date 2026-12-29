import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/wrapped/music/music_selection.dart';

void main() {
  MusicSelection decodeEncode(MusicSelection selection) =>
      MusicSelection.decode(selection.encode());

  test('No music selection is silent and not exportable', () {
    const selection = NoMusicSelection();
    expect(selection.exportable, isFalse);
    expect(selection.identityKey, 'none');
    expect(selection.displayTitle, 'Sin música');
    expect(selection.displaySubtitle, 'Vídeo en silencio');
    expect(decodeEncode(selection), isA<NoMusicSelection>());
  });

  test('Bundled tracks keep their IDs and can be embedded in videos', () {
    for (final track in BundledMusicSelection.library) {
      expect(track.exportable, isTrue);
      expect(decodeEncode(track), same(track));
    }
    expect(
      MusicSelection.decode('{"kind":"bundled","id":"unknown"}'),
      isA<NoMusicSelection>(),
    );
  });

  test('Legacy remote references fall back to silence', () {
    const saved = '{"kind":"remote","trackId":42,"title":"Track"}';
    expect(MusicSelection.decode(saved), isA<NoMusicSelection>());
  });

  test('Local files are exportable and keep their sandbox path', () {
    const selection = LocalMusicSelection(
      path: '/data/app/wrapped_music/local_1.mp3',
      fileName: 'mi canción.mp3',
    );
    expect(selection.exportable, isTrue);
    expect(selection.displayTitle, 'mi canción.mp3');
    expect(selection.displaySubtitle, 'Archivo de tu dispositivo');
    expect(selection.identityKey, 'local:/data/app/wrapped_music/local_1.mp3');

    final decoded = decodeEncode(selection);
    expect(decoded, isA<LocalMusicSelection>());
    final local = decoded as LocalMusicSelection;
    expect(local.path, '/data/app/wrapped_music/local_1.mp3');
    expect(local.fileName, 'mi canción.mp3');
  });

  test('Corrupt or incomplete JSON falls back to silence', () {
    expect(MusicSelection.decode(null), isA<NoMusicSelection>());
    expect(MusicSelection.decode(''), isA<NoMusicSelection>());
    expect(MusicSelection.decode('not json'), isA<NoMusicSelection>());
    expect(MusicSelection.decode('{"kind":"local"}'), isA<NoMusicSelection>());
  });

  test('Badges are stable for the UI', () {
    expect(MusicBadges.exported, 'Queda en el vídeo');
  });
}
