import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/anilist/anilist_api.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/zmode/season_chain.dart';

class _FakeAniList implements HttpClientAdapter {
  _FakeAniList(this.graph);
  final Map<int, List<({String rel, EntityNumericId id, String format})>> graph;
  final asked = <int>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, _, _) async {
    if (o.uri.host == 'api.ani.zip') {
      return ResponseBody.fromString(
        jsonEncode({'episodes': <String, dynamic>{}}),
        200,
        headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
      );
    }
    final raw = o.data;
    final body = raw is String
        ? jsonDecode(raw) as Map<String, dynamic>
        : Map<String, dynamic>.from(raw as Map);
    final id = (body['variables'] as Map)['id'] as int;
    asked.add(id);
    final edges = [
      for (final n in graph[id] ??
          const <({String rel, EntityNumericId id, String format})>[])
        {
          'relationType': n.rel,
          'node': {
            'id': n.id,
            'idMal': n.id + 1000,
            'format': n.format,
            'episodes': 12,
            'title': {'romaji': 'Season ${n.id}', 'english': null, 'native': null},
            'coverImage': {'medium': 'https://img/${n.id}.jpg'},
          },
        },
    ];
    return ResponseBody.fromString(
      jsonEncode({'data': {'Media': {'relations': {'edges': edges}}}}),
      200,
      headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
    );
  }

  @override
  void close({bool force = false}) {}
}

SeasonChain _chain(_FakeAniList fake) {
  final dio = Dio()..httpClientAdapter = fake;
  return SeasonChain(AniListApi(dio, () => null), EpisodeMetadataService(dio));
}

_FakeAniList _franchise() => _FakeAniList({
      1: [(rel: 'SEQUEL', id: EntityNumericId(2), format: 'TV')],
      2: [
        (rel: 'PREQUEL', id: EntityNumericId(1), format: 'TV'),
        (rel: 'SEQUEL', id: EntityNumericId(3), format: 'TV'),
      ],
      3: [(rel: 'PREQUEL', id: EntityNumericId(2), format: 'TV')],
    });

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('season-chain-258');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('cache hit moves isCurrent to the newly opened season, no re-walk',
      () async {
    final fake = _franchise();
    final chain = _chain(fake);
    final first = await chain.of(anilistId: AnilistId(1), currentTitle: 'S1');
    expect(first.singleWhere((s) => s.isCurrent).anilistId, 1);
    final askedAfterFirst = fake.asked.length;

    final second =
        await chain.of(anilistId: AnilistId(3), currentTitle: 'S3');
    expect(fake.asked.length, askedAfterFirst, reason: 're-walked cache');
    expect(second.map((s) => s.number), [1, 2, 3]);
    expect(second.where((s) => s.isCurrent), hasLength(1));
    expect(second.singleWhere((s) => s.isCurrent).anilistId, 3,
        reason: 'you-are-here must follow the opened title, not the first');
  });

  test('cache hit refreshes the current title from the caller', () async {
    final chain = _chain(_franchise());
    await chain.of(anilistId: AnilistId(1), currentTitle: 'S1');
    final second = await chain.of(
        anilistId: AnilistId(2), currentTitle: 'Season Two (renamed)');
    final current = second.singleWhere((s) => s.isCurrent);
    expect(current.anilistId, 2);
    expect(current.title, 'Season Two (renamed)');
    expect(second.first.title, 'S1', reason: 'siblings keep cached titles');
  });

  test('reopening the same season keeps exactly that one current', () async {
    final chain = _chain(_franchise());
    await chain.of(anilistId: AnilistId(2), currentTitle: 'S2');
    final again = await chain.of(anilistId: AnilistId(2), currentTitle: 'S2');
    expect(again.map((s) => s.anilistId), [1, 2, 3]);
    expect(again.where((s) => s.isCurrent), hasLength(1));
    expect(again.singleWhere((s) => s.isCurrent).anilistId, 2);
  });

  test('cached empty chain stays empty', () async {
    final chain = _chain(_FakeAniList({1: []}));
    expect(await chain.of(anilistId: AnilistId(1), currentTitle: 'Solo'),
        isEmpty);
    expect(await chain.of(anilistId: AnilistId(1), currentTitle: 'Solo'),
        isEmpty);
  });
}
