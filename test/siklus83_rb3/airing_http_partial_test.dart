import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus83 RB3 luna: probe AniList nyata 23 Des 2026
// +-00:46 JST header persis app page1 50 hasNext=true,
// page2 38 hasNext=false, total 88, ratelimit 30
// remaining 29->28, idMal null 6, episode int>0 88/88.
// Audit sendiri: _fetchPage validateStatus <500 membuat
// 429/4xx dan GraphQL errors (200) senyap — halaman rest
// terpotong tapi lastFetchPartial tetap false sehingga
// banner partial siklus81 tidak muncul; page1 429 jadi
// jadwal kosong senyap bukan kegagalan terdeteksi.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.pages);
  // page -> (status, body)
  final Map<int, (int, Object?)> pages;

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

Object _pageBody(String title, {bool hasNext = false}) => {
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

AiringService _service(Map<int, (int, Object?)> pages) {
  final dio = Dio()..httpClientAdapter = _Adapter(pages);
  return AiringService(dio);
}

void main() {
  test('halaman rest 429 menandai partial, page1 utuh',
      () async {
    final svc = _service({
      1: (200, _pageBody('Page One Show', hasNext: true)),
      2: (429, {
        'errors': [
          {'message': 'Too Many Requests.'}
        ]
      }),
    });
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23));
    expect(out.map((e) => e.title), ['Page One Show']);
    expect(svc.lastFetchPartial, isTrue);
    expect(svc.lastFailureOffline, isFalse);
  });

  test('halaman rest GraphQL errors 200 menandai partial',
      () async {
    final svc = _service({
      1: (200, _pageBody('Page One Show', hasNext: true)),
      2: (200, {
        'data': null,
        'errors': [
          {'message': 'Internal server error'}
        ]
      }),
    });
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23));
    expect(out.map((e) => e.title), ['Page One Show']);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('page1 429 kosong terdeteksi bukan jadwal kosong sah',
      () async {
    final svc = _service({
      1: (429, {
        'errors': [
          {'message': 'Too Many Requests.'}
        ]
      }),
    });
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23));
    expect(out, isEmpty);
    expect(svc.lastFetchPartial, isTrue);
    expect(svc.lastFailureOffline, isFalse);
  });

  test('pin halaman rest kosong sah bukan partial', () async {
    final svc = _service({
      1: (200, _pageBody('Page One Show', hasNext: true)),
    });
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23));
    expect(out.map((e) => e.title), ['Page One Show']);
    expect(svc.lastFetchPartial, isFalse);
  });

  test('pin page1 kosong sah bukan partial', () async {
    final svc = _service({
      1: (
        200,
        {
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
    expect(svc.lastFailureOffline, isFalse);
  });
}
