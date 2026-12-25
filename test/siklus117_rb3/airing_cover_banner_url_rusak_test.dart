import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus117 RB3 luna: coverImage.large /
// bannerImage hadir string non-kosong
// non-adult tapi bukan URL absolut
// http/https berhost tanpa whitespace
// sebelumnya lolos sebagai
// coverUrl/bannerUrl rusak senyap tanpa
// partial — query selalu meminta
// coverImage { large } + bannerImage,
// probe AniList nyata segar 23 Des dari
// luna (header produksi AniListGraphql,
// jendela 1797984000..1798588800): page1
// 50 hasNext=true last=100 total=5000
// perPage=50 adult=6 cover https50 host
// s4.anilist.co bad0 banner https23/
// null27 bad0, page2 30 hasNext=false
// last=2 total=80 adult=0 cover https30
// banner https9/null21 bad0, page3 0
// hasNext=false last=3 total=100. Entri
// tetap utuh, partial fail-closed saja,
// request tidak ditambah. Null/absen
// dan http pin lama sah tanpa partial,
// adult rusak tetap dibuang SFW tanpa
// partial.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.entries);
  final List<Map<String, Object?>> entries;
  final requested = <int>[];

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final vars = (options.data as Map)['variables'] as Map;
    final page = vars['page'] as int;
    requested.add(page);
    final body = {
      'data': {
        'Page': {
          'pageInfo': {
            'hasNextPage': false,
            'currentPage': page,
            'lastPage': 1,
            'total': entries.length,
            'perPage': 50,
          },
          'airingSchedules': entries,
        },
      },
    };
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

Map<String, Object?> _entry(
  int i, {
  Object? cover = 'https://x/c.jpg',
  Object? banner = 'https://x/b.jpg',
  bool adult = false,
}) =>
    {
      'episode': 3,
      'airingAt': 1797991200 + i * 60,
      'media': {
        'idMal': 3000 + i,
        'title': {'romaji': 'Romaji', 'english': 'English'},
        'coverImage': {'large': cover},
        'bannerImage': banner,
        'description': 'Sinopsis',
        'format': 'TV',
        'isAdult': adult,
      },
    };

void main() {
  test('cover/banner URL rusak utuh + partial', () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, cover: 'bukan url'),
      _entry(2, banner: '/relatif/b.jpg'),
      _entry(3, cover: 'ftp://x/c.jpg'),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(out.first.coverUrl, 'https://x/c.jpg');
    expect(out[1].coverUrl, 'bukan url');
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin sah https/http + null sah + adult rusak tanpa partial',
      () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, cover: 'http://x/c.jpg', banner: null),
      _entry(2, cover: 'bukan url', banner: 'juga bukan', adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 2);
    expect(out.last.coverUrl, 'http://x/c.jpg');
    expect(out.last.bannerUrl, isNull);
    expect(svc.lastFetchPartial, isFalse);
  });
}
