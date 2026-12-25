import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus92 RB3 luna: pageInfo.total tidak diminta
// query dan tidak dicek silang. Probe AniList nyata
// 23 Des dari luna (header app, jendela minggu ini):
// page1 50 entri hasNext=true current=1 last=100
// total=5000 capped perPage=50, page2 38 entri
// hasNext=false current=2 last=2 total=88; 88 entri
// 6 adult, 87 deskripsi, nol entity HTML, nol judul
// english+romaji kosong, nol cover large kosong.
// Total kontradiksi isi: total lebih kecil dari isi
// halaman mentah ini saja, atau akhir diklaim
// (hasNext=false/lastPage<=page) padahal total
// melewati kapasitas halaman terambil (page*50) =
// entri hilang senyap. Total hadir tapi bukan int
// >=0 = cek silang mati senyap sekelas lastPage
// rusak siklus89. Semuanya partial fail-closed,
// entri utuh, request tidak ditambah. Total capped
// 5000 di page1 hasNext=true bentuk probe dan
// total=88 akhir page2 (<=100) pin utuh; total
// absen (respons lama) tidak ditandai.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.pages);
  // page -> (jumlah entri mentah, hasNext, lastPage,
  // total atau null bila absen; Object? untuk tipe rusak)
  final Map<int, ({int count, bool hasNext, int last, Object? total})>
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
  test('total lebih kecil dari isi halaman = partial utuh',
      () async {
    final adapter = _Adapter({
      1: (count: 38, hasNext: false, last: 1, total: 5),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 38);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('akhir diklaim padahal total lewati kapasitas = partial',
      () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: 100, total: 5000),
      2: (count: 38, hasNext: false, last: 2, total: 5000),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1, 2]);
    expect(out.length, 88);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('total tipe rusak = partial utuh', () async {
    final adapter = _Adapter({
      1: (count: 3, hasNext: false, last: 1, total: '88'),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(out.length, 3);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin bentuk probe nyata total capped+88 utuh', () async {
    final adapter = _Adapter({
      1: (count: 50, hasNext: true, last: 100, total: 5000),
      2: (count: 38, hasNext: false, last: 2, total: 88),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(out.length, 88);
    expect(svc.lastFetchPartial, isFalse);
  });

  test('pin total absen dan kosong total nol utuh', () async {
    final adapter = _Adapter({
      1: (count: 0, hasNext: false, last: 1, total: 0),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(out, isEmpty);
    expect(svc.lastFetchPartial, isFalse);
    final adapter2 = _Adapter({
      1: (count: 3, hasNext: false, last: 1, total: null),
    });
    final svc2 = AiringService(Dio()..httpClientAdapter = adapter2);
    final out2 = await svc2.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(out2.length, 3);
    expect(svc2.lastFetchPartial, isFalse);
  });
}
