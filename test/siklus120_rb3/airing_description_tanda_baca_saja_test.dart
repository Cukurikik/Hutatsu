import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus120 RB3 luna: media.description
// hadir string non-kosong non-adult tapi
// sesudah strip tag HTML _cleanDescription
// hanya tanda-baca/simbol tanpa huruf/
// angka (.../---/***) sebelumnya degrade
// synopsis tanda-baca senyap tanpa
// partial — query selalu meminta
// description(asHtml: false), probe
// AniList nyata segar 23 Des dari luna
// (header produksi AniListGraphql,
// jendela 1797984000..1798588800): page1
// 50 hasNext=true last=100 total=5000
// adult=6 format TV24/ONA12/TV_SHORT8/
// OVA6 descClean49/descNull1/
// descPunctOnly0 romajiAlnum50
// englishAlnum36/null14/punct0, page2 30
// hasNext=false last=2 total=80 adult=0
// format TV19/ONA9/TV_SHORT2
// descClean30/descPunctOnly0
// romajiAlnum30 englishAlnum19/null11/
// punct0, page3 0 last=3 total=100.
// Entri tetap utuh synopsis apa adanya,
// partial fail-closed saja, request tidak
// ditambah. Null/absen pin siklus115 dan
// tag-saja siklus119 tanpa partial baru,
// description berhuruf/angka sesudah tag
// utuh, adult tanda-baca-saja tetap
// dibuang SFW tanpa partial.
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
  Object? description = 'Sinopsis',
  bool adult = false,
  bool omitDescription = false,
}) =>
    {
      'episode': 3,
      'airingAt': 1797991200 + i * 60,
      'media': {
        'idMal': 3000 + i,
        'title': {'romaji': 'Romaji', 'english': 'English'},
        'coverImage': {'large': 'https://x/c.jpg'},
        'bannerImage': 'https://x/b.jpg',
        if (!omitDescription) 'description': description,
        'format': 'TV',
        'isAdult': adult,
      },
    };

void main() {
  test('description tanda-baca-saja utuh + partial', () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, description: '...'),
      _entry(2, description: '---'),
      _entry(3, description: '<i>***</i>'),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(out.first.synopsis, 'Sinopsis');
    expect(out[1].synopsis, '...');
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin berhuruf/angka + null/absen + adult tanpa partial',
      () async {
    final adapter = _Adapter([
      _entry(0, description: '<i>Sinopsis 2!</i><br>lanjut'),
      _entry(1, description: null),
      _entry(2, omitDescription: true),
      _entry(3, description: '...', adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 3);
    expect(out.first.synopsis, 'Sinopsis 2! lanjut');
    expect(svc.lastFetchPartial, isFalse);
  });
}
