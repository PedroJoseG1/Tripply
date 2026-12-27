import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'music_selection.dart';
import '../../l10n/tripply_strings.dart';

/// A song returned by the iTunes Search API.
class ItunesTrack {
  const ItunesTrack({
    required this.trackId,
    required this.title,
    required this.artist,
    required this.previewUrl,
    required this.artworkUrl,
    required this.collectionName,
  });

  final int trackId;
  final String title;
  final String artist;
  final String previewUrl;
  final String artworkUrl;
  final String collectionName;

  ItunesMusicSelection toSelection() => ItunesMusicSelection(
    trackId: trackId,
    title: title,
    artist: artist,
    previewUrl: previewUrl,
    artworkUrl: artworkUrl.isEmpty ? null : artworkUrl,
    collectionName: collectionName.isEmpty ? null : collectionName,
  );
}

class ItunesSearchException implements Exception {
  const ItunesSearchException(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract interface class MusicSearchService {
  Future<List<ItunesTrack>> search(String term);
}

/// Searches songs through the public iTunes Search API.
///
/// Requests are rate-limited to stay below roughly 20 calls per minute. Only
/// metadata and the streaming preview URL are fetched; the preview audio is
/// never downloaded or stored by this service.
class ItunesMusicSearch implements MusicSearchService {
  ItunesMusicSearch({
    http.Client? client,
    this.minInterval = const Duration(milliseconds: 3100),
    DateTime Function()? now,
    Future<void> Function(Duration)? delay,
  }) : _client = client ?? http.Client(),
       _now = now ?? DateTime.now,
       _delay = delay ?? _defaultDelay;

  static const endpoint = 'https://itunes.apple.com/search';
  static const country = 'ES';
  static const resultLimit = 25;

  static Future<void> _defaultDelay(Duration duration) =>
      Future<void>.delayed(duration);

  final http.Client _client;
  final Duration minInterval;
  final DateTime Function() _now;
  final Future<void> Function(Duration) _delay;
  DateTime? _nextAllowedAt;

  @override
  Future<List<ItunesTrack>> search(String term) async {
    final query = term.trim();
    if (query.isEmpty) return const [];

    final wait = _nextAllowedAt?.difference(_now());
    if (wait != null && wait > Duration.zero) {
      await _delay(wait);
    }
    _nextAllowedAt = _now().add(minInterval);

    final uri = Uri.https('itunes.apple.com', '/search', {
      'term': query,
      'media': 'music',
      'entity': 'song',
      'country': country,
      'limit': '$resultLimit',
    });

    http.Response response;
    try {
      response = await _client
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 10));
    } on TimeoutException {
      throw ItunesSearchException(
        tr('La búsqueda tardó demasiado. Comprueba tu conexión.'),
      );
    } catch (_) {
      throw ItunesSearchException(
        tr('No se pudo conectar con la búsqueda de canciones.'),
      );
    }

    if (response.statusCode != 200) {
      throw ItunesSearchException(
        tr('La búsqueda no está disponible ahora mismo ({0}).', [
          response.statusCode,
        ]),
      );
    }

    try {
      final body = utf8.decode(response.bodyBytes);
      final decoded = jsonDecode(body);
      if (decoded is! Map) return const [];
      final results = decoded['results'];
      if (results is! List) return const [];
      final tracks = <ItunesTrack>[];
      for (final item in results) {
        if (item is! Map) continue;
        final previewUrl = item['previewUrl'];
        final title = item['trackName'];
        final artist = item['artistName'];
        final trackId = item['trackId'];
        if (previewUrl is! String ||
            previewUrl.isEmpty ||
            title is! String ||
            title.isEmpty ||
            artist is! String ||
            artist.isEmpty ||
            trackId is! num) {
          continue;
        }
        final rawArtwork = item['artworkUrl100'];
        final collection = item['collectionName'];
        tracks.add(
          ItunesTrack(
            trackId: trackId.toInt(),
            title: title,
            artist: artist,
            previewUrl: previewUrl,
            artworkUrl: rawArtwork is String
                ? _highResolutionArtwork(rawArtwork)
                : '',
            collectionName: collection is String ? collection : '',
          ),
        );
      }
      return tracks;
    } catch (_) {
      throw ItunesSearchException(
        tr('La respuesta de la búsqueda no es válida.'),
      );
    }
  }

  static String _highResolutionArtwork(String url) =>
      url.replaceAll(RegExp(r'/\d+x\d+bb\.'), '/300x300bb.');

  void dispose() => _client.close();
}
