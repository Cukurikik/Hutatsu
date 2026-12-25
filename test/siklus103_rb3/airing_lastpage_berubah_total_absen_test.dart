import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus103 RB3 luna: lastPage berubah
// antar-halaman selagi total absen di salah
// satu/kedua halaman belum ditandai (cek
// antar-halaman siklus98-101 hanya jalan
// bila kedua total hadir). Probe AniList
// nyata segar 23 Des dari luna (query+header
// produksi, jendela 1797897600..1798502400):
// page1 50 hasNext=true last=100 total=5000
// capped persis, page2 38 hasNext=false
// last=2 total=88, page3 0 hasNext=false
// last=3 total=100 — lastPage hanya berubah
// pada transisi capped->uncapped dengan
// total hadir dua-duanya. LastPage berubah
// tanpa total capped itu = jadwal bergeser
// antar-request senyap. Partial fail-closed,
// entri utuh, hasNext tidak diubah, request
// tidak ditambah. LastPage stabil total
// absen, capped->uncapped bentuk probe, dan
// lastPage absen pin utuh.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.pages);
  final Map<int, ({int count, bool hasNext, int? last, int? total})> pages;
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
            if (spec.total != null) 'total': spec.total,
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
  test('lastPage 3 ke 2 total absen dua halaman = partial', () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: 3, total: null),
      2: (count: 38, hasNext: false, last: 2, total: null),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1, 2]);
    expect(out.length, 88);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('lastPage berubah total absen halaman tengah = partial', () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: 4, total: 188),
      2: (count: 50, hasNext: true, last: 3, total: null),
      3: (count: 50, hasNext: true, last: 4, total: 188),
      4: (count: 38, hasNext: false, last: 4, total: 188),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1, 2, 3, 4]);
    expect(out.length, 188);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin lastPage stabil total absen utuh', () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: 2, total: null),
      2: (count: 38, hasNext: false, last: 2, total: null),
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

  test('pin lastPage absen halaman akhir tidak dinilai', () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: 2, total: null),
      2: (count: 38, hasNext: false, last: null, total: null),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1, 2]);
    expect(out.length, 88);
    expect(svc.lastFetchPartial, isFalse);
  });
}
