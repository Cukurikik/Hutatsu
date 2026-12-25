import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus105 RB3 luna: isi halaman MELEBIHI
// sisa total uncapped (count >
// total-(page-1)*50) tapi hasNextPage=true
// belum ditandai — siklus104 hanya menilai
// count persis sama sisa, cek total siklus92
// hanya total < isi halaman ini saja dan
// akhir diklaim. Halaman berikut pasti
// hantu/kosong, jadwal bergeser senyap +
// request terbuang. Probe AniList nyata
// segar 23 Des dari luna (query produksi,
// jendela 1797984000..1798588800): page1 50
// hasNext=true last=100 total=5000 capped,
// page2 31 hasNext=false last=2 total=81
// (31 = 81-50 persis sisa total,
// hasNext=false), page3 0 hasNext=false
// last=3 total=100. Partial fail-closed,
// entri utuh, hasNext tidak diubah, request
// tidak ditambah. Bentuk probe, isi belum
// menghabiskan total, dan total absen pin
// utuh.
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
  test('isi 39 melebihi sisa total 88 di page2 hasNext=true = partial',
      () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: null, total: 88),
      2: (count: 39, hasNext: true, last: null, total: 88),
      3: (count: 0, hasNext: false, last: null, total: 88),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1, 2, 3]);
    expect(out.length, 89);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('isi 32 melebihi sisa total 81 di page2 hasNext=true = partial',
      () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: null, total: 81),
      2: (count: 32, hasNext: true, last: null, total: 81),
      3: (count: 0, hasNext: false, last: null, total: 81),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1, 2, 3]);
    expect(out.length, 82);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin bentuk probe sisa persis hasNext=false utuh', () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: 100, total: 5000),
      2: (count: 31, hasNext: false, last: 2, total: 81),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1, 2]);
    expect(out.length, 81);
    expect(svc.lastFetchPartial, isFalse);
  });

  test('pin isi belum menghabiskan total hasNext=true utuh', () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: 3, total: 138),
      2: (count: 50, hasNext: true, last: 3, total: 138),
      3: (count: 38, hasNext: false, last: 3, total: 138),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1, 2, 3]);
    expect(out.length, 138);
    expect(svc.lastFetchPartial, isFalse);
  });

  test('pin total absen isi lebih hasNext=false tidak dinilai', () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: 2, total: null),
      2: (count: 39, hasNext: false, last: 2, total: null),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1, 2]);
    expect(out.length, 89);
    expect(svc.lastFetchPartial, isFalse);
  });
}
