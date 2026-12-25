import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus98 RB3 luna: total/lastPage tak konsisten
// antar-halaman uncapped belum dicek silang (sisa
// siklus97). Probe AniList nyata 23 Des dari luna
// (query+header produksi, jendela
// 1797897600..1798502400): page1 50 hasNext=true
// last=100 total=5000 capped, page2 38
// hasNext=false last=2 total=88, page3 0
// hasNext=false last=3 total=100, kosong 0
// hasNext=false last=1 total=0. Page1 capped ->
// page2 uncapped sah bentuk probe, tidak dinilai.
// Dua halaman uncapped berurutan yang totalnya
// berubah (isi akhir cocok sisa total baru, jadi
// cek siklus92/94 lolos) adalah jadwal bergeser
// antar-request: entri bisa hilang/berlebih
// senyap tanpa banner. Partial fail-closed, entri
// utuh, hasNext tidak diubah, request tidak
// ditambah. Uncapped konsisten + capped->uncapped
// bentuk probe pin utuh.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.pages);
  final Map<int, ({int count, bool hasNext, int last, int total})> pages;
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
    Map<String, Object?> entry(int i) => {
          'episode': 1,
          'airingAt': start + (page - 1) * 3600 + i * 60,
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
            for (var i = 0; i < spec.count; i++) entry(i),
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
  test('total uncapped berubah antar-halaman = partial', () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: 2, total: 88),
      2: (count: 50, hasNext: false, last: 2, total: 100),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1, 2]);
    expect(out.length, 100);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('total uncapped berubah di halaman tengah = partial', () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: 3, total: 138),
      2: (count: 50, hasNext: true, last: 3, total: 138),
      3: (count: 50, hasNext: false, last: 3, total: 150),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1, 2, 3]);
    expect(out.length, 150);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin uncapped konsisten utuh', () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: 2, total: 88),
      2: (count: 38, hasNext: false, last: 2, total: 88),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1, 2]);
    expect(out.length, 88);
    expect(svc.lastFetchPartial, isFalse);
  });

  test('pin capped ke uncapped bentuk probe utuh', () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: 100, total: 5000),
      2: (count: 38, hasNext: false, last: 2, total: 88),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1, 2]);
    expect(out.length, 88);
    expect(svc.lastFetchPartial, isFalse);
  });
}
