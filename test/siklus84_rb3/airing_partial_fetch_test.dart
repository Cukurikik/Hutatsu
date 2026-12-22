import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus84 RB3 luna, sisa siklus83: (1) GraphQL errors
// bersama data.Page parsial belum ditandai partial —
// entri tiba tapi sebagian field/halaman hilang senyap,
// banner siklus81 tidak muncul. (2) Fetch rest paralel
// 2..10 selalu 9 request walau page2 hasNextPage=false
// (probe nyata siklus83: total 88, page2 terakhir) —
// boros ratelimit AniList 30/menit, memicu 429 yang
// siklus83 baru tandai. Fix: berhenti sesudah halaman
// hasNextPage=false; halaman gagal tetap lanjut ke
// berikutnya (fail-closed per halaman siklus78 utuh).
class _Adapter implements HttpClientAdapter {
  _Adapter(this.pages);
  final Map<int, (int, Object?)> pages;
  final requested = <int>[];

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final data = options.data as Map;
    final page = (data['variables'] as Map)['page'] as int;
    requested.add(page);
    final (status, body) = pages[page] ??
        (
          200,
          {
            'data': {
              'Page': {
                'pageInfo': {'hasNextPage': false},
                'airingSchedules': <Object?>[],
              },
            },
          }
        );
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

Object _pageBody(String title,
        {bool hasNext = false, bool withErrors = false}) =>
    {
      if (withErrors)
        'errors': [
          {'message': 'partial field failure'}
        ],
      'data': {
        'Page': {
          'pageInfo': {'hasNextPage': hasNext},
          'airingSchedules': [
            {
              'episode': 1,
              'airingAt': 1798000000,
              'media': {
                'idMal': 1,
                'title': {'romaji': title, 'english': null},
                'coverImage': {'large': null},
                'bannerImage': null,
                'description': null,
                'format': 'TV',
                'isAdult': false,
              },
            },
          ],
        },
      },
    };

({AiringService svc, _Adapter adapter}) _service(
    Map<int, (int, Object?)> pages) {
  final adapter = _Adapter(pages);
  final dio = Dio()..httpClientAdapter = adapter;
  return (svc: AiringService(dio), adapter: adapter);
}

void main() {
  test('page1 errors+Page parsial: entri utuh, partial',
      () async {
    final (:svc, adapter: _) = _service({
      1: (200, _pageBody('Partial Show', withErrors: true)),
    });
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23));
    expect(out.map((e) => e.title), ['Partial Show']);
    expect(svc.lastFetchPartial, isTrue);
    expect(svc.lastFailureOffline, isFalse);
  });

  test('halaman rest errors+Page parsial menandai partial',
      () async {
    final (:svc, adapter: _) = _service({
      1: (200, _pageBody('Page One Show', hasNext: true)),
      2: (200, _pageBody('Page Two Show', withErrors: true)),
    });
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23));
    expect(out.map((e) => e.title),
        containsAll(['Page One Show', 'Page Two Show']));
    expect(svc.lastFetchPartial, isTrue);
  });

  test('berhenti sesudah hasNextPage=false, hemat ratelimit',
      () async {
    final (:svc, :adapter) = _service({
      1: (200, _pageBody('Page One Show', hasNext: true)),
      2: (200, _pageBody('Page Two Show')),
    });
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23));
    expect(out.length, 2);
    expect(adapter.requested, [1, 2]);
    expect(svc.lastFetchPartial, isFalse);
  });

  test('hasNextPage=true lanjut, berhenti di false berikut',
      () async {
    final (:svc, :adapter) = _service({
      1: (200, _pageBody('One', hasNext: true)),
      2: (200, _pageBody('Two', hasNext: true)),
      3: (200, _pageBody('Three')),
    });
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23));
    expect(out.length, 3);
    expect(adapter.requested, [1, 2, 3]);
  });

  test('pin halaman rest gagal tetap lanjut + partial',
      () async {
    final (:svc, :adapter) = _service({
      1: (200, _pageBody('One', hasNext: true)),
      2: (429, {
        'errors': [
          {'message': 'Too Many Requests.'}
        ]
      }),
      3: (200, _pageBody('Three')),
    });
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23));
    expect(out.map((e) => e.title), containsAll(['One', 'Three']));
    expect(adapter.requested, contains(3));
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin errors kosong bukan partial', () async {
    final (:svc, adapter: _) = _service({
      1: (
        200,
        {
          'errors': <Object?>[],
          'data': {
            'Page': {
              'pageInfo': {'hasNextPage': false},
              'airingSchedules': <Object?>[],
            },
          },
        }
      ),
    });
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23));
    expect(out, isEmpty);
    expect(svc.lastFetchPartial, isFalse);
  });
}
