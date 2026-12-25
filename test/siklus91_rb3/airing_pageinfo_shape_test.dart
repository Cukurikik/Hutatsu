import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus91 RB3 luna: bentuk pageInfo vs isi halaman
// tidak dicek silang. Probe AniList nyata 23 Des dari
// luna (header app, jendela minggu ini): page1 50
// entri hasNext=true current=1 last=100 total=5000
// capped perPage=50 (6 adult), page2 38 entri
// hasNext=false current=2 last=2 total=88, page3 0
// entri current=3 last=3, jendela kosong 0 entri
// last=1 total=0; semua airingAt dalam jendela.
// Query perPage:50 jadi halaman mentah >50 entri
// adalah respons bergeser/proksi menggabung halaman;
// halaman yang diminta melewati lastPage
// (page>lastPage, currentPage absen) juga respons
// bergeser — dua-duanya partial fail-closed sekelas
// kontradiksi pageInfo siklus88/89, entri utuh,
// request tidak ditambah. Halaman pendek+hasNext
// tidak ditandai (pin lama halaman abstrak 1 entri
// siklus79-89, jujur). Halaman penuh hasNext /
// pendek terakhir / kosong lastPage==page pin utuh
// bentuk probe nyata.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.pages);
  // page -> (jumlah entri mentah, hasNext, lastPage,
  // currentPage atau null bila absen)
  final Map<int, ({int count, bool hasNext, int last, int? current})>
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
            if (spec.current != null) 'currentPage': spec.current,
            'lastPage': spec.last,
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
  test('halaman mentah lebih dari perPage 50 = partial utuh',
      () async {
    final adapter = _Adapter({
      1: (count: 51, hasNext: false, last: 1, current: 1),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 51);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('page melewati lastPage tanpa currentPage = partial',
      () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: 2, current: 1),
      2: (count: 5, hasNext: false, last: 1, current: null),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1, 2]);
    expect(out.length, 55);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin bentuk probe nyata penuh+pendek terakhir utuh',
      () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: 100, current: 1),
      2: (count: 38, hasNext: false, last: 2, current: 2),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(out.length, 88);
    expect(svc.lastFetchPartial, isFalse);
  });

  test('pin kosong lastPage sama page utuh tanpa partial',
      () async {
    final adapter = _Adapter({
      1: (count: 0, hasNext: false, last: 1, current: 1),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(out, isEmpty);
    expect(svc.lastFetchPartial, isFalse);
  });
}
