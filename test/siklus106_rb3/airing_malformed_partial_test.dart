import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus106 RB3 luna: entri mentah non-adult
// yang rusak (judul kosong / airingAt bukan
// int) dibuang parse per-entri senyap tanpa
// partial — jadwal tidak lengkap tanpa
// banner. Probe AniList nyata segar 23 Des
// dari luna (query produksi, jendela
// 1797984000..1798588800): page1 50
// hasNext=true last=100 total=5000 capped
// adult=6 malformedNonAdult=0 dup=0, page2
// 31 hasNext=false last=2 total=81 adult=0
// malformed=0, page3 0 hasNext=false
// last=3 total=100. Adult memang dibuang
// SFW sengaja (pin utuh, termasuk adult
// berjudul kosong), bentuk probe utuh.
// Partial fail-closed, entri sah utuh,
// hasNext tidak diubah, request tidak
// ditambah.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.entries, {required this.total});
  final List<Map<String, Object?>> entries;
  final int total;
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
    Map<String, Object?> valid(int i) => {
          'episode': 1,
          'airingAt': start + i * 60,
          'media': {
            'idMal': 2000 + i,
            'title': {'romaji': 'Show $i', 'english': null},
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
            'lastPage': 1,
            'total': total,
            'perPage': 50,
          },
          'airingSchedules': [
            for (var i = 0; i < entries.length; i++)
              entries[i].isEmpty ? valid(i) : entries[i],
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

Map<String, Object?> _entry({
  Object? airingAt = 1797991200,
  String? romaji = 'Rusak',
  bool isAdult = false,
}) =>
    {
      'episode': 1,
      'airingAt': airingAt,
      'media': {
        'idMal': 3000,
        'title': {'romaji': romaji, 'english': null},
        'coverImage': {'large': null},
        'bannerImage': null,
        'description': null,
        'format': 'TV',
        'isAdult': isAdult,
      },
    };

void main() {
  test('entri non-adult judul kosong dibuang = partial', () async {
    final adapter = _Adapter([{}, {}, _entry(romaji: null)], total: 3);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 2);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('entri non-adult airingAt bukan int dibuang = partial', () async {
    final adapter = _Adapter([{}, _entry(airingAt: 'besok')], total: 2);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 1);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin adult dibuang SFW sengaja utuh', () async {
    final adapter = _Adapter([{}, {}, _entry(isAdult: true)], total: 3);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 2);
    expect(svc.lastFetchPartial, isFalse);
  });

  test('pin adult judul kosong tetap buang SFW utuh', () async {
    final adapter =
        _Adapter([{}, _entry(romaji: null, isAdult: true)], total: 2);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 1);
    expect(svc.lastFetchPartial, isFalse);
  });

  test('pin semua entri sah utuh', () async {
    final adapter = _Adapter([{}, {}], total: 2);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 2);
    expect(svc.lastFetchPartial, isFalse);
  });
}
