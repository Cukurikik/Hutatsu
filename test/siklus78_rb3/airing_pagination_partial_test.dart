import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/error/network_failure.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus78 RB3 luna: probe AniList nyata 22 Des 2026 page1
// 50 entri hasNextPage=true, page2 38 entri. Satu halaman
// rest gagal tidak boleh membuang entri halaman sah lain.
class _PagedAdapter implements HttpClientAdapter {
  _PagedAdapter(this.pages);
  // page -> (status, titles) ; status 0 = lempar connectionError.
  final Map<int, (int, List<String>)> pages;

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
    final (status, titles) = pages[page] ?? (200, const <String>[]);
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
              for (final t in titles)
                {
                  'episode': 1,
                  'airingAt': 1798000000,
                  'media': {
                    'idMal': 1,
                    'title': {'romaji': t, 'english': null},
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

AiringService _service(Map<int, (int, List<String>)> pages) {
  final dio = Dio()..httpClientAdapter = _PagedAdapter(pages);
  return AiringService(dio);
}

void main() {
  test('halaman rest 500 tidak membuang entri page1', () async {
    final svc = _service({
      1: (200, ['Page One Show']),
      2: (500, const []),
    });
    final out = await svc.weekAiring(now: DateTime(2026, 12, 22));
    expect(out.map((e) => e.title), ['Page One Show']);
    expect(svc.lastFailureOffline, isFalse);
  });

  test('halaman rest putus di tengah, halaman sah lain utuh',
      () async {
    final svc = _service({
      1: (200, ['Page One Show']),
      2: (0, const []),
      3: (200, ['Page Three Show']),
    });
    final out = await svc.weekAiring(now: DateTime(2026, 12, 22));
    expect(out.map((e) => e.title),
        ['Page One Show', 'Page Three Show']);
    expect(svc.lastFailureOffline, isFalse);
  });

  test('page1 gagal tetap kosong + offline terkonfirmasi',
      () async {
    final original = hasRouteOut;
    hasRouteOut = () async => false;
    addTearDown(() => hasRouteOut = original);
    final svc = _service({
      1: (0, const []),
    });
    final out = await svc.weekAiring(now: DateTime(2026, 12, 22));
    expect(out, isEmpty);
    expect(svc.lastFailureOffline, isTrue);
  });
}
