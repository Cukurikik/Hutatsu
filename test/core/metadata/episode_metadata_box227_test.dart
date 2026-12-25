import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

const _payload = {
  'episodes': {
    '1': {
      'title': {'en': 'The Start'},
      'overview': 'First ep.',
    },
  },
};

void main() {
  late Directory dir;
  var calls = 0;
  EpisodeMetadataService service() {
    final dio = Dio();
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      calls++;
      h.resolve(Response(requestOptions: o, data: _payload));
    }));
    return EpisodeMetadataService(dio);
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('em227');
    Hive.init(dir.path);
    calls = 0;
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('Object? episode_meta disk cache read, no network', () async {
    final box = await Hive.openBox<Object?>(EpisodeMetadataService.boxName);
    await box.put('a:123', jsonEncode(_payload));
    final meta = await service().animeEpisodeMeta(const MalId(123));
    expect(meta[1]?.title, 'The Start');
    expect(calls, 0);
  });

  test('Object episode_meta disk cache written after fetch', () async {
    final box = await Hive.openBox<Object>(EpisodeMetadataService.boxName);
    final meta = await service().animeEpisodeMeta(const MalId(124));
    expect(meta[1]?.title, 'The Start');
    expect(box.get('a:124'), isA<String>());
  });

  test('foreign int episode_meta inert zero-write', () async {
    final box = await Hive.openBox<int>(EpisodeMetadataService.boxName);
    await box.put('k', 7);
    final meta = await service().animeEpisodeMeta(const MalId(125));
    expect(meta[1]?.title, 'The Start');
    expect(box.length, 1);
    expect(box.get('k'), 7);
  });

  test('mistyped dynamic cache overwritten, closed box opens', () async {
    final box = await Hive.openBox<dynamic>(EpisodeMetadataService.boxName);
    await box.put('a:126', 7);
    final meta = await service().animeEpisodeMeta(const MalId(126));
    expect(meta[1]?.title, 'The Start');
    expect(box.get('a:126'), isA<String>());
    await box.close();
    final meta2 = await service().animeEpisodeMeta(const MalId(127));
    expect(meta2[1]?.title, 'The Start');
    expect(Hive.box<dynamic>(EpisodeMetadataService.boxName).get('a:127'),
        isA<String>());
  });
}
