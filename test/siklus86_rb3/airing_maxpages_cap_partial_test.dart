import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus86 RB3 luna: cap maxPages=10 senyap — halaman
// ke-10 masih hasNextPage=true berarti jadwal terpotong
// di cap, tapi lastFetchPartial tetap false dan banner
// siklus81 tidak muncul (sekelas pageInfo rusak
// siklus85). Probe AniList nyata 23 Des dari luna:
// minggu ini total 88, 2 halaman (50+38), jadi cap
// belum terpicu hari ini; minggu sibuk >500 entri
// (termasuk adult, filter SFW sesudah fetch) yang
// memicunya. Fix akar: berhenti karena cap padahal
// hasNext = partial fail-closed, entri utuh, request
// tidak ditambah (hemat ratelimit siklus84 utuh).
class _Adapter implements HttpClientAdapter {
  _Adapter(this.hasNextPages);
  final Set<int> hasNextPages;
  final requested = <int>[];

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final data = options.data as Map;
    final page = (data['variables'] as Map)['page'] as int;
    requested.add(page);
    final body = {
      'data': {
        'Page': {
          'pageInfo': {'hasNextPage': hasNextPages.contains(page)},
          'airingSchedules': [
            {
              'episode': page,
              'airingAt': 1798000000 + page * 3600,
              'media': {
                'idMal': page,
                'title': {'romaji': 'Show$page', 'english': null},
                'coverImage': {'large': null},
                'bannerImage': null,
                'description': null,
                'format': 'TV',
                'isAdult': false,
              },
            },
          ],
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

({AiringService svc, _Adapter adapter}) _service(Set<int> hasNext) {
  final adapter = _Adapter(hasNext);
  final dio = Dio()..httpClientAdapter = adapter;
  return (svc: AiringService(dio), adapter: adapter);
}

void main() {
  test('cap 10 halaman hasNext terus: partial, 10 request',
      () async {
    final (:svc, :adapter) =
        _service({1, 2, 3, 4, 5, 6, 7, 8, 9, 10});
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23));
    expect(out.length, 10);
    expect(svc.lastFetchPartial, isTrue);
    expect(adapter.requested, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]);
  });

  test('pin: berhenti hasNext=false di halaman 10 bukan partial',
      () async {
    final (:svc, :adapter) =
        _service({1, 2, 3, 4, 5, 6, 7, 8, 9});
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23));
    expect(out.length, 10);
    expect(svc.lastFetchPartial, isFalse);
    expect(adapter.requested, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]);
  });

  test('pin: 2 halaman selesai bukan partial (probe nyata 88)',
      () async {
    final (:svc, :adapter) = _service({1});
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23));
    expect(out.length, 2);
    expect(svc.lastFetchPartial, isFalse);
    expect(adapter.requested, [1, 2]);
  });
}
