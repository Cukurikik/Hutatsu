import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus89 RB3 luna: cek silang pageInfo arah sebaliknya
// siklus88 + tipe rusak. Probe AniList nyata 23 Des dari
// luna (header app): page1 50 entri hasNext=true
// lastPage=100 total=5000 capped, page2 38 entri
// hasNext=false lastPage=2 total=88, page3 0 entri
// lastPage=3, jendela kosong 2035 hasNext=false
// lastPage=1 total=0; semua pageInfo int/bool.
// Kandidat bebas: hasNext=true palsu padahal
// lastPage<=page = fetch halaman hantu sampai cap
// maxPages (buang ratelimit 30/menit) tanpa partial;
// lastPage/currentPage hadir tapi bukan int positif =
// cek silang siklus88 mati senyap sekelas hasNext
// bukan-bool siklus85. Fix akar: lastPage<=page
// mengalahkan hasNext=true (berhenti) + partial
// fail-closed; tipe rusak = partial, entri utuh.
// Absen (respons lama) tetap tidak ditandai.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.pageInfoByPage);
  final Map<int, Map<String, Object?>> pageInfoByPage;
  final pages = <int>[];

  @override
  void close({bool force = false}) {}

  Map<String, Object?> _entry(int airingAt, String title) => {
        'episode': 1,
        'airingAt': airingAt,
        'media': {
          'idMal': 1,
          'title': {'romaji': title, 'english': null},
          'coverImage': {'large': null},
          'bannerImage': null,
          'description': null,
          'format': 'TV',
          'isAdult': false,
        },
      };

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final vars = (options.data as Map)['variables'] as Map;
    final page = vars['page'] as int;
    pages.add(page);
    final start = (vars['start'] as int) + 1;
    final body = {
      'data': {
        'Page': {
          'pageInfo': pageInfoByPage[page] ??
              {'hasNextPage': false, 'currentPage': page, 'lastPage': page},
          'airingSchedules': [_entry(start + page * 3600, 'Show $page')],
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
  test('hasNext=true tapi lastPage<=page: berhenti + partial', () async {
    final adapter = _Adapter({
      1: {'hasNextPage': true, 'currentPage': 1, 'lastPage': 1},
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.pages, [1]);
    expect(out.map((e) => e.title), ['Show 1']);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('lastPage bukan int: partial fail-closed, entri utuh', () async {
    final adapter = _Adapter({
      1: {'hasNextPage': false, 'currentPage': 1, 'lastPage': '2'},
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.pages, [1]);
    expect(out.map((e) => e.title), ['Show 1']);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin normal dua halaman: utuh tanpa partial', () async {
    final adapter = _Adapter({
      1: {'hasNextPage': true, 'currentPage': 1, 'lastPage': 2},
      2: {'hasNextPage': false, 'currentPage': 2, 'lastPage': 2},
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.pages, [1, 2]);
    expect(out.map((e) => e.title), containsAll(['Show 1', 'Show 2']));
    expect(svc.lastFetchPartial, isFalse);
  });

  test('pin lama tanpa lastPage/currentPage: tidak ditandai', () async {
    final adapter = _Adapter({
      1: {'hasNextPage': false},
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.pages, [1]);
    expect(out.map((e) => e.title), ['Show 1']);
    expect(svc.lastFetchPartial, isFalse);
  });
}
