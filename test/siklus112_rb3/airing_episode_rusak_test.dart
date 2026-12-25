import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus112 RB3 luna: episode bukan int
// positif (string/0/negatif/absen)
// sebelumnya lolos jadi episode 0 senyap
// tanpa partial — query selalu meminta
// episode, probe AniList nyata segar
// 23 Des dari luna (header produksi
// AniListGraphql, jendela
// 1797984000..1798588800): page1 50
// hasNext=true last=100 total=5000
// capped adult=6, page2 30
// hasNext=false last=2 total=80,
// page3 0 hasNext=false last=3
// total=100, episode int>=1 80/80.
// Entri rusak tetap utuh episode 0
// (pin77 degrade tidak dilemahkan),
// partial fail-closed saja, request
// tidak ditambah. Adult episode rusak
// tetap dibuang SFW tanpa partial.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.entries);
  final List<Map<String, Object?>> entries;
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
    final body = {
      'data': {
        'Page': {
          'pageInfo': {
            'hasNextPage': false,
            'currentPage': page,
            'lastPage': 1,
            'total': entries.length,
            'perPage': 50,
          },
          'airingSchedules': entries,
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

Map<String, Object?> _entry(int i, Object? episode,
        {bool adult = false, bool omitEpisode = false}) =>
    {
      if (!omitEpisode) 'episode': episode,
      'airingAt': 1797991200 + i * 60,
      'media': {
        'idMal': 3000 + i,
        'title': {'romaji': 'Acara $i', 'english': null},
        'coverImage': {'large': null},
        'bannerImage': null,
        'description': null,
        'format': 'TV',
        'isAdult': adult,
      },
    };

void main() {
  test('episode rusak utuh episode 0 + partial, sah utuh', () async {
    final adapter = _Adapter([
      _entry(0, 3),
      _entry(1, '3'),
      _entry(2, 0),
      _entry(3, -1),
      _entry(4, null, omitEpisode: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 5);
    expect(out.first.episode, 3);
    expect(out.skip(1).every((e) => e.episode == 0), isTrue);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin episode sah + adult episode rusak tanpa partial', () async {
    final adapter = _Adapter([
      _entry(0, 1),
      _entry(1, 'x', adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 1);
    expect(out.single.episode, 1);
    expect(svc.lastFetchPartial, isFalse);
  });
}
