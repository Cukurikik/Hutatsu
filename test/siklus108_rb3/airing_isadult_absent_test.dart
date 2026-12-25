import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus108 RB3 luna: media.isAdult ABSEN
// lolos saring SFW parseAiringSchedules
// (siklus107 hanya menilai hadir bukan
// bool) — status adult tak terbukti tampil
// di jadwal SFW senyap, sekelas bentuk
// bukan bool. Probe AniList nyata segar
// 23 Des dari luna (query+header produksi,
// jendela 1797984000..1798588800): page1
// 50 hasNext=true last=100 total=5000
// capped adult=6 isAdult bool 50/50
// absent=0, page2 31 hasNext=false
// last=2 total=81 adult=0 bool 31/31
// absent=0, page3 0 hasNext=false
// last=3 total=100. Query selalu meminta
// isAdult bool, jadi absen = respons
// rusak: buang entri fail-closed SFW,
// partial lewat malformedDrop siklus106,
// entri sah utuh, request tidak ditambah.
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

Map<String, Object?> _entryAbsent() => {
      'episode': 1,
      'airingAt': 1797991200,
      'media': {
        'idMal': 3000,
        'title': {'romaji': 'Tak Terbukti', 'english': null},
        'coverImage': {'large': null},
        'bannerImage': null,
        'description': null,
        'format': 'TV',
      },
    };

Map<String, Object?> _entry({required Object? isAdult}) => {
      'episode': 1,
      'airingAt': 1797991200,
      'media': {
        'idMal': 3000,
        'title': {'romaji': 'Tak Terbukti', 'english': null},
        'coverImage': {'large': null},
        'bannerImage': null,
        'description': null,
        'format': 'TV',
        'isAdult': isAdult,
      },
    };

void main() {
  test('isAdult absen dibuang SFW = partial', () async {
    final adapter = _Adapter([{}, _entryAbsent()], total: 2);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 1);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin isAdult false sah utuh', () async {
    final adapter = _Adapter([{}, _entry(isAdult: false)], total: 2);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 2);
    expect(svc.lastFetchPartial, isFalse);
  });

  test('pin isAdult true buang SFW sengaja utuh', () async {
    final adapter = _Adapter([{}, _entry(isAdult: true)], total: 2);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 1);
    expect(svc.lastFetchPartial, isFalse);
  });
}
