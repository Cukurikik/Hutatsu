import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus118 RB3 luna: media.format hadir
// string non-kosong non-adult tapi bukan
// anggota enum MediaFormat AniList
// {TV, TV_SHORT, MOVIE, SPECIAL, OVA,
// ONA, MUSIC, MANGA, NOVEL, ONE_SHOT}
// sebelumnya lolos sebagai format rusak
// senyap tanpa partial — query selalu
// meminta format, probe AniList nyata
// segar 23 Des dari luna (header produksi
// AniListGraphql, jendela
// 1797984000..1798588800): page1 50
// hasNext=true last=100 total=5000
// adult=6 format TV24/ONA12/TV_SHORT8/
// OVA6 desc clean49/null1 romaji alnum50
// english alnum36/null14, page2 30
// hasNext=false last=2 total=80 adult=0
// format TV19/ONA9/TV_SHORT2 desc
// clean30 romaji alnum30 english
// alnum19/null11, page3 0 last=3
// total=100. Entri tetap utuh format apa
// adanya, partial fail-closed saja,
// request tidak ditambah. Null/absen
// pin siklus115 sah tanpa partial, adult
// format asing tetap dibuang SFW tanpa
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
  Object? format = 'TV',
  bool adult = false,
  bool omitFormat = false,
}) =>
    {
      'episode': 3,
      'airingAt': 1797991200 + i * 60,
      'media': {
        'idMal': 3000 + i,
        'title': {'romaji': 'Romaji', 'english': 'English'},
        'coverImage': {'large': 'https://x/c.jpg'},
        'bannerImage': 'https://x/b.jpg',
        'description': 'Sinopsis',
        if (!omitFormat) 'format': format,
        'isAdult': adult,
      },
    };

void main() {
  test('format enum asing utuh + partial', () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, format: 'BOGUS'),
      _entry(2, format: 'tv'),
      _entry(3, format: 'TV '),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(out.first.format, 'TV');
    expect(out[1].format, 'BOGUS');
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin enum sah + null/absen + adult asing tanpa partial',
      () async {
    final adapter = _Adapter([
      _entry(0, format: 'MOVIE'),
      _entry(1, format: 'TV_SHORT'),
      _entry(2, format: null),
      _entry(3, omitFormat: true),
      _entry(4, format: 'BOGUS', adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(out.first.format, 'MOVIE');
    expect(out[2].format, '');
    expect(svc.lastFetchPartial, isFalse);
  });
}
