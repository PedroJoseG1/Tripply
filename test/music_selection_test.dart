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

  test('iTunes previews are references and never exportable audio', () {
    const selection = ItunesMusicSelection(
      trackId: 42,
      title: 'Qué Bonito',
      artist: 'Rosario',
      previewUrl: 'https://audio.example/preview.m4a',
      artworkUrl: 'https://art.example/300x300bb.jpg',
      collectionName: 'Álbum',
    );
    expect(selection.exportable, isFalse);
    expect(selection.displayTitle, 'Qué Bonito');
    expect(selection.displaySubtitle, 'Rosario');
    expect(selection.artworkUrl, 'https://art.example/300x300bb.jpg');
    expect(
      selection.identityKey,
      'itunes:42:https://audio.example/preview.m4a',
    );

    final decoded = decodeEncode(selection);
    expect(decoded, isA<ItunesMusicSelection>());
    final itunes = decoded as ItunesMusicSelection;
    expect(itunes.trackId, 42);
    expect(itunes.title, 'Qué Bonito');
    expect(itunes.artist, 'Rosario');
    expect(itunes.previewUrl, 'https://audio.example/preview.m4a');
    expect(itunes.artworkUrl, 'https://art.example/300x300bb.jpg');
    expect(itunes.collectionName, 'Álbum');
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
    expect(
      MusicSelection.decode('{"kind":"itunes","trackId":1,"title":"A"}'),
      isA<NoMusicSelection>(),
    );
  });

  test('Badges are stable for the UI', () {
    expect(MusicBadges.exported, 'Queda en el vídeo');
    expect(MusicBadges.external, 'Se añade en Instagram/TikTok');
  });
}
