import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/theme/tripply_theme.dart';
import 'package:tripply/wrapped/animation/wrapped_music_sheet.dart';
import 'package:tripply/wrapped/music/itunes_music_search.dart';
import 'package:tripply/wrapped/music/music_selection.dart';

class _FakeSearch implements MusicSearchService {
  _FakeSearch(this.tracks);

  final List<ItunesTrack> tracks;
  final terms = <String>[];

  @override
  Future<List<ItunesTrack>> search(String term) async {
    terms.add(term);
    return tracks;
  }
}

void main() {
  testWidgets('iOS offers local audio and silence for an old iTunes choice', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    const oldChoice = ItunesMusicSelection(
      trackId: 1,
      title: 'Old choice',
      artist: 'Artist',
      previewUrl: 'https://example.com/preview',
    );
    expect(
      MusicSelection.decode(oldChoice.encode()).forCurrentPlatform,
      isA<NoMusicSelection>(),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WrappedMusicSheet(
            selected: oldChoice,
            search: _FakeSearch(const []),
            onPickLocalFile: () async => null,
          ),
        ),
      ),
    );
    expect(find.byType(TextField), findsNothing);
    expect(find.text(oldChoice.title), findsNothing);
    expect(find.textContaining('Busca arriba'), findsNothing);
    expect(find.text('Sin música'), findsOneWidget);
    expect(find.text('Elegir canción de mi dispositivo'), findsOneWidget);
    expect(find.text(MusicBadges.exported), findsOneWidget);
  });

  testWidgets('Sheet shows silent, local and rights badges', (tester) async {
    final search = _FakeSearch(const []);
    MusicSelection? picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: TripplyTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                picked = await showModalBottomSheet<MusicSelection>(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  builder: (_) => WrappedMusicSheet(
                    selected: MusicSelection.none,
                    search: search,
                    onPickLocalFile: () async => null,
                  ),
                );
              },
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    expect(find.text('Sin música'), findsOneWidget);
    expect(find.text('Elegir canción de mi dispositivo'), findsOneWidget);
    expect(find.text(MusicBadges.exported), findsOneWidget);
    expect(find.textContaining('derechos de autor'), findsOneWidget);
    expect(find.textContaining('Busca arriba'), findsOneWidget);

    await tester.tap(find.text('Sin música'));
    await tester.pumpAndSettle();
    expect(picked, isA<NoMusicSelection>());
    expect(find.byType(WrappedMusicSheet), findsNothing);
  });

  testWidgets(
    'Search debounces, shows results and selects an iTunes reference',
    (tester) async {
      final search = _FakeSearch(const [
        ItunesTrack(
          trackId: 99,
          title: 'La Nena',
          artist: 'Rosalía',
          previewUrl: 'https://audio.example/preview.m4a',
          artworkUrl: '',
          collectionName: 'Álbum',
        ),
      ]);
      MusicSelection? picked;
      await tester.pumpWidget(
        MaterialApp(
          theme: TripplyTheme.light,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  picked = await showModalBottomSheet<MusicSelection>(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    builder: (_) => WrappedMusicSheet(
                      selected: MusicSelection.none,
                      search: search,
                      onPickLocalFile: () async => null,
                    ),
                  );
                },
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'ros');
      await tester.pump(const Duration(milliseconds: 200));
      await tester.enterText(find.byType(TextField), 'rosalía');
      await tester.pump(const Duration(milliseconds: 300));
      expect(search.terms, isEmpty);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();

      expect(search.terms, ['rosalía']);
      expect(find.text('La Nena'), findsOneWidget);
      expect(find.text('Rosalía'), findsOneWidget);
      expect(find.text(MusicBadges.external), findsOneWidget);
      expect(find.textContaining('iTunes Search API'), findsOneWidget);

      await tester.tap(find.text('La Nena'));
      await tester.pumpAndSettle();
      expect(picked, isA<ItunesMusicSelection>());
      final selection = picked! as ItunesMusicSelection;
      expect(selection.trackId, 99);
      expect(selection.title, 'La Nena');
      expect(selection.artist, 'Rosalía');
      expect(selection.previewUrl, 'https://audio.example/preview.m4a');
      expect(selection.exportable, isFalse);
    },
  );

  testWidgets('Local file option returns an exportable selection', (
    tester,
  ) async {
    final search = _FakeSearch(const []);
    MusicSelection? picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: TripplyTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                picked = await showModalBottomSheet<MusicSelection>(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  builder: (_) => WrappedMusicSheet(
                    selected: MusicSelection.none,
                    search: search,
                    onPickLocalFile: () async => const LocalMusicSelection(
                      path: '/sandbox/wrapped_music/local_1.mp3',
                      fileName: 'mi canción.mp3',
                    ),
                  ),
                );
              },
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Elegir canción de mi dispositivo'));
    await tester.pumpAndSettle();
    expect(picked, isA<LocalMusicSelection>());
    final selection = picked! as LocalMusicSelection;
    expect(selection.exportable, isTrue);
    expect(selection.fileName, 'mi canción.mp3');
  });
}
