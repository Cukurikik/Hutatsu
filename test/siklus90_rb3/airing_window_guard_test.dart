import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus90 RB3 luna: entri luar jendela tidak disaring
// klien. Probe AniList nyata 23 Des dari luna (header
// app): page1 50 entri hasNext=true lastPage=100
// total=5000 capped, page2 38 hasNext=false lastPage=2
// total=88, page3 0 entri lastPage=3, jendela kosong
// lastPage=1 total=0; semua airingAt di dalam
// [start,end) range_ok. Kontrak jendela siklus87
// [startSec,endSec) hanya dijaga server: respons
// bergeser/proksi yang memuat entri sebelum start
// atau >=end masuk jadwal minggu ini + groupByLocalDay
// hari asing tanpa partial. Fix akar: saring entri di
// _fetchPage ke [startSec,endSec), buang luar jendela
// = partial fail-closed, batas start inklusif/end
// eksklusif persis siklus87, request tidak ditambah.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.entriesFor);
  final List<({int offsetSec, String title})> Function(int start, int end)
      entriesFor;
  final pages = <int>[];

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
    pages.add(page);
    final start = (vars['start'] as int) + 1;
    final end = vars['end'] as int;
    Map<String, Object?> entry(int airingAt, String title) => {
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
    final body = {
      'data': {
        'Page': {
          'pageInfo': {
            'hasNextPage': false,
            'currentPage': page,
            'lastPage': page,
          },
          'airingSchedules': [
            for (final e in entriesFor(start, end))
              entry(start + e.offsetSec, e.title),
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
  test('entri sebelum start + tepat end dibuang + partial', () async {
    final adapter = _Adapter((start, end) => [
          (offsetSec: -3600, title: 'Show Before'),
          (offsetSec: 3600, title: 'Show In'),
          (offsetSec: end - start, title: 'Show End'),
        ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.pages, [1]);
    expect(out.map((e) => e.title), ['Show In']);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin batas start inklusif + end-1 utuh tanpa partial', () async {
    final adapter = _Adapter((start, end) => [
          (offsetSec: 0, title: 'Show Start'),
          (offsetSec: end - start - 1, title: 'Show Last'),
        ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(out.map((e) => e.title), ['Show Start', 'Show Last']);
    expect(svc.lastFetchPartial, isFalse);
  });

  test('pin normal dalam jendela utuh tanpa partial', () async {
    final adapter = _Adapter((start, end) => [
          (offsetSec: 7200, title: 'Show Normal'),
        ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(out.map((e) => e.title), ['Show Normal']);
    expect(svc.lastFetchPartial, isFalse);
  });
}
