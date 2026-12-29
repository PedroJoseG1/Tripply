import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/wrapped/animation/wrapped_music_sheet.dart';
import 'package:tripply/wrapped/music/music_preview_player.dart';
import 'package:tripply/wrapped/music/music_selection.dart';

class _PreviewPlayer extends JustAudioPreviewPlayer {
  final calls = <String>[];

  @override
  Future<void> loadAsset(String assetPath) async {
    calls.add(assetPath);
  }

  @override
  Future<void> playFrom(Duration position) async {
    calls.add('play');
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
  }

  @override
  Future<void> resume() async {
    calls.add('resume');
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
  }
}

void main() {
  testWidgets('Listening, switching and closing do not select a track', (
    tester,
  ) async {
    final player = _PreviewPlayer();
    final first = BundledMusicSelection.library.first;
    final second = BundledMusicSelection.library[1];
    MusicSelection? choice = first;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                choice = await showModalBottomSheet<MusicSelection>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => WrappedMusicSheet(
                    selected: first,
                    previewPlayer: player,
                    onPickLocalFile: () async => null,
                  ),
                );
              },
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    for (final track in [first, first, first, second]) {
      await tester.tap(find.byKey(ValueKey('preview-${track.id}')));
      await tester.pumpAndSettle();
      expect(find.byType(WrappedMusicSheet), findsOneWidget);
    }
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    expect(choice, isNull);
    expect(player.calls, [
      'pause',
      first.assetPath,
      'play',
      'pause',
      'resume',
      'pause',
      second.assetPath,
      'play',
      'stop',
    ]);
  });

  testWidgets('Every bundled track is present in the asset bundle', (
    tester,
  ) async {
    expect(BundledMusicSelection.library, isNotEmpty);
    for (final track in BundledMusicSelection.library) {
      final audio = await rootBundle.load(track.assetPath);
      expect(audio.lengthInBytes, greaterThan(0));
    }
  });

  testWidgets('The picker offers packaged tracks, silence and a device file', (
    tester,
  ) async {
    MusicSelection? picked;
    const local = LocalMusicSelection(
      path: '/audio.mp3',
      fileName: 'audio.mp3',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                picked = await showModalBottomSheet<MusicSelection>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => WrappedMusicSheet(
                    selected: picked ?? MusicSelection.none,
                    onPickLocalFile: () async => local,
                  ),
                );
              },
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );

    Future<void> choose(String title) async {
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      await tester.scrollUntilVisible(find.text(title), 160);
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
    }

    final track = BundledMusicSelection.library.first;
    await choose(track.displayTitle);
    expect(picked, same(track));
    await choose('Elegir canción de mi dispositivo');
    expect(picked, same(local));
    await choose('Sin música');
    expect(picked, isA<NoMusicSelection>());
  });
}
