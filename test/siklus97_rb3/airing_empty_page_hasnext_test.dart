import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus97 RB3 luna: halaman kosong + hasNextPage
// belum ditandai (sisa siklus96: pendek/kosong +
// hasNext tidak ditandai; pendek tetap pin abstrak
// lama, kosong diambil siklus ini). Probe AniList
// nyata 23 Des dari luna (query+header produksi,
// jendela 1797897600..1798502400): page1 50
// hasNext=true last=100 total=5000 capped
// first=1797904800 last=1798272000, page2 38
// hasNext=false last=2 total=88 first=1798273800
// last=1798466400, page3 0 hasNext=false last=3
// total=100, jendela kosong 0 hasNext=false last=1
// total=0 — halaman kosong nyata selalu
// hasNext=false. Kosong yang mengaku hasNext=true
// adalah entri halaman itu hilang senyap (jadwal
// bolong tanpa banner). Partial fail-closed, entri
// utuh, hasNext tidak diubah (halaman berikut tetap
// diambil), request tidak ditambah. Kosong akhir
// hasNext=false bentuk probe pin utuh.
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
  test('page1 kosong mengaku hasNext = partial, entri berikut utuh',
      () async {
    final adapter = _Adapter({
      1: (offsets: const [], hasNext: true, last: 100, total: 5000),
      2: (
        offsets: [for (var i = 0; i < 38; i++) 6600 + i * 60],
        hasNext: false,
        last: 2,
        total: 88
      ),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1, 2]);
    expect(out.length, 38);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('halaman tengah kosong mengaku hasNext = partial', () async {
    final adapter = _Adapter({
      1: (
        offsets: [for (var i = 0; i < 50; i++) 3600 + i * 60],
        hasNext: true,
        last: 100,
        total: 5000
      ),
      2: (offsets: const [], hasNext: true, last: 100, total: 5000),
      3: (
        offsets: [for (var i = 0; i < 38; i++) 6600 + i * 60],
        hasNext: false,
        last: 3,
        total: 138
      ),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1, 2, 3]);
    expect(out.length, 88);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin kosong akhir hasNext=false bentuk probe utuh', () async {
    final adapter = _Adapter({
      1: (offsets: const [], hasNext: false, last: 1, total: 0),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out, isEmpty);
    expect(svc.lastFetchPartial, isFalse);
  });
}
