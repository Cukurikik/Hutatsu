import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus85 RB3 luna: pageInfo/hasNextPage rusak senyap
// fail-open — hasNext=false tanpa partial, jadwal
// terpotong tanpa banner siklus81 walau query selalu
// meminta pageInfo { hasNextPage } bool. Bentuk rusak
// yang sama: airingSchedules bukan List (Page ada,
// entri hilang senyap) dan errors bukan List non-null.
// Fix akar: bentuk halaman rusak = partial fail-closed,
// entri yang tiba tetap utuh, request tidak ditambah
// (hemat ratelimit siklus84 utuh).
class _Adapter implements HttpClientAdapter {
  _Adapter(this.pages);
  final Map<int, Object?> pages;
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
    final body = pages[page] ??
        {
          'data': {
            'Page': {
              'pageInfo': {'hasNextPage': false},
              'airingSchedules': <Object?>[],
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

Map<String, Object?> _entry(String title) => {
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
    };

Object _body(Object? pageInfo, {String title = 'Show'}) => {
      'data': {
        'Page': {
          'pageInfo': ?pageInfo,
          'airingSchedules': [_entry(title)],
        },
      },
    };

({AiringService svc, _Adapter adapter}) _service(
    Map<int, Object?> pages) {
  final adapter = _Adapter(pages);
  final dio = Dio()..httpClientAdapter = adapter;
  return (svc: AiringService(dio), adapter: adapter);
}

void main() {
  test('pageInfo hilang: entri utuh, partial, 1 request',
      () async {
    final (:svc, :adapter) = _service({1: _body(null)});
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23));
    expect(out.map((e) => e.title), ['Show']);
    expect(svc.lastFetchPartial, isTrue);
    expect(adapter.requested, [1]);
  });

  test('hasNextPage string bukan bool: partial', () async {
    final (:svc, adapter: _) =
        _service({1: _body({'hasNextPage': 'true'})});
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23));
    expect(out.length, 1);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pageInfo bukan Map di halaman rest: partial',
      () async {
    final (:svc, :adapter) = _service({
      1: _body({'hasNextPage': true}, title: 'One'),
      2: _body('rusak', title: 'Two'),
    });
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23));
    expect(out.map((e) => e.title), containsAll(['One', 'Two']));
    expect(svc.lastFetchPartial, isTrue);
    expect(adapter.requested, [1, 2]);
  });

  test('airingSchedules bukan List: partial, bukan kosong senyap',
      () async {
    final (:svc, adapter: _) = _service({
      1: {
        'data': {
          'Page': {
            'pageInfo': {'hasNextPage': false},
            'airingSchedules': 'rusak',
          },
        },
      },
    });
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23));
    expect(out, isEmpty);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('errors bukan List non-null bersama Page: partial',
      () async {
    final (:svc, adapter: _) = _service({
      1: {
        'errors': {'message': 'partial field failure'},
        'data': {
          'Page': {
            'pageInfo': {'hasNextPage': false},
            'airingSchedules': [_entry('Show')],
          },
        },
      },
    });
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23));
    expect(out.length, 1);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin pageInfo bool sah bukan partial', () async {
    final (:svc, :adapter) = _service({
      1: _body({'hasNextPage': true}, title: 'One'),
      2: _body({'hasNextPage': false}, title: 'Two'),
    });
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23));
    expect(out.length, 2);
    expect(svc.lastFetchPartial, isFalse);
    expect(adapter.requested, [1, 2]);
  });
}
