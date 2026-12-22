import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';
import 'package:hutatsu/core/schedule/schedule_models.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus82 RB3 luna: probe AniList nyata 23 Des 2026
// +-00:29 JST page1 50 hasNextPage=true, page2 38,
// total 88, idMal null 6, english kosong 25, romaji
// kosong 0, english!=romaji 52, dup key 0.
// Sisa jarum81: malId null->0 alias dedupe menelan
// acara beda / menggandakan acara sama, altTitle
// kosong/normalize-kosong jadi kunci alias bersama.
typedef _Entry = (String?, String?, int?, int, int);

class _PagedAdapter implements HttpClientAdapter {
  _PagedAdapter(this.pages);
  final Map<int, List<_Entry>> pages;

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
    final entries = pages[page] ?? const <_Entry>[];
    return ResponseBody.fromString(
      jsonEncode({
        'data': {
          'Page': {
            'pageInfo': {'hasNextPage': page == 1},
            'airingSchedules': [
              for (final (romaji, english, idMal, episode, airingAt)
                  in entries)
                {
                  'episode': episode,
                  'airingAt': airingAt,
                  'media': {
                    'idMal': idMal,
                    'title': {'romaji': romaji, 'english': english},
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
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

AiringService _service(Map<int, List<_Entry>> pages) {
  final dio = Dio()..httpClientAdapter = _PagedAdapter(pages);
  return AiringService(dio);
}

void main() {
  test('null-mal judul sama alt romaji beda tetap dua acara',
      () async {
    final svc = _service({
      1: [('Sakura Original', 'Sakura', null, 1, 1798000000)],
      2: [('Sakura Remake', 'Sakura', null, 1, 1798000000)],
    });
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23));
    expect(out.length, 2);
    expect(out.map((e) => e.altTitle),
        containsAll(['Sakura Original', 'Sakura Remake']));
  });

  test('acara sama malId halaman1 null halaman2 sekali',
      () async {
    final svc = _service({
      1: [('Gensou Suikoden', 'Suikoden', 10, 12, 1798000000)],
      2: [('Gensou Suikoden', 'Suikoden', null, 12, 1798000000)],
    });
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23));
    expect(out.length, 1);
    expect(out.single.malId, MalId(10));
  });

  test('altTitle tanda-baca saja bukan kunci alias bersama',
      () async {
    final svc = _service({
      1: [('!!!', 'Alpha Show', null, 1, 1798000000)],
      2: [('???', 'Beta Show', null, 1, 1798000000)],
    });
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23));
    expect(out.map((e) => e.title),
        containsAll(['Alpha Show', 'Beta Show']));
    expect(out.every((e) => e.altTitle == null), isTrue);
  });

  test('followed judul kosong tidak match altTitle kosong',
      () {
    final entry = AiringEntry(
      malId: null,
      title: 'Sakura',
      altTitle: '',
      coverUrl: null,
      episode: 1,
      airsAtLocal: DateTime(2026, 12, 23, 12),
      format: 'TV',
    );
    expect(const FollowedShows(titles: {''}).matches(entry),
        isFalse);
    expect(
        const FollowedShows(titles: {'sakura'}).matches(entry),
        isTrue);
  });

  test('pin alias english romaji null-mal tetap sekali',
      () async {
    final svc = _service({
      1: [('Gensou Suikoden', 'Suikoden', null, 12, 1798000000)],
      2: [('Gensou Suikoden', null, null, 12, 1798000000)],
    });
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23));
    expect(out.length, 1);
  });

  test('pin malId beda judul sama tetap dua', () async {
    final svc = _service({
      1: [('Sakura', 'Sakura', 10, 1, 1798000000)],
      2: [('Sakura', 'Sakura', 11, 1, 1798000000)],
    });
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23));
    expect(out.length, 2);
  });
}
