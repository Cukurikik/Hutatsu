import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Siklus312: a fractional TMDB season_number / episode_count in the
/// stills backfill truncated onto a real season (1.9 -> season 1, its
/// stills landing on episodes 1-2) or a real count (2.9 -> 2, shifting
/// absoluteBase for every later season). Same fail-closed rule as the
/// fractional seasonNumber / episode_number dropped whole in
/// siklus299/303: the junk season is dropped, legitimate seasons keep
/// their stills, and integral payloads (1, 1.0, 2.0) are unchanged.
class _Adapter implements HttpClientAdapter {
  final String seasonsRaw;
  _Adapter(this.seasonsRaw);

  @override
  Future<ResponseBody> fetch(RequestOptions options, _, _) async {
    final String body;
    if (options.uri.host.contains('ani.zip')) {
      body = jsonEncode({
        'mappings': {'themoviedb_id': 31201},
        'episodes': {
          for (var i = 1; i <= 4; i++)
            '$i': {'episodeNumber': i, 'title': {'en': 'Ep $i'}},
        },
      });
    } else if (options.uri.path == '/3/tv/31201') {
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

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('ep_meta_s312');
    Hive.init(temp.path);
  });

  tearDown(() async {
    await Hive.close();
    await temp.delete(recursive: true);
  });

  Future<Map<int, EpisodeMeta>> metaFor(String raw) async {
    final service =
        EpisodeMetadataService(Dio()..httpClientAdapter = _Adapter(raw));
    final meta = await service.animeEpisodeMeta(MalId(31201));
    await Hive.box(EpisodeMetadataService.boxName).clear();
    return meta;
  }

  test('siklus312 fractional season_number dropped whole', () async {
    final meta = await metaFor(
        '{"seasons":[{"season_number":1.9,"episode_count":2},'
        '{"season_number":2,"episode_count":2}]}');
    // Season 1.9 is junk, not season 1: only season 2 stills merge,
    // on the first absolute slots.
    expect(meta[1]?.image, endsWith('/s2e1.jpg'));
    expect(meta[2]?.image, endsWith('/s2e2.jpg'));
    expect(meta[3]?.image, isNull);
    expect(meta[4]?.image, isNull);
    expect(meta[1]?.title, 'Ep 1');
  });

  test('siklus312 fractional episode_count dropped whole', () async {
    final meta = await metaFor(
        '{"seasons":[{"season_number":1,"episode_count":2.9},'
        '{"season_number":2,"episode_count":2}]}');
    // Count 2.9 is junk, not 2: it must not shift season 2 stills
    // onto episodes 3-4.
    expect(meta[1]?.image, endsWith('/s2e1.jpg'));
    expect(meta[2]?.image, endsWith('/s2e2.jpg'));
    expect(meta[3]?.image, isNull);
    expect(meta[4]?.image, isNull);
  });

  test('siklus312 legitimate integral payloads unchanged', () async {
    for (final raw in [
      '{"seasons":[{"season_number":1,"episode_count":2},'
          '{"season_number":2,"episode_count":2}]}',
      '{"seasons":[{"season_number":1.0,"episode_count":2.0},'
          '{"season_number":2.0,"episode_count":2.0}]}',
    ]) {
      final meta = await metaFor(raw);
      expect(meta[1]?.image, endsWith('/s1e1.jpg'), reason: raw);
      expect(meta[2]?.image, endsWith('/s1e2.jpg'), reason: raw);
      expect(meta[3]?.image, endsWith('/s2e1.jpg'), reason: raw);
      expect(meta[4]?.image, endsWith('/s2e2.jpg'), reason: raw);
    }
  });
}
