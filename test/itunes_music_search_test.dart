import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tripply/wrapped/music/itunes_music_search.dart';
import 'package:tripply/wrapped/music/music_selection.dart';

void main() {
  test('Search sends expected parameters and parses tracks', () async {
    late Uri requested;
    final client = MockClient((request) async {
      requested = request.url;
      final body = jsonEncode({
        'resultCount': 3,
        'results': [
          {
            'trackId': 123,
            'trackName': 'Qué Bonito',
            'artistName': 'Rosario',
            'previewUrl': 'https://audio.example/preview.m4a',
            'artworkUrl100': 'https://art.example/image/thumb/100x100bb.jpg',
            'collectionName': 'Álbum',
          },
          {'trackId': 456, 'trackName': 'Sin preview', 'artistName': 'Nadie'},
          'not a map',
        ],
      });
      return http.Response.bytes(
        utf8.encode(body),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    final search = ItunesMusicSearch(client: client);
    addTearDown(search.dispose);

    final tracks = await search.search('  rosalía  ');
    expect(requested.host, 'itunes.apple.com');
    expect(requested.path, '/search');
    expect(requested.queryParameters['term'], 'rosalía');
    expect(requested.queryParameters['media'], 'music');
    expect(requested.queryParameters['entity'], 'song');
    expect(requested.queryParameters['country'], 'ES');
    expect(requested.queryParameters['limit'], '25');

    expect(tracks, hasLength(1));
    final track = tracks.single;
    expect(track.trackId, 123);
    expect(track.title, 'Qué Bonito');
    expect(track.artist, 'Rosario');
    expect(track.previewUrl, 'https://audio.example/preview.m4a');
    expect(track.artworkUrl, 'https://art.example/image/thumb/300x300bb.jpg');
    expect(track.collectionName, 'Álbum');

    final selection = track.toSelection();
    expect(selection, isA<ItunesMusicSelection>());
    expect(selection.exportable, isFalse);
    expect(selection.previewUrl, track.previewUrl);
  });

  test('Empty queries do not hit the network', () async {
    var requests = 0;
    final client = MockClient((_) async {
      requests++;
      return http.Response('{"results":[]}', 200);
    });
    final search = ItunesMusicSearch(client: client);
    addTearDown(search.dispose);
    expect(await search.search('   '), isEmpty);
    expect(requests, 0);
  });

  test('Non-200 responses throw a friendly search exception', () async {
    final search = ItunesMusicSearch(
      client: MockClient((_) async => http.Response('nope', 503)),
    );
    addTearDown(search.dispose);
    await expectLater(
      search.search('viajes'),
      throwsA(
        isA<ItunesSearchException>().having(
          (error) => error.message,
          'message',
          contains('503'),
        ),
      ),
    );
  });

  test('Invalid JSON throws a friendly search exception', () async {
    final search = ItunesMusicSearch(
      client: MockClient((_) async => http.Response('not json', 200)),
    );
    addTearDown(search.dispose);
    await expectLater(
      search.search('viajes'),
      throwsA(isA<ItunesSearchException>()),
    );
  });

  test(
    'Consecutive searches respect the ~20 requests/minute throttle',
    () async {
      var now = DateTime(2026, 1, 1, 12);
      final waits = <Duration>[];
      final search = ItunesMusicSearch(
        client: MockClient((_) async => http.Response('{"results":[]}', 200)),
        now: () => now,
        delay: (duration) async {
          waits.add(duration);
          now = now.add(duration);
        },
      );
      addTearDown(search.dispose);

      await search.search('uno');
      await search.search('dos');
      await search.search('tres');
      expect(waits, hasLength(2));
      for (final wait in waits) {
        expect(wait, greaterThanOrEqualTo(const Duration(milliseconds: 3000)));
      }
      // 3100 ms spacing keeps the app below 20 requests per minute.
      expect(
        search.minInterval,
        greaterThanOrEqualTo(const Duration(seconds: 3)),
      );
    },
  );
}
