import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus88 RB3 luna: hasNextPage=false palsu dini
// memotong jadwal senyap (sisa siklus87). Probe
// AniList nyata 23 Des dari luna (header app, jendela
// minggu ini): page1 50 entri hasNextPage=true
// lastPage=100 total=5000 (capped), page2 38 entri
// hasNextPage=false total=88 lastPage=2
// currentPage cocok, 0 entri di luar jendela. Jadi
// pageInfo lastPage/currentPage nyata dan bisa cek
// silang hasNextPage: hasNext=false tapi
// lastPage>page = kontradiksi, halaman berikut
// harus tetap diambil + partial fail-closed,
// bukan berhenti senyap. pageInfo tanpa lastPage
// (fake lama) tetap dipercaya apa adanya.
class _Adapter implements HttpClientAdapter {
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
    final body = page == 1
        ? {
            'data': {
              'Page': {
                'pageInfo': {
                  'hasNextPage': false,
                  'currentPage': 1,
                  'lastPage': 2,
                },
                'airingSchedules': [_entry(start + 3600, 'Page One Show')],
              },
            },
          }
        : {
            'data': {
              'Page': {
                'pageInfo': {
                  'hasNextPage': false,
                  'currentPage': 2,
                  'lastPage': 2,
                },
                'airingSchedules': [_entry(start + 7200, 'Page Two Show')],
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
  test('hasNext=false tapi lastPage>page: ambil halaman berikut + partial',
      () async {
    final adapter = _Adapter();
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.pages, [1, 2]);
    expect(out.map((e) => e.title),
        containsAll(['Page One Show', 'Page Two Show']));
    expect(svc.lastFetchPartial, isTrue);
  });
}
