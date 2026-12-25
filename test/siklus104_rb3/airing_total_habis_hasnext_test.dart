import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus104 RB3 luna: isi halaman persis
// menghabiskan total uncapped (count ==
// total-(page-1)*50) tapi hasNextPage=true
// selagi lastPage absen belum ditandai
// (lastPage hadir bentuk ini sudah kena
// cek ceil siklus94 / kontradiksi
// siklus89) — halaman berikut pasti
// hantu/kosong, jadwal bergeser senyap +
// request terbuang. Probe AniList nyata
// segar 23 Des dari luna (query produksi,
// jendela 1797897600..1798502400): page1 50
// hasNext=true last=100 total=5000 capped,
// page2 38 hasNext=false last=2 total=88
// (38 = 88-50 persis menghabiskan total,
// hasNext=false), page3 0 hasNext=false
// last=3 total=100. Partial fail-closed,
// entri utuh, hasNext tidak diubah, request
// tidak ditambah. Total capped, total absen,
// isi belum menghabiskan total, dan bentuk
// probe pin utuh.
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
  test('total 88 habis di page2 tapi hasNext=true = partial', () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: null, total: 88),
      2: (count: 38, hasNext: true, last: null, total: 88),
      3: (count: 0, hasNext: false, last: null, total: 88),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1, 2, 3]);
    expect(out.length, 88);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('total 50 habis di page1 tapi hasNext=true = partial', () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: null, total: 50),
      2: (count: 0, hasNext: false, last: null, total: 50),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1, 2]);
    expect(out.length, 50);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin bentuk probe total habis hasNext=false utuh', () async {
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

  test('pin total absen hasNext=true tidak dinilai', () async {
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
}
