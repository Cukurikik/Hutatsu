import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus115 RB3 luna: bannerImage/
// description/format hadir non-null bukan
// string non-kosong non-adult sebelumnya
// degrade bannerUrl/synopsis null dan
// format kosong senyap tanpa partial —
// query selalu meminta ketiganya, probe
// AniList nyata segar 23 Des dari luna
// (header produksi AniListGraphql,
// jendela 1797951600..1798556400): page1
// 50 hasNext=true last=100 total=5000
// perPage=50 adult=6 banner str24/null26
// desc str49/null1 format str50 bad0
// cover str50 idMal int46/null4 episode
// bad0, page2 33 hasNext=false last=2
// total=83 adult=0 banner str9/null24
// desc str33 format str33 cover str33,
// page3 0 hasNext=false last=3
// total=100. Entri rusak tetap utuh
// degrade (pin77 tidak dilemahkan),
// partial fail-closed saja, request tidak
// ditambah. Banner/desc/format null sah
// probe/pin abstrak lama dan adult rusak
// tetap dibuang SFW tanpa partial.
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
  Object? banner = 'https://x/b.jpg',
  Object? description = 'Sinopsis',
  Object? format = 'TV',
  bool adult = false,
}) =>
    {
      'episode': 3,
      'airingAt': 1797991200 + i * 60,
      'media': {
        'idMal': 3000 + i,
        'title': {'romaji': 'Acara $i', 'english': null},
        'coverImage': {'large': 'https://x/c.jpg'},
        'bannerImage': banner,
        'description': description,
        'format': format,
        'isAdult': adult,
      },
    };

void main() {
  test('banner/desc/format rusak utuh degrade + partial, sah utuh',
      () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, banner: 42),
      _entry(2, description: ''),
      _entry(3, format: 42),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(out.first.bannerUrl, 'https://x/b.jpg');
    expect(out.first.synopsis, 'Sinopsis');
    expect(out.first.format, 'TV');
    expect(out[1].bannerUrl, isNull);
    expect(out[2].synopsis, isNull);
    expect(out[3].format, '');
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin sah + null sah + adult rusak tanpa partial', () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, banner: null, description: null, format: null),
      _entry(2, banner: 42, description: 42, format: 42, adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 2);
    expect(out.first.bannerUrl, 'https://x/b.jpg');
    expect(out.last.bannerUrl, isNull);
    expect(out.last.format, '');
    expect(svc.lastFetchPartial, isFalse);
  });
}
