import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus102 RB3 luna: capped satu halaman yang
// bukan pasangan persis 5000/100 belum ditandai
// (sisa siklus101). Probe AniList nyata segar
// 23 Des dari luna (query+header produksi,
// jendela 1797897600..1798502400): page1 50
// hasNext=true last=100 total=5000 capped
// persis, page2 38 hasNext=false last=2
// total=88, page3 0 hasNext=false last=3
// total=100. Capped hanya bentuk 5000/100;
// page1 5000/101 atau 5100/102 lalu uncapped
// akurat lolos cek siklus100 (total tidak
// melewati kapasitas lastPage*50) dan cek
// antar-halaman siklus101 (capped->uncapped
// bentuk probe) — jadwal bergeser/respons
// rusak senyap tanpa banner. Partial
// fail-closed per-halaman, entri utuh,
// hasNext tidak diubah, request tidak
// ditambah. Capped persis 5000/100 lalu
// uncapped dan capped sama antar-halaman pin
// utuh; total capped lastPage absen tidak
// dinilai (respons lama).
class _Adapter implements HttpClientAdapter {
  _Adapter(this.pages);
  final Map<int, ({int count, bool hasNext, int? last, int total})> pages;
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
            if (spec.last != null) 'lastPage': spec.last,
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
  test('capped 5000/101 halaman pertama = partial', () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: 101, total: 5000),
      2: (count: 38, hasNext: false, last: 2, total: 88),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1, 2]);
    expect(out.length, 88);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('capped 5100/102 halaman pertama = partial', () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: 102, total: 5100),
      2: (count: 38, hasNext: false, last: 2, total: 88),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1, 2]);
    expect(out.length, 88);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin capped persis 5000/100 ke uncapped utuh', () async {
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

  test('pin capped total lastPage absen tidak dinilai', () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: null, total: 5000),
      2: (count: 38, hasNext: false, last: 2, total: 88),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1, 2]);
    expect(out.length, 88);
    expect(svc.lastFetchPartial, isFalse);
  });
}
