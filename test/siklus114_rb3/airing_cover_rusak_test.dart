import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus114 RB3 luna: coverImage hadir
// bukan Map atau coverImage.large hadir
// non-null bukan string non-kosong
// sebelumnya degrade coverUrl null senyap
// tanpa partial — query selalu meminta
// coverImage { large }, probe AniList
// nyata segar 23 Des dari luna (header
// produksi AniListGraphql, jendela
// 1797951600..1798556400): page1 50
// hasNext=true last=100 total=5000
// perPage=50 adult=6 format str50
// banner str24/null26 desc str49/null1
// cover.large str50 null0 bad0 idMal
// int46 null4 bad0 episode bad0, page2
// 33 hasNext=false last=2 total=83
// adult=0 cover str33 idMal int31 null2
// bad0, page3 0 hasNext=false last=3
// total=100. Entri rusak tetap utuh
// coverUrl null (pin77 degrade tidak
// dilemahkan), partial fail-closed saja,
// request tidak ditambah. Cover large
// null/absen pin abstrak lama dan adult
// cover rusak tetap dibuang SFW tanpa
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

Map<String, Object?> _entry(int i, Object? cover, {bool adult = false}) => {
      'episode': 3,
      'airingAt': 1797991200 + i * 60,
      'media': {
        'idMal': 3000 + i,
        'title': {'romaji': 'Acara $i', 'english': null},
        'coverImage': cover,
        'bannerImage': null,
        'description': null,
        'format': 'TV',
        'isAdult': adult,
      },
    };

void main() {
  test('cover rusak utuh coverUrl null + partial, sah utuh', () async {
    final adapter = _Adapter([
      _entry(0, {'large': 'https://x/c.jpg'}),
      _entry(1, {'large': 42}),
      _entry(2, {'large': ''}),
      _entry(3, 'bukan-map'),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(out.first.coverUrl, 'https://x/c.jpg');
    expect(out.skip(1).every((e) => e.coverUrl == null), isTrue);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin cover sah + null sah + adult cover rusak tanpa partial',
      () async {
    final adapter = _Adapter([
      _entry(0, {'large': 'https://x/c.jpg'}),
      _entry(1, {'large': null}),
      _entry(2, {'large': 42}, adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 2);
    expect(out.first.coverUrl, 'https://x/c.jpg');
    expect(out.last.coverUrl, isNull);
    expect(svc.lastFetchPartial, isFalse);
  });
}
