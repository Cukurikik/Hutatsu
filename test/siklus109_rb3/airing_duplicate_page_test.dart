import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus109 RB3 luna: duplikat persis dalam
// satu halaman ditelan dedupe antar-halaman
// siklus79 senyap tanpa partial — satu slot
// halaman termakan duplikat, acara lain
// hilang tanpa banner. Probe AniList nyata
// segar 23 Des dari luna (query+header
// produksi, jendela 1797984000..1798588800):
// page1 50 hasNext=true last=100 total=5000
// capped dupExact=0 adult=6, page2 31
// hasNext=false last=2 total=81 dupExact=0,
// page3 0 hasNext=false last=3 total=100.
// Duplikat persis bukan bentuk probe:
// partial fail-closed, entri hasil dedupe
// utuh, hasNext tidak diubah, request tidak
// ditambah. Tie waktu acara beda dan episode
// beda acara sama tetap sah.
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

Map<String, Object?> _entry({
  int episode = 1,
  int idMal = 3000,
  String romaji = 'Acara Sama',
}) =>
    {
      'episode': episode,
      'airingAt': 1797991200,
      'media': {
        'idMal': idMal,
        'title': {'romaji': romaji, 'english': null},
        'coverImage': {'large': null},
        'bannerImage': null,
        'description': null,
        'format': 'TV',
        'isAdult': false,
      },
    };

void main() {
  test('duplikat persis dalam halaman = partial', () async {
    final adapter = _Adapter([_entry(), _entry()], total: 2);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 1);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin tie waktu acara beda sah utuh', () async {
    final adapter = _Adapter(
      [_entry(), _entry(idMal: 3001, romaji: 'Acara Beda')],
      total: 2,
    );
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 2);
    expect(svc.lastFetchPartial, isFalse);
  });

  test('pin episode beda acara sama sah utuh', () async {
    final adapter = _Adapter(
      [_entry(), _entry(episode: 2)],
      total: 2,
    );
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 2);
    expect(svc.lastFetchPartial, isFalse);
  });
}
