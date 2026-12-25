import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus94 RB3 luna: hubungan pageInfo.total x
// lastPage x isi halaman akhir belum dicek silang.
// Probe AniList nyata 23 Des dari luna (jendela
// minggu ini): page1 50 entri hasNext=true
// current=1 last=100 total=5000 capped perPage=50,
// page2 38 hasNext=false current=2 last=2 total=88
// (38 = 88-50 persis), page3 0 current=3 last=3
// total=100, kosong 0 last=1 total=0. LastPage
// melewati ceil(total/50) dengan halaman hantu di
// depan (page<lastPage, total tak capped) dan isi
// mentah halaman akhir tidak sama sisa total
// (total-(page-1)*50) adalah entri hilang/berlebih
// senyap. Partial fail-closed, entri utuh, hasNext
// tidak diubah, request tidak ditambah. Bentuk
// probe, kosong, total absen pin utuh; total
// capped 5000 tidak dinilai hubungan ini.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.pages);
  final Map<int,
          ({int count, bool hasNext, int last, Object? total})>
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
  test('lastPage melewati ceil total = partial utuh', () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: 100, total: 5000),
      2: (count: 38, hasNext: true, last: 5, total: 88),
      3: (count: 0, hasNext: false, last: 3, total: 100),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(out.length, 88);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('isi akhir kurang dari sisa total = partial utuh', () async {
    final adapter = _Adapter({
      1: (count: 10, hasNext: false, last: 1, total: 30),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 10);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('isi akhir melewati sisa total = partial utuh', () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: 100, total: 5000),
      2: (count: 38, hasNext: false, last: 2, total: 60),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(out.length, 88);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin bentuk probe nyata dan kosong utuh', () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: 100, total: 5000),
      2: (count: 38, hasNext: false, last: 2, total: 88),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(out.length, 88);
    expect(svc.lastFetchPartial, isFalse);
    final empty = _Adapter({
      1: (count: 0, hasNext: false, last: 1, total: 0),
    });
    final svc2 = AiringService(Dio()..httpClientAdapter = empty);
    expect(await svc2.weekAiring(now: DateTime(2026, 12, 23, 12)),
        isEmpty);
    expect(svc2.lastFetchPartial, isFalse);
  });

  test('pin total absen utuh', () async {
    final adapter = _Adapter({
      1: (count: 3, hasNext: false, last: 1, total: null),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(out.length, 3);
    expect(svc.lastFetchPartial, isFalse);
  });
}
