// S84 jarum84: cast mentah jalur media AniList. Nilai non-tipe dari GraphQL
// (id String, name.full num, coverImage.large num, dst) tidak boleh melempar
// TypeError yang menggagalkan seluruh daftar cast/relations/neighbours;
// field rusak fail-closed null/skip, data valid tidak berubah.
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/anilist/anilist_api.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.data);
  final Object? data;
  @override
  void close({bool force = false}) {}
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    jsonEncode({'data': data}),
    200,
    headers: {
      'content-type': ['application/json'],
    },
  );
}

AniListApi _api(Object? data) =>
    AniListApi(Dio()..httpClientAdapter = _Adapter(data), () => null);

void main() {
  test('S84 parseExtras cast/relations/recommendations non-tipe fail-closed',
      () {
    final api = AniListApi(Dio(), () => null);
    final out = api.parseExtrasForTest({
      'characters': {
        'edges': [
          {
            'node': {
              'id': 1,
              'name': {'full': 42},
              'image': {'medium': 'https://img/a.jpg'},
            },
            'voiceActors': <dynamic>[],
          },
          {
            'node': {
              'id': '7',
              'name': {'full': 'Hero'},
              'image': {'medium': 42},
            },
            'voiceActors': [
              {
                'name': {'full': true},
              },
            ],
          },
          {
            'node': {
              'id': 2,
              'name': {'full': 'Valid'},
              'image': {'medium': 'https://img/v.jpg'},
            },
            'voiceActors': [
              {
                'name': {'full': 'VA'},
              },
            ],
          },
        ],
      },
      'relations': {
        'edges': [
          {
            'relationType': 42,
            'node': {
              'id': '9',
              'idMal': '8',
              'type': 'ANIME',
              'format': true,
              'title': {'romaji': 42, 'english': 'Rel'},
              'coverImage': {'large': 42},
            },
          },
        ],
      },
      'recommendations': {
        'edges': [
          {
            'node': {
              'mediaRecommendation': {
                'id': '5',
                'idMal': true,
                'type': 'ANIME',
                'title': {'romaji': 42, 'english': 'Rec'},
                'coverImage': {'large': 42},
              },
            },
          },
        ],
      },
    });
    expect(out.cast.map((c) => c.name), ['Hero', 'Valid']);
    expect(out.cast.first.photo, isNull);
    expect(out.cast.first.role, isNull);
    expect(out.cast.first.person, isNull);
    expect(out.cast.last.photo, 'https://img/v.jpg');
    expect(out.cast.last.role, 'VA');
    expect(out.cast.last.person?.id, 2);
    expect(out.relations.map((r) => r.title), ['Rel', 'Rec']);
    expect(out.relations.first.romaji, isNull);
    expect(out.relations.first.cover, isNull);
    expect(out.relations.first.relation, 'Related');
    expect(out.relations.first.malId, isNull);
    expect(out.relations.first.anilistId, isNull);
    expect(out.relations.last.cover, isNull);
    expect(out.relations.last.malId, isNull);
    expect(out.relations.last.anilistId, isNull);
  });

  test('S84 seasonNeighbours non-tipe fail-closed, id rusak di-skip',
      () async {
    final api = _api({
      'Media': {
        'relations': {
          'edges': [
            {
              'relationType': 'SEQUEL',
              'node': {
                'id': 10,
                'idMal': 20,
                'format': 'TV',
                'episodes': 12,
                'title': {'romaji': 'Good'},
                'coverImage': {'large': 'https://img/g.jpg'},
              },
            },
            {
              'relationType': 42,
              'node': {
                'id': 11,
                'idMal': 'x',
                'format': 42,
                'episodes': '12',
                'title': {'romaji': 'Bad'},
                'coverImage': {'large': 42},
              },
            },
            {
              'relationType': 'PREQUEL',
              'node': {
                'id': '12',
                'title': {'romaji': 'Skip'},
              },
            },
          ],
        },
      },
    });
    final out = await api.seasonNeighbours(AnilistId(1));
    expect(out.map((e) => e.title), ['Good', 'Bad']);
    expect(out.first.relation, 'SEQUEL');
    expect(out.first.id, 10);
    expect(out.first.idMal, 20);
    expect(out.first.format, 'TV');
    expect(out.first.cover, 'https://img/g.jpg');
    expect(out.first.episodes, 12);
    expect(out.last.relation, '');
    expect(out.last.idMal, isNull);
    expect(out.last.format, isNull);
    expect(out.last.cover, isNull);
    expect(out.last.episodes, isNull);
  });

  test('S84 readingExtras staff non-tipe fail-closed', () async {
    final api = _api({
      'Media': {
        'characters': {'edges': <dynamic>[]},
        'staff': {
          'edges': [
            {
              'role': 'Story',
              'node': {
                'id': 1,
                'name': {'full': 42},
                'image': {'medium': 'https://img/a.jpg'},
              },
            },
            {
              'role': 42,
              'node': {
                'id': '3',
                'name': {'full': 'Author'},
                'image': {'medium': 42},
              },
            },
          ],
        },
        'relations': {'edges': <dynamic>[]},
        'recommendations': {'edges': <dynamic>[]},
      },
    });
    final out = await api.readingExtrasBySearch('x');
    expect(out.cast.map((c) => c.name), ['Author']);
    expect(out.cast.single.role, isNull);
    expect(out.cast.single.photo, isNull);
    expect(out.cast.single.person, isNull);
  });
}
