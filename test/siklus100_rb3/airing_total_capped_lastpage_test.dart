import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus100 RB3 luna: total capped x lastPage
// belum dicek silang kapasitasnya. Probe AniList
// nyata segar 23 Des dari luna (query+header
// produksi, jendela 1797897600..1798502400):
// page1 50 hasNext=true last=100 total=5000
// capped (5000 = 100*50 persis), page2 38
// hasNext=false last=2 total=88, page3 0
// hasNext=false last=3 total=100. Total capped
// 5000 dengan lastPage 2/99 berarti kapasitas
// halaman yang diklaim (100/4950) lebih kecil
// dari total yang diklaim — bentuk campuran
// capped/accurate tidak pernah bentuk probe,
// jadwal bergeser/respons rusak, entri bisa
// hilang senyap tanpa banner. Partial
// fail-closed, entri utuh, hasNext tidak
// diubah, request tidak ditambah. Capped
// 5000/100 -> uncapped 88/2 bentuk probe dan
// uncapped konsisten pin utuh.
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
  test('total capped lastPage kecil = partial', () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: 2, total: 5000),
      2: (count: 38, hasNext: false, last: 2, total: 88),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1, 2]);
    expect(out.length, 88);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('total capped lastPage 99 di tengah = partial', () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: 100, total: 5000),
      2: (count: 50, hasNext: true, last: 99, total: 5000),
      3: (count: 38, hasNext: false, last: 3, total: 138),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1, 2, 3]);
    expect(out.length, 138);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin capped 5000/100 ke uncapped utuh', () async {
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
}
