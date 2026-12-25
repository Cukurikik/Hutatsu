import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus116 RB3 luna: title hadir bukan
// Map atau romaji/english hadir non-null
// bukan string non-kosong non-adult
// sebelumnya degrade judul/altTitle
// senyap tanpa partial bila judul lain
// sah menyelamatkan entri — query selalu
// meminta title { romaji english }, probe
// AniList nyata segar 23 Des dari luna
// (header produksi AniListGraphql,
// jendela 1797984000..1798588800): page1
// 50 hasNext=true last=100 total=5000
// perPage=50 adult=6 titleMap50 romaji
// str50 english str36/null14 bad0, page2
// 30 hasNext=false last=2 total=80
// adult=0 titleMap30 romaji str30 english
// str19/null11, page3 0 hasNext=false
// last=3 total=100. Entri rusak tetap
// utuh degrade (pin77 tidak dilemahkan),
// partial fail-closed saja, request tidak
// ditambah. English null sah probe dan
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
  Object? title = const {'romaji': 'Romaji', 'english': 'English'},
  bool adult = false,
}) =>
    {
      'episode': 3,
      'airingAt': 1797991200 + i * 60,
      'media': {
        'idMal': 3000 + i,
        'title': title,
        'coverImage': {'large': 'https://x/c.jpg'},
        'bannerImage': 'https://x/b.jpg',
        'description': 'Sinopsis',
        'format': 'TV',
        'isAdult': adult,
      },
    };

void main() {
  test('title romaji/english rusak utuh degrade + partial', () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, title: {'romaji': 'Romaji Satu', 'english': 42}),
      _entry(2, title: {'romaji': '', 'english': 'English Dua'}),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 3);
    expect(out.first.title, 'English');
    expect(out.first.altTitle, 'Romaji');
    expect(out[1].title, 'Romaji Satu');
    expect(out[1].altTitle, isNull);
    expect(out[2].title, 'English Dua');
    expect(out[2].altTitle, isNull);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin sah + english null sah + adult rusak tanpa partial',
      () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, title: {'romaji': 'Romaji Satu', 'english': null}),
      _entry(2, title: {'romaji': 42, 'english': 42}, adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 2);
    expect(out.first.title, 'English');
    expect(out.last.title, 'Romaji Satu');
    expect(svc.lastFetchPartial, isFalse);
  });

  test('title bukan Map dibuang + partial, saudara utuh', () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, title: 'bukan-map'),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 1);
    expect(out.first.title, 'English');
    expect(svc.lastFetchPartial, isTrue);
  });
}
