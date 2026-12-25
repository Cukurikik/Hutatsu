import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Records every TMDB season path enrich asks for and answers each season
/// with a distinct meta title, so a test can tell WHICH season an episode
/// was merged from.
class _Adapter implements HttpClientAdapter {
  final requests = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, _, _) async {
    requests.add(options.uri.path);
    final season = options.uri.pathSegments.last;
    return ResponseBody.fromString(
      jsonEncode({
        'episodes': [
          {'episode_number': 1, 'name': 'S${season}Meta'},
        ],
      }),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Episode _ep(String id, String title, int? season) => Episode(
      id: EntityId(id),
      title: title,
      number: 1,
      url: const WebUrl('u'),
      season: season,
    );

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('ep_meta_s299');
    Hive.init(temp.path);
  });

  tearDown(() async {
    await Hive.close();
    await temp.delete(recursive: true);
  });

  Future<({List<String> requests, List<Episode> out})> enrich(
    int tmdbId,
    List<Episode> episodes,
  ) async {
    final adapter = _Adapter();
    final service =
        EpisodeMetadataService(Dio()..httpClientAdapter = adapter);
    final out = await service.enrich(
      episodes: episodes,
      type: ProviderType.movie,
      tmdbId: TmdbId(tmdbId),
      tmdbIsTv: true,
    );
    return (requests: adapter.requests, out: out);
  }

  test('siklus299 impossible seasons are never fetched from TMDB', () async {
    final r = await enrich(29901, [
      _ep('a', 'Ep', -3),
      _ep('b', 'Ep', 100000),
    ]);
    // Junk seasons count as season 1, exactly like a missing one: one
    // fetch, and both episodes merge season 1 meta instead of missing.
    expect(r.requests, ['/3/tv/29901/season/1']);
    expect(r.out.map((e) => e.metaTitle), ['S1Meta', 'S1Meta']);
  });

  test('siklus299 junk or missing field falls back to the title season',
      () async {
    final r = await enrich(29902, [
      _ep('a', 'S2 E1', null),
      _ep('b', 'S2 E1', -3),
    ]);
    // Detail groups both under season 2 (seasonOf); enrich must fetch and
    // merge that same season, not season 1.
    expect(r.requests, ['/3/tv/29902/season/2']);
    expect(r.out.map((e) => e.metaTitle), ['S2Meta', 'S2Meta']);
  });

  test('siklus299 specials, ceiling and plain missing stay exact', () async {
    final r = await enrich(29903, [
      _ep('a', 'Ep', 0),
      _ep('b', 'Ep', 999),
      _ep('c', 'Ep', null),
    ]);
    expect(r.requests, [
      '/3/tv/29903/season/0',
      '/3/tv/29903/season/999',
      '/3/tv/29903/season/1',
    ]);
    expect(
        r.out.map((e) => e.metaTitle), ['S0Meta', 'S999Meta', 'S1Meta']);
  });

  test('siklus299 a valid field season still beats the title prefix',
      () async {
    final r = await enrich(29904, [_ep('a', 'S3 E1', 2)]);
    expect(r.requests, ['/3/tv/29904/season/2']);
    expect(r.out.single.metaTitle, 'S2Meta');
  });
}
