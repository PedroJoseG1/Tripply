import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/trips/trip.dart';
import 'package:tripply/wrapped/travel_wrapped.dart';
import 'package:tripply/wrapped/video/wrapped_files.dart';
import 'package:tripply/wrapped/video/wrapped_profile.dart';
import 'package:tripply/wrapped/video/wrapped_video_format.dart';
import 'package:tripply/wrapped/video/wrapped_video_options.dart';
import 'package:tripply/wrapped/video/wrapped_video_options_store.dart';
import 'package:tripply/wrapped/video/wrapped_video_style.dart';
import 'package:tripply/wrapped/video/wrapped_video_theme.dart';

TravelWrapped _wrappedWithPhotos(List<String> ids) => TravelWrapped.create(
  year: 2025,
  confirmedTrips: [
    Trip(
      id: 'trip',
      destination: 'Roma',
      startDate: DateTime(2025, 5, 1),
      endDate: DateTime(2025, 5, 4),
      source: TripSource.gallery,
      photoIds: ids,
    ),
  ],
);

void main() {
  test('Default options use Mi <año> and the default theme', () {
    const options = WrappedVideoOptions();
    expect(options.titleOrDefault(2026), 'Mi 2026');
    expect(options.coverPhotoId, isNull);
    expect(options.themeId, WrappedVideoOptions.defaultThemeId);
    expect(options.theme.id, 'atardecer');
    expect(options.formatId, defaultVideoFormatId);
    expect(options.format.id, 'vertical');
    expect(options.format.width, 720);
    expect(options.format.height, 1280);
    expect(options.styleId, defaultVideoStyleId);
    expect(options.style.id, 'cinematic');
    expect(options.mapStyleId, defaultMapStyleId);
    expect(options.mapStyle.id, 'ember');
    expect(options.withFormat('square').format.aspectRatio, 1);
    expect(options.withFormat('unknown').formatId, 'vertical');
    expect(options.withTitle('   ').title, isNull);
    expect(
      options.withTitle('  Verano 2026  ').titleOrDefault(2026),
      'Verano 2026',
    );
    final longTitle = options.withTitle('a' * 60).title!;
    expect(longTitle.length, WrappedVideoOptions.maxTitleLength);
  });

  test('Video styles bundle theme, map look and layout coherently', () {
    expect(wrappedVideoStyles.map((style) => style.id), [
      'cinematic',
      'polaroid',
      'darkMap',
    ]);
    expect(
      wrappedVideoStyles.map((style) => style.layout).toSet(),
      hasLength(3),
    );
    expect(wrappedVideoMapStyles.map((style) => style.id), [
      'ember',
      'light',
      'dark',
    ]);
    const options = WrappedVideoOptions();
    final polaroid = options.withStyle('polaroid');
    expect(polaroid.styleId, 'polaroid');
    expect(polaroid.themeId, 'postal');
    expect(polaroid.mapStyleId, 'light');
    expect(polaroid.style.layout, WrappedVideoPhotoLayout.polaroid);

    final dark = options.withStyle('darkMap');
    expect(dark.styleId, 'darkMap');
    expect(dark.themeId, 'noche');
    expect(dark.mapStyleId, 'dark');
    expect(dark.style.layout, WrappedVideoPhotoLayout.splitMapPhoto);

    final customMap = options.withMapStyle('light');
    expect(customMap.mapStyleId, 'light');
    expect(customMap.styleId, 'cinematic');
    expect(options.withStyle('unknown').styleId, 'cinematic');
    expect(options.withMapStyle('unknown').mapStyleId, defaultMapStyleId);
    expect(
      WrappedVideoOptions.fromJson(options.withStyle('polaroid').toJson()),
      options.withStyle('polaroid'),
    );
  });

  test('Options serialize and sanitize unknown themes and cover photos', () {
    final wrapped = _wrappedWithPhotos(['p1', 'p2']);
    final options = const WrappedVideoOptions()
        .withTitle('Ruta 2025')
        .withCoverPhoto('p2')
        .withTheme('noche')
        .withFormat('landscape');
    final decoded = WrappedVideoOptions.fromJson(options.toJson());
    expect(decoded, options);
    expect(decoded.themeId, 'noche');
    expect(decoded.coverPhotoId, 'p2');
    expect(decoded.formatId, 'landscape');
    expect(
      WrappedVideoOptions.fromJson({'formatId': 'rare'}).formatId,
      defaultVideoFormatId,
    );

    final unknown = WrappedVideoOptions.fromJson({
      'title': '',
      'coverPhotoId': 'missing',
      'themeId': 'does-not-exist',
    });
    expect(unknown.title, isNull);
    expect(unknown.themeId, WrappedVideoOptions.defaultThemeId);
    final sanitized = unknown.sanitizedFor(wrapped);
    expect(sanitized.coverPhotoId, isNull);

    expect(
      const WrappedVideoOptions()
          .withCoverPhoto('p1')
          .sanitizedFor(wrapped)
          .coverPhotoId,
      'p1',
    );
  });

  test('Photo helpers dedupe ids and resolve the automatic cover', () {
    final wrapped = TravelWrapped.create(
      year: 2025,
      confirmedTrips: [
        Trip(
          id: 'a',
          destination: 'Roma',
          startDate: DateTime(2025, 5, 1),
          endDate: DateTime(2025, 5, 2),
          source: TripSource.gallery,
          photoIds: const ['p1', 'p2'],
        ),
        Trip(
          id: 'b',
          destination: 'París',
          startDate: DateTime(2025, 6, 1),
          endDate: DateTime(2025, 6, 2),
          source: TripSource.gallery,
          photoIds: const ['p2', 'p3'],
        ),
      ],
    );
    expect(wrappedPhotoIds(wrapped), ['p1', 'p2', 'p3']);
    expect(resolveCoverPhotoId(wrapped, null), 'p1');
    expect(resolveCoverPhotoId(wrapped, 'p3'), 'p3');
    expect(resolveCoverPhotoId(wrapped, 'missing'), 'p1');
    expect(resolveCoverPhotoId(_wrappedWithPhotos([]), null), isNull);
  });

  test('Video themes cover the three requested styles', () {
    expect(wrappedVideoThemes.map((theme) => theme.id), [
      'atardecer',
      'noche',
      'postal',
    ]);
    expect(
      wrappedVideoThemes.map((theme) => theme.displayFontFamily).toSet(),
      hasLength(3),
    );
    expect(wrappedVideoThemeById('desconocido').id, 'atardecer');
    expect(wrappedVideoThemeById('postal').displayFontFamily, 'SpaceGrotesk');
  });

  test('Video formats cover 9:16, 1:1 and 16:9', () {
    expect(wrappedVideoFormats.map((format) => format.aspectLabel), [
      '9:16',
      '1:1',
      '16:9',
    ]);
    expect(wrappedVideoFormats.map((format) => format.width), [
      720,
      1080,
      1280,
    ]);
    expect(wrappedVideoFormats.map((format) => format.height), [
      1280,
      1080,
      720,
    ]);
    expect(wrappedVideoFormatById('square').aspectRatio, 1);
    expect(
      wrappedVideoFormatById('landscape').aspectRatio,
      closeTo(16 / 9, .001),
    );
    expect(wrappedVideoFormatById('nope').id, 'vertical');
  });

  test(
    'Deleting a Wrapped removes its private files and keeps gallery copies',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'tripply_wrapped_files_',
      );
      addTearDown(() => root.delete(recursive: true));
      final documents = Directory('${root.path}/documents');
      final cache = Directory('${root.path}/cache');
      final files = WrappedFiles(documents, 'wrapped-1');
      final other = WrappedFiles(documents, 'wrapped-12');
      final options = WrappedVideoOptionsStore(
        directoryProvider: () async => documents,
      );
      final profile = WrappedProfile(
        username: 'viajero',
        avatar: Uint8List.fromList([1, 2]),
      );
      await options.save(
        files.wrappedId,
        WrappedVideoOptions(profile: profile),
      );
      expect((await options.load(files.wrappedId)).profile, profile);

      final remove = [
        files.video(showWatermark: true),
        files.video(showWatermark: false),
        files.video(showWatermark: true, profileRevision: 10),
        files.video(showWatermark: false, clipRevision: 11),
        files.video(showWatermark: true, profileRevision: 12, clipRevision: 13),
        File(
          '${documents.path}/wrappeds/wrapped-1-profile-12-clips-13.mp4.14.partial.mp4',
        ),
        File('${cache.path}/wrapped_share/wrapped-1.mp4'),
        WrappedFiles(cache, files.wrappedId).stamps('square'),
        File('${files.settings.path}.15.tmp'),
        File('${files.clips.path}/trip.clip'),
      ];
      final keep = [
        File('${root.path}/gallery/wrapped-1.mp4'),
        other.video(showWatermark: true),
        other.video(showWatermark: false, profileRevision: 12),
        other.settings,
        File('${other.clips.path}/trip.clip'),
        File('${documents.path}/wrapped_video_settings/preferences.json'),
        File('${documents.path}/wrapped_music/local_1.mp3'),
      ];
      for (final file in [...remove, ...keep]) {
        await file.parent.create(recursive: true);
        await file.writeAsBytes([1, 2]);
      }

      await files.deleteAll(cache);
      await files.deleteAll(cache);
      expect(await files.settings.exists(), isFalse);
      expect(await files.clips.exists(), isFalse);
      expect((await options.load(files.wrappedId)).profile, isNull);
      for (final file in remove) {
        expect(await file.exists(), isFalse, reason: file.path);
      }
      for (final file in keep) {
        expect(await file.readAsBytes(), [1, 2], reason: file.path);
      }
    },
  );

  test('Store persists options in a sidecar JSON file', () async {
    final directory = Directory.systemTemp.createTempSync(
      'tripply_video_options_',
    );
    addTearDown(() {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
    final store = WrappedVideoOptionsStore(
      directoryProvider: () async => directory,
    );
    const defaults = WrappedVideoOptions();
    expect(await store.load('wrapped-1'), defaults);

    final options = const WrappedVideoOptions()
        .withTitle('Mi viaje')
        .withCoverPhoto('p2')
        .withTheme('postal');
    await store.save('wrapped-1', options);
    expect(await store.load('wrapped-1'), options);
    final savedFile = File(
      '${directory.path}/${WrappedVideoOptionsStore.folderName}/wrapped-1.json',
    );
    expect(savedFile.existsSync(), isTrue);

    await store.save('bad/id', options);
    final badFile = File(
      '${directory.path}/${WrappedVideoOptionsStore.folderName}/bad_id.json',
    );
    badFile.writeAsStringSync('not json');
    expect(await store.load('bad/id'), defaults);
  });
}
