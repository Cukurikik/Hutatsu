import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus95 RB3 luna: urutan airingAt mentah dalam
// halaman belum dicek silang sort:TIME. Probe
// AniList nyata 23 Des dari luna (jendela minggu
// ini, query persis produksi): page1 50 entri
// hasNext=true current=1 last=100 total=5000
// capped perPage=50 sorted menaik, page2 38
// hasNext=false current=2 last=2 total=88 sorted
// menaik dan entri pertama >= terakhir page1,
// page3 0 current=3 last=3 total=100, kosong
// last=1 total=0. AiringAt menurun dalam halaman
// adalah respons bergeser/proksi yang melanggar
// sort:TIME (entri bisa hilang/tertukar senyap).
// Partial fail-closed, entri utuh, hasNext tidak
// diubah, request tidak ditambah. Bentuk probe
// menaik, sama persis (tie), kosong pin utuh;
// airingAt bukan int tidak dinilai urutan ini
// (dibuang parse per-entri lama).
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
  test('airingAt menurun dalam halaman = partial utuh', () async {
    final adapter = _Adapter({
      1: (offsets: [7200, 3600], hasNext: false, last: 1, total: 2),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 2);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('airingAt menurun di halaman berikut = partial utuh',
      () async {
    final adapter = _Adapter({
      1: (
        offsets: [for (var i = 0; i < 50; i++) 3600 + i * 60],
        hasNext: true,
        last: 100,
        total: 5000
      ),
      2: (
        offsets: [for (var i = 0; i < 38; i++) 3600 + (37 - i) * 60],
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

  test('pin bentuk probe menaik tie dan kosong utuh', () async {
    final adapter = _Adapter({
      1: (
        offsets: [for (var i = 0; i < 50; i++) 3600 + i * 60],
        hasNext: true,
        last: 100,
        total: 5000
      ),
      2: (
        // Siklus96: offsets meneruskan page1 (probe:
        // entri pertama >= terakhir page1), bukan
        // mengulang dari 3600.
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
      1: (offsets: [3600, 3600], hasNext: false, last: 1, total: 2),
    });
    final svc2 = AiringService(Dio()..httpClientAdapter = tie);
    expect(
        (await svc2.weekAiring(now: DateTime(2026, 12, 23, 12))).length,
        2);
    expect(svc2.lastFetchPartial, isFalse);
    final empty = _Adapter({
      1: (offsets: <int>[], hasNext: false, last: 1, total: 0),
    });
    final svc3 = AiringService(Dio()..httpClientAdapter = empty);
    expect(await svc3.weekAiring(now: DateTime(2026, 12, 23, 12)),
        isEmpty);
    expect(svc3.lastFetchPartial, isFalse);
  });
}
