import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus113 RB3 luna: idMal hadir non-null
// bukan int positif (string/0/negatif)
// sebelumnya degrade malId null senyap tanpa
// partial — query selalu meminta idMal,
// probe AniList nyata segar 23 Des dari luna
// (header produksi AniListGraphql, jendela
// 1797984000..1798588800): page1 50
// hasNext=true last=100 total=5000 capped
// adult=6 idMal int47 null3 bad0, page2 30
// hasNext=false last=2 total=80 idMal int28
// null2 bad0, page3 0 hasNext=false last=3
// total=100, episode bad0. Entri rusak tetap
// utuh malId null (pin77 degrade tidak
// dilemahkan), partial fail-closed saja,
// request tidak ditambah. idMal null sah
// AniList dan adult idMal rusak tetap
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

Map<String, Object?> _entry(int i, Object? idMal, {bool adult = false}) => {
      'episode': 3,
      'airingAt': 1797991200 + i * 60,
      'media': {
        'idMal': idMal,
        'title': {'romaji': 'Acara $i', 'english': null},
        'coverImage': {'large': null},
        'bannerImage': null,
        'description': null,
        'format': 'TV',
        'isAdult': adult,
      },
    };

void main() {
  test('idMal rusak utuh malId null + partial, sah utuh', () async {
    final adapter = _Adapter([
      _entry(0, 3000),
      _entry(1, '3001'),
      _entry(2, 0),
      _entry(3, -5),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(out.first.malId, 3000);
    expect(out.skip(1).every((e) => e.malId == null), isTrue);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin idMal sah + null sah + adult idMal rusak tanpa partial',
      () async {
    final adapter = _Adapter([
      _entry(0, 3000),
      _entry(1, null),
      _entry(2, 'x', adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 2);
    expect(out.first.malId, 3000);
    expect(out.last.malId, isNull);
    expect(svc.lastFetchPartial, isFalse);
  });
}
