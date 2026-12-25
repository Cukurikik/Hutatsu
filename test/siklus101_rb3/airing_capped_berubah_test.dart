import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus101 RB3 luna: capped -> capped berubah
// antar-halaman belum dinilai (cek siklus98/99
// hanya prev uncapped). Probe AniList nyata
// segar 23 Des dari luna (query+header produksi,
// jendela 1797897600..1798502400): page1 50
// hasNext=true last=100 total=5000 capped,
// page2 38 hasNext=false last=2 total=88,
// page3 0 hasNext=false last=3 total=100 —
// capped hanya bentuk awal 5000/100 lalu menjadi
// akurat uncapped. Capped berikutnya yang
// total/lastPage-nya berubah (5000/101 atau
// 5100/102) adalah jadwal bergeser/respons
// rusak antar-request, entri bisa hilang/
// berlebih senyap tanpa banner. Partial
// fail-closed, entri utuh, hasNext tidak
// diubah, request tidak ditambah. Capped sama
// persis lalu uncapped dan capped -> uncapped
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
  test('capped lastPage berubah antar-halaman = partial', () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: 100, total: 5000),
      2: (count: 50, hasNext: true, last: 101, total: 5000),
      3: (count: 38, hasNext: false, last: 3, total: 138),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1, 2, 3]);
    expect(out.length, 138);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('capped total berubah di tengah = partial', () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: 100, total: 5000),
      2: (count: 50, hasNext: true, last: 102, total: 5100),
      3: (count: 38, hasNext: false, last: 3, total: 138),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1, 2, 3]);
    expect(out.length, 138);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin capped sama lalu uncapped utuh', () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: 100, total: 5000),
      2: (count: 50, hasNext: true, last: 100, total: 5000),
      3: (count: 38, hasNext: false, last: 3, total: 138),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1, 2, 3]);
    expect(out.length, 138);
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
