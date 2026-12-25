import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus96 RB3 luna: urutan airingAt antar-halaman
// belum dicek silang sort:TIME (sisa siklus95).
// Probe AniList nyata 23 Des dari luna (query
// persis produksi + header produksi): page1 50
// hasNext=true last=100 total=5000 capped
// perPage=50 first=1797904800 last=1798272000
// sorted, page2 38 hasNext=false last=2 total=88
// first=1798273800 (>= last page1) last=1798466400
// sorted, page3 0 last=3 total=100. Halaman
// berikut mulai sebelum akhir halaman sebelumnya
// adalah respons bergeser yang melanggar
// sort:TIME antar-halaman (entri hilang/tertukar
// senyap). Partial fail-closed, entri utuh,
// hasNext tidak diubah, request tidak ditambah.
// Bentuk probe menaik antar-halaman dan tie
// first==last pin utuh.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.pages);
  final Map<int, ({List<int> offsets, bool hasNext, int last, int total})>
      pages;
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
    final start = (vars['start'] as int) + 1;
    final spec = pages[page]!;
    Map<String, Object?> entry(int i, int offset) => {
          'episode': 1,
          'airingAt': start + offset,
          'media': {
            'idMal': 1000 + page * 100 + i,
            'title': {'romaji': 'Show $page-$i', 'english': null},
            'coverImage': {'large': null},
            'bannerImage': null,
            'description': null,
            'format': 'TV',
            'isAdult': false,
          },
        };
    final body = {
      'data': {
        'Page': {
          'pageInfo': {
            'hasNextPage': spec.hasNext,
            'currentPage': page,
            'lastPage': spec.last,
            'total': spec.total,
            'perPage': 50,
          },
          'airingSchedules': [
            for (var i = 0; i < spec.offsets.length; i++)
              entry(i, spec.offsets[i]),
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

void main() {
  test('halaman berikut mulai sebelum akhir sebelumnya = partial',
      () async {
    final adapter = _Adapter({
      1: (
        offsets: [for (var i = 0; i < 50; i++) 3600 + i * 60],
        hasNext: true,
        last: 100,
        total: 5000
      ),
      2: (
        offsets: [for (var i = 0; i < 38; i++) 3600 + i * 60],
        hasNext: false,
        last: 2,
        total: 88
      ),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1, 2]);
    expect(out.length, 88);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('halaman berikut mundur sedikit saja = partial', () async {
    final adapter = _Adapter({
      1: (
        offsets: [for (var i = 0; i < 50; i++) 3600 + i * 60],
        hasNext: true,
        last: 100,
        total: 5000
      ),
      2: (
        offsets: [for (var i = 0; i < 38; i++) 6500 + i * 60],
        hasNext: false,
        last: 2,
        total: 88
      ),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(out.length, 88);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin probe menaik antar-halaman dan tie utuh', () async {
    final adapter = _Adapter({
      1: (
        offsets: [for (var i = 0; i < 50; i++) 3600 + i * 60],
        hasNext: true,
        last: 100,
        total: 5000
      ),
      2: (
        offsets: [for (var i = 0; i < 38; i++) 6600 + i * 60],
        hasNext: false,
        last: 2,
        total: 88
      ),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(out.length, 88);
    expect(svc.lastFetchPartial, isFalse);
    final tie = _Adapter({
      1: (
        offsets: [for (var i = 0; i < 50; i++) 3600 + i * 60],
        hasNext: true,
        last: 100,
        total: 5000
      ),
      2: (
        offsets: [for (var i = 0; i < 38; i++) 6540 + i * 60],
        hasNext: false,
        last: 2,
        total: 88
      ),
    });
    final svc2 = AiringService(Dio()..httpClientAdapter = tie);
    expect(
        (await svc2.weekAiring(now: DateTime(2026, 12, 23, 12))).length,
        88);
    expect(svc2.lastFetchPartial, isFalse);
  });
}
