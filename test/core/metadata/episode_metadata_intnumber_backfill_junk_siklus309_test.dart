import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// AniZip base (4 episodes, no stills) + a raw TMDB seasons payload, so a
/// test can ship junk JSON numbers (1e999 decodes to infinity) verbatim.
class _Adapter implements HttpClientAdapter {
  final String seasonsRaw;
  _Adapter(this.seasonsRaw);

  @override
  Future<ResponseBody> fetch(RequestOptions options, _, _) async {
    final String body;
    if (options.uri.host.contains('ani.zip')) {
      body = jsonEncode({
        'mappings': {'themoviedb_id': 30901},
        'episodes': {
          for (var i = 1; i <= 4; i++)
            '$i': {'episodeNumber': i, 'title': {'en': 'Ep $i'}},
        },
      });
    } else if (options.uri.path == '/3/tv/30901') {
      body = seasonsRaw;
    } else {
      final s = options.uri.path.split('/').last;
      body = jsonEncode({
        'episodes': [
          {'episode_number': 1, 'name': 'S$s E1', 'still_path': '/s${s}e1.jpg'},
          {'episode_number': 2, 'name': 'S$s E2', 'still_path': '/s${s}e2.jpg'},
        ],
      });
    }
    return ResponseBody.fromString(
      body,
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Episode _ep(String id, double? number) => Episode(
      id: EntityId(id),
      title: 'Ep',
      number: number,
      url: const WebUrl('u'),
      season: 1,
    );

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('ep_meta_s309');
    Hive.init(temp.path);
  });

  tearDown(() async {
    await Hive.close();
    await temp.delete(recursive: true);
  });

  test('siklus309 infinity episode number never kills enrich', () async {
    final service = EpisodeMetadataService(
        Dio()..httpClientAdapter = _Adapter('{"seasons":[]}'));
    final out = await service.enrich(
      episodes: [
        _ep('a', double.infinity),
        _ep('b', 1),
        _ep('c', double.negativeInfinity),
        _ep('d', double.nan),
        _ep('e', 12.5),
      ],
      type: ProviderType.movie,
      tmdbId: TmdbId(30901),
      tmdbIsTv: true,
    );
    // Junk numbers merge nothing; the real episode 1 still gets its meta.
    expect(out[0].metaTitle, isNull);
    expect(out[1].metaTitle, 'S1 E1');
    expect(out[2].metaTitle, isNull);
    expect(out[3].metaTitle, isNull);
    expect(out[4].metaTitle, isNull);
  });

  test('siklus309 junk season entries never cancel the whole backfill',
      () async {
    for (final raw in [
      '{"seasons":[{"season_number":"x","episode_count":2},{"season_number":2,"episode_count":2}]}',
      '{"seasons":[{"season_number":1e999,"episode_count":2},{"season_number":2,"episode_count":2}]}',
      '{"seasons":[{"season_number":1,"episode_count":"x"},{"season_number":2,"episode_count":2}]}',
      '{"seasons":[{"season_number":1,"episode_count":1e999},{"season_number":2,"episode_count":2}]}',
      '{"seasons":[{"season_number":true,"episode_count":2},{"season_number":2,"episode_count":2}]}',
    ]) {
      final service =
          EpisodeMetadataService(Dio()..httpClientAdapter = _Adapter(raw));
      final meta = await service.animeEpisodeMeta(MalId(30901));
      // The junk season is dropped whole; season 2 stills land on the first
      // absolute slots instead of the whole backfill returning base.
      expect(meta[1]?.image, endsWith('/s2e1.jpg'), reason: raw);
      expect(meta[2]?.image, endsWith('/s2e2.jpg'), reason: raw);
      expect(meta[3]?.image, isNull, reason: raw);
      expect(meta[4]?.image, isNull, reason: raw);
      await Hive.box(EpisodeMetadataService.boxName).clear();
    }
  });

  test('siklus309 legitimate payloads unchanged', () async {
    final service = EpisodeMetadataService(Dio()
      ..httpClientAdapter = _Adapter(
          '{"seasons":[{"season_number":1,"episode_count":2},{"season_number":2,"episode_count":2}]}'));
    final meta = await service.animeEpisodeMeta(MalId(30901));
    expect(meta[1]?.image, endsWith('/s1e1.jpg'));
    expect(meta[2]?.image, endsWith('/s1e2.jpg'));
    expect(meta[3]?.image, endsWith('/s2e1.jpg'));
    expect(meta[4]?.image, endsWith('/s2e2.jpg'));

    final out = await service.enrich(
      episodes: [_ep('a', 1), _ep('b', 2)],
      type: ProviderType.movie,
      tmdbId: TmdbId(30901),
      tmdbIsTv: true,
    );
    expect(out[0].metaTitle, 'S1 E1');
    expect(out[1].metaTitle, 'S1 E2');
  });
}
