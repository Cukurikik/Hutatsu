import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';
import 'package:hutatsu/core/schedule/coming_soon_service.dart';
import 'package:hutatsu/core/schedule/schedule_models.dart';
import 'package:hutatsu/features/schedule/schedule_cubit.dart';

// Siklus80 RB3 luna: probe AniList nyata 22 Des 2026
// +-23:04 JST page1 50 hasNextPage=true, page2 35,
// english!=romaji 34+15 entri, idMal null 6 total.
// Event sama antar-halaman yang satu halaman english
// dan halaman lain romaji saja tampil sekali; sinyal
// partial sampai ke ScheduleState.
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

class _PartialAiring implements AiringService {
  @override
  bool lastFailureOffline = false;
  @override
  bool lastFetchPartial = true;
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  @override
  Future<List<AiringEntry>> weekAiring({DateTime? now}) async => [
        AiringEntry(
          malId: null,
          title: 'Partial Show',
          coverUrl: null,
          episode: 1,
          airsAtLocal: DateTime(2026, 12, 23, 12),
          format: 'TV',
        ),
      ];
}

class _FakeSoon implements ComingSoonService {
  @override
  bool lastFailureOffline = false;
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  @override
  Future<List<ComingSoonEntry>> upcoming() async => const [];
}

class _FakeMyList implements MyListStore {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  @override
  List<MediaItem> all() => const [];
}

void main() {
  test('english halaman1 romaji halaman2 event sama sekali',
      () async {
    final svc = _service({
      1: [('Gensou Suikoden', 'Suikoden', 10, 12, 1798000000)],
      2: [
        ('Gensou Suikoden', null, 10, 12, 1798000000),
        ('Next Show', null, 11, 1, 1798003600),
      ],
    });
    final out = await svc.weekAiring(now: DateTime(2026, 12, 22));
    expect(out.map((e) => e.title), ['Suikoden', 'Next Show']);
  });

  test('romaji halaman1 english halaman2 event sama sekali',
      () async {
    final svc = _service({
      1: [('Gensou Suikoden', null, null, 12, 1798000000)],
      2: [('Gensou Suikoden', 'Suikoden', null, 12, 1798000000)],
    });
    final out = await svc.weekAiring(now: DateTime(2026, 12, 22));
    expect(out.length, 1);
  });

  test('alias beda episode tetap dua', () async {
    final svc = _service({
      1: [('Gensou Suikoden', 'Suikoden', 10, 12, 1798000000)],
      2: [('Gensou Suikoden', null, 10, 13, 1798003600)],
    });
    final out = await svc.weekAiring(now: DateTime(2026, 12, 22));
    expect(out.length, 2);
  });

  test('partial sampai ScheduleState, entri tetap tampil',
      () async {
    final c = ScheduleCubit(
      _PartialAiring(),
      _FakeSoon(),
      _FakeMyList(),
      retryDelays: const [],
    );
    await c.load();
    expect(c.state.airingAll.length, 1);
    expect(c.state.partialAiring, isTrue); // S80
    expect(c.state.errorAiring, isFalse);
    await c.close();
  });
}
