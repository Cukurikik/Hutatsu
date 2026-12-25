import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus110 RB3 luna: halaman pendek
// (<50) yang mengaku hasNextPage=true
// selagi total melewati kapasitas halaman
// ini (total > page*50) berarti entri
// halaman ini hilang senyap — halaman
// berikut mulai di offset page*50.
// Probe AniList nyata segar 23 Des dari
// luna (header produksi AniListGraphql,
// jendela 1797984000..1798588800): page1
// 50 penuh hasNext=true last=100
// total=5000 capped adult=6, page2 30
// hasNext=false last=2 total=80, page3 0
// hasNext=false last=3 total=100.
// Pendek+hasNext+total>kapasitas bukan
// bentuk probe: partial fail-closed,
// entri utuh, hasNext tidak diubah,
// request tidak ditambah. Halaman penuh
// +hasNext, pendek terakhir, dan
// pendek+hasNext total absen (pin
// abstrak lama) tetap sah.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.pages);
  final Map<int, ({List<Map<String, Object?>> entries, Map<String, Object?> info})>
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
    final p = pages[page]!;
    final body = {
      'data': {
        'Page': {
          'pageInfo': {'currentPage': page, 'perPage': 50, ...p.info},
          'airingSchedules': p.entries,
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

List<Map<String, Object?>> _entries(int from, int count) => [
      for (var i = from; i < from + count; i++)
        {
          'episode': 1,
          'airingAt': 1797991200 + i * 60,
          'media': {
            'idMal': 3000 + i,
            'title': {'romaji': 'Acara $i', 'english': null},
            'coverImage': {'large': null},
            'bannerImage': null,
            'description': null,
            'format': 'TV',
            'isAdult': false,
          },
        },
    ];

void main() {
  test('pendek+hasNext+total>kapasitas = partial', () async {
    final adapter = _Adapter({
      1: (
        entries: _entries(0, 2),
        info: {'hasNextPage': true, 'lastPage': 2, 'total': 81},
      ),
      2: (
        entries: _entries(50, 31),
        info: {'hasNextPage': false, 'lastPage': 2, 'total': 81},
      ),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1, 2]);
    expect(out.length, 33);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin penuh+hasNext sah utuh', () async {
    final adapter = _Adapter({
      1: (
        entries: _entries(0, 50),
        info: {'hasNextPage': true, 'lastPage': 2, 'total': 81},
      ),
      2: (
        entries: _entries(50, 31),
        info: {'hasNextPage': false, 'lastPage': 2, 'total': 81},
      ),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1, 2]);
    expect(out.length, 81);
    expect(svc.lastFetchPartial, isFalse);
  });

  test('pin pendek terakhir sah utuh', () async {
    final adapter = _Adapter({
      1: (
        entries: _entries(0, 2),
        info: {'hasNextPage': false, 'lastPage': 1, 'total': 2},
      ),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 2);
    expect(svc.lastFetchPartial, isFalse);
  });

  test('pin pendek+hasNext total absen sah utuh', () async {
    final adapter = _Adapter({
      1: (entries: _entries(0, 2), info: {'hasNextPage': true}),
      2: (entries: _entries(2, 1), info: {'hasNextPage': false}),
    });
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1, 2]);
    expect(out.length, 3);
    expect(svc.lastFetchPartial, isFalse);
  });
}
