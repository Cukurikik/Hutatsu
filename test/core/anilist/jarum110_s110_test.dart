// S110 jarum110: id/total AniList non-finite (JSON 1e999 ter-decode
// Infinity, pola jarum108/109 tracker) di definisi _int/_id + viewer
// anilist_api. truncate()/toInt() Infinity melempar Unsupported
// operation, meruntuhkan seluruh daftar/resolusi/viewer; field rusak
// fail-closed null/skip, baris sah utuh (pin di tiap test).
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/anilist/anilist_api.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _RawAdapter implements HttpClientAdapter {
  _RawAdapter(this.queue);
  final List<String> queue;
  @override
  void close({bool force = false}) {}
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    queue.removeAt(0),
    200,
    headers: {
      'content-type': ['application/json'],
    },
  );
}

AniListApi _api(List<String> queue) =>
    AniListApi(Dio()..httpClientAdapter = _RawAdapter(queue), () => 't');

void main() {
  test('S110 parseExtras id/idMal non-finite fail-closed, sah utuh', () {
    final api = AniListApi(Dio(), () => null);
    final out = api.parseExtrasForTest({
      'characters': {
        'edges': [
          {
            'node': {
              'id': double.infinity,
              'name': {'full': 'Rusak'},
            },
            'voiceActors': <dynamic>[],
          },
          {
            'node': {
              'id': 2,
              'name': {'full': 'Valid'},
            },
            'voiceActors': <dynamic>[],
          },
        ],
      },
      'relations': {
        'edges': [
          {
            'relationType': 'SEQUEL',
            'node': {
              'id': double.nan,
              'idMal': double.infinity,
              'type': 'ANIME',
              'title': {'romaji': 'Rel'},
            },
          },
        ],
      },
      'recommendations': {'edges': <dynamic>[]},
    });
    expect(out.cast.map((c) => c.name), ['Rusak', 'Valid']);
    expect(out.cast.first.person, isNull);
    expect(out.cast.last.person?.id, 2);
    expect(out.relations.single.title, 'Rel');
    expect(out.relations.single.malId, isNull);
    expect(out.relations.single.anilistId, isNull);
  });

  test('S110 mediaByMalId id/total 1e999 fail-closed, sah utuh', () async {
    final api = _api([
      '{"data":{"Media":{"id":1e999,"episodes":12}}}',
      '{"data":{"Media":{"id":9,"episodes":1e999}}}',
      '{"data":{"Media":{"id":10,"episodes":24}}}',
    ]);
    expect(await api.mediaByMalId(MalId(1)), isNull);
    final rusakTotal = await api.mediaByMalId(MalId(1));
    expect(rusakTotal?.id, 9);
    expect(rusakTotal?.episodes, isNull);
    final valid = await api.mediaByMalId(MalId(2));
    expect(valid?.id, 10);
    expect(valid?.episodes, 24);
  });

  test('S110 viewer id 1e999 bukan viewer, sah utuh', () async {
    final api = _api([
      '{"data":{"Viewer":{"id":1e999,"name":"Rusak"}}}',
      '{"data":{"Viewer":{"id":7,"name":"Valid"}}}',
    ]);
    expect(await api.viewer(), isNull);
    final valid = await api.viewer();
    expect(valid?.id, 7);
    expect(valid?.name, 'Valid');
  });
}
