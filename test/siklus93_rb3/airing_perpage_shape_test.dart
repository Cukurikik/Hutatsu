import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus93 RB3 luna: pageInfo.perPage tidak diminta
// query dan tidak dicek silang. Probe AniList nyata
// 23 Des dari luna (header app, jendela minggu ini):
// page1 50 entri hasNext=true current=1 last=100
// total=5000 perPage=50, page2 38 entri
// hasNext=false current=2 last=2 total=88
// perPage=50. Query meminta perPage:50, jadi
// perPage respons bukan 50 (proksi bergeser
// mengganti ukuran halaman: kapasitas page*50
// cek total siklus92 dan cap halaman siklus91
// tidak lagi cocok isi), perPage hadir tapi bukan
// int positif (cek silang mati senyap sekelas
// lastPage rusak siklus89), atau isi mentah
// melewati perPage yang diklaim = partial
// fail-closed, entri utuh, request tidak
// ditambah. Bentuk probe perPage=50 dan perPage
// absen (respons lama) pin utuh.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.pages);
  // page -> (jumlah entri mentah, hasNext, lastPage,
  // total, perPage atau null bila absen)
  final Map<int,
          ({int count, bool hasNext, int last, int total, Object? perPage})>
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
    Map<String, Object?> entry(int i) => {
          'episode': 1,
          'airingAt': start + 3600 + (page - 1) * 3000 + i * 60,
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
            if (spec.perPage != null) 'perPage': spec.perPage,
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
  test('perPage bukan 50 = partial utuh', () async {
    final adapter = _Adapter({
      1: (count: 25, hasNext: true, last: 4, total: 88, perPage: 25),
      2: (count: 25, hasNext: true, last: 4, total: 88, perPage: 25),
      3: (count: 25, hasNext: true, last: 4, total: 88, perPage: 25),
      4: (count: 13, hasNext: false, last: 4, total: 88, perPage: 25),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(out.length, 88);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('isi mentah melewati perPage diklaim = partial', () async {
    final adapter = _Adapter({
      1: (count: 38, hasNext: false, last: 1, total: 38, perPage: 10),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 38);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('perPage tipe rusak = partial utuh', () async {
    final adapter = _Adapter({
      1: (count: 3, hasNext: false, last: 1, total: 3, perPage: '50'),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(out.length, 3);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin bentuk probe nyata perPage 50 utuh', () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: 100, total: 5000, perPage: 50),
      2: (count: 38, hasNext: false, last: 2, total: 88, perPage: 50),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(out.length, 88);
    expect(svc.lastFetchPartial, isFalse);
  });

  test('pin perPage absen utuh', () async {
    final adapter = _Adapter({
      1: (count: 3, hasNext: false, last: 1, total: 3, perPage: null),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(out.length, 3);
    expect(svc.lastFetchPartial, isFalse);
  });
}
