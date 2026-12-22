import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus79 RB3 luna: probe AniList nyata 22 Des 2026
// page1 50 hasNextPage=true, page2 38, 6 entri idMal
// null. Duplikat persis antar-halaman (pagination
// bergeser) tampil sekali; judul beda tidak ditelan.
typedef _Entry = (String, int?, int, int);

class _PagedAdapter implements HttpClientAdapter {
  _PagedAdapter(this.pages);
  // page -> (status, entries); status 0 = connectionError.
  final Map<int, (int, List<_Entry>)> pages;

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
    final (status, entries) = pages[page] ?? (200, const <_Entry>[]);
    if (status == 0) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    }
    return ResponseBody.fromString(
      jsonEncode({
        'data': {
          'Page': {
            'pageInfo': {'hasNextPage': page == 1},
            'airingSchedules': [
              for (final (title, idMal, episode, airingAt) in entries)
                {
                  'episode': episode,
                  'airingAt': airingAt,
                  'media': {
                    'idMal': idMal,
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
      }),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

AiringService _service(Map<int, (int, List<_Entry>)> pages) {
  final dio = Dio()..httpClientAdapter = _PagedAdapter(pages);
  return AiringService(dio);
}

void main() {
  test('duplikat persis antar-halaman tampil sekali', () async {
    final svc = _service({
      1: (200, [('Dup Show', 10, 3, 1798000000)]),
      2: (
        200,
        [
          ('Dup Show', 10, 3, 1798000000),
          ('Next Show', 11, 1, 1798003600),
        ]
      ),
    });
    final out = await svc.weekAiring(now: DateTime(2026, 12, 22));
    expect(out.map((e) => e.title), ['Dup Show', 'Next Show']);
  });

  test('malId/episode/waktu sama judul beda tetap dua', () async {
    final svc = _service({
      1: (200, [('Show A', 1, 1, 1798000000)]),
      2: (200, [('Show B', 1, 1, 1798000000)]),
    });
    final out = await svc.weekAiring(now: DateTime(2026, 12, 22));
    expect(out.map((e) => e.title), ['Show A', 'Show B']);
  });

  test('idMal null judul beda waktu sama tetap dua', () async {
    final svc = _service({
      1: (200, [('Null A', null, 29, 1798000000)]),
      2: (200, [('Null B', null, 29, 1798000000)]),
    });
    final out = await svc.weekAiring(now: DateTime(2026, 12, 22));
    expect(out.map((e) => e.title), ['Null A', 'Null B']);
  });

  test('halaman rest gagal menandai partial, entri sah utuh',
      () async {
    final svc = _service({
      1: (200, [('Page One', 10, 1, 1798000000)]),
      2: (500, const []),
    });
    final out = await svc.weekAiring(now: DateTime(2026, 12, 22));
    expect(out.map((e) => e.title), ['Page One']);
    expect(svc.lastFetchPartial, isTrue);
    expect(svc.lastFailureOffline, isFalse);
  });

  test('semua halaman sah partial false dan reset antar-panggil',
      () async {
    final svc = _service({
      1: (200, [('Page One', 10, 1, 1798000000)]),
      2: (200, [('Page Two', 11, 1, 1798003600)]),
    });
    svc.lastFetchPartial = true;
    final out = await svc.weekAiring(now: DateTime(2026, 12, 22));
    expect(out.map((e) => e.title), ['Page One', 'Page Two']);
    expect(svc.lastFetchPartial, isFalse);
  });
}
