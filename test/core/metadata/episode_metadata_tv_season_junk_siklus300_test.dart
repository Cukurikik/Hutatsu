import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Records every TMDB season path tvEpisodeMeta asks for.
class _Adapter implements HttpClientAdapter {
  final requests = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, _, _) async {
    requests.add(options.uri.path);
    return ResponseBody.fromString(
      jsonEncode({
        'episodes': [
          {'episode_number': 1, 'name': 'Meta'},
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

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('ep_meta_s300');
    Hive.init(temp.path);
  });

  tearDown(() async {
    await Hive.close();
    await temp.delete(recursive: true);
  });

  test('siklus300 impossible seasons are never fetched by tvEpisodeMeta',
      () async {
    final adapter = _Adapter();
    final service =
        EpisodeMetadataService(Dio()..httpClientAdapter = adapter);
    for (final season in [-3, -1, 1000, 100000]) {
      expect(await service.tvEpisodeMeta(TmdbId(30011), season), isEmpty,
          reason: 'season $season must fail closed');
    }
    expect(adapter.requests, isEmpty);
  });

  test('siklus300 specials, ceiling and plain seasons stay exact', () async {
    final adapter = _Adapter();
    final service =
        EpisodeMetadataService(Dio()..httpClientAdapter = adapter);
    for (final season in [0, 1, 999]) {
      final meta = await service.tvEpisodeMeta(TmdbId(30012), season);
      expect(meta[1]?.title, 'Meta', reason: 'season $season');
    }
    expect(adapter.requests, [
      '/3/tv/30012/season/0',
      '/3/tv/30012/season/1',
      '/3/tv/30012/season/999',
    ]);
  });
}
