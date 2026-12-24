// S96 jarum96 sisa siklus95: (1) MAL cover bukan-url
// memblokir fallback + updated_at num karangan tanggal;
// (2) MangaBaka canonical_url skema jahat; (3) BetaSeries
// cover poster bukan-url memblokir fallback show;
// (4) Simkl updated num/Map memblokir fallback tanggal
// sah; (5) hub pinnedId kosong + binding pin kosong;
// (6) retry args nested nonfinite toMap jsonEncode throw.
// Fix satu definisi kanonik, pin valid utuh.
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/tracker/betaseries_service.dart';
import 'package:hutatsu/core/tracker/mal_service.dart';
import 'package:hutatsu/core/tracker/mangabaka_service.dart';
import 'package:hutatsu/core/tracker/simkl_service.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
import 'package:hutatsu/core/tracker/tracker_binding_store.dart';
import 'package:hutatsu/core/tracker/tracker_hub.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _Adapter implements HttpClientAdapter {
  Object body = {};
  Object Function(Uri uri)? route;
  @override
  void close({bool force = false}) {}
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      jsonEncode(route?.call(options.uri) ?? body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

class _FakeTracker extends ChangeNotifier implements Tracker {
  EntityId? lastPinnedId;
  bool pinnedSeen = false;
  int writes = 0;
  @override
  String get displayName => 'Fake';
  @override
  bool get supportsReading => true;
  @override
  bool get isConnected => true;
  @override
  String? get viewerName => 'someone';
  @override
  ImageUrl? get viewerAvatar => null;
  @override
  bool get autoSync => true;
  @override
  set autoSync(bool value) {}
  @override
  Future<bool> connect() async => true;
  @override
  Future<void> disconnect() async {}
  @override
  Future<void> markWatching({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    MediaKind kind = MediaKind.anime,
  }) async {
    writes++;
  }

  @override
  Future<void> scrobble({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    required int episode,
    int? season,
    int? seasonEpisode,
    MediaKind kind = MediaKind.anime,
    bool novel = false,
  }) async {
    writes++;
  }

  @override
  Future<void> setStatus({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    required WatchStatus status,
    MediaKind kind = MediaKind.anime,
  }) async {
    writes++;
  }

  @override
  Future<void> removeFromList({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    EntityId? pinnedId,
    MediaKind kind = MediaKind.anime,
  }) async {
    writes++;
    pinnedSeen = true;
    lastPinnedId = pinnedId;
  }

  @override
  Future<List<TrackerListItem>> fetchList() async => const [];
  @override
  Future<TrackerEntry?> fetchEntry({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    EntityId? pinnedId,
    MediaKind kind = MediaKind.anime,
    bool novel = false,
  }) async =>
      null;
  @override
  Future<void> updateEntry({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    EntityId? pinnedId,
    WatchStatus? status,
    double? score,
    int? progress,
    bool? isPrivate,
    MediaKind kind = MediaKind.anime,
  }) async {
    writes++;
    pinnedSeen = true;
    lastPinnedId = pinnedId;
  }

  @override
  Future<List<TrackerSearchResult>> searchEntries(
    String query, {
    MediaKind kind = MediaKind.anime,
  }) async =>
      const [];
  @override
  Map<String, dynamic>? exportSession() => null;
  @override
  Future<void> importSession(Map<String, dynamic> session) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late _Adapter adapter;
  late Dio dio;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum96_s96');
    Hive.init(dir.path);
    await MalService.init();
    await SimklService.init();
    await MangaBakaService.init();
    await BetaSeriesService.init();
    await TrackerBindingStore.init();
    adapter = _Adapter();
    dio = Dio()..httpClientAdapter = adapter;
  });

  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('jarum96: MAL cover fallback + updated_at num', () async {
    Map<String, Object?> row(int id, Object? large, Object? medium,
            Object? updated) =>
        {
          'node': {
            'id': id,
            'title': 'Judul$id',
            'num_episodes': 24,
            'main_picture': {'large': large, 'medium': medium},
          },
          'list_status': {
            'status': 'watching',
            'score': 8,
            'num_episodes_watched': 3,
            'updated_at': updated,
          },
        };
    final page = parseMalListPage({
      'data': [
        row(1, 'bukan-url', 'https://cdn.example/m1.jpg', 20260101),
        row(2, 'javascript:alert(1)', null, {'x': 1}),
        row(3, 'https://cdn.example/l3.jpg', null, '2026-01-02T03:04:05Z'),
      ],
    }, MediaKind.anime);
    expect(page.map((e) => '${e.item.cover}').toList(),
        ['https://cdn.example/m1.jpg', 'null', 'https://cdn.example/l3.jpg']);
    expect(page.map((e) => e.updatedAt).toList(),
        [null, null, DateTime.parse('2026-01-02T03:04:05Z')]);

    await Hive.box('mal').putAll({'accessToken': 'tok', 'viewerName': 'V'});
    await Hive.box('mal').put(
        'expiresAt', DateTime.now().millisecondsSinceEpoch + 3600000);
    final svc = MalService(dio);
    addTearDown(svc.dispose);
    adapter.body = {
      'data': [
        {
          'node': {
            'id': 5,
            'title': 'Search',
            'num_episodes': 12,
            'main_picture': {
              'medium': 'bukan-url',
              'large': 'https://cdn.example/l5.jpg',
            },
          }
        },
      ],
    };
    final found = await svc.searchEntries('q', kind: MediaKind.anime);
    expect('${found.single.cover}', 'https://cdn.example/l5.jpg');
  });

  test('jarum96: MangaBaka canonical_url skema jahat', () async {
    await Hive.box(MangaBakaService.boxName).put('accessToken', 'tok');
    final svc = MangaBakaService(dio);
    addTearDown(svc.dispose);
    Object? canonical;
    adapter.route = (uri) => {
          'data': {
            'state': 'reading',
            'rating': 80,
            'progress_chapter': 3,
            'Series': {
              'title': 'Judul',
              'total_chapters': 100,
              'canonical_url': canonical,
            },
          },
        };
    for (final bad in ['javascript:alert(1)', 'data:text/html,x', 'bukan-url', 123]) {
      canonical = bad;
      final e = await svc.fetchEntry(
          pinnedId: const EntityId('725'), kind: MediaKind.manga);
      expect('${e?.url}', '', reason: '$bad');
    }
    canonical = 'https://mangabaka.org/series/725';
    final ok = await svc.fetchEntry(
        pinnedId: const EntityId('725'), kind: MediaKind.manga);
    expect('${ok?.url}', 'https://mangabaka.org/series/725');
  });

  test('jarum96: BetaSeries cover poster fallback show', () async {
    final svc =
        BetaSeriesService(dio, apiKey: 'test-key', listenForLinks: false);
    addTearDown(svc.dispose);
    await svc.importSession({
      'accessToken': 'seed-token',
      'viewerName': 'viewer7',
      'viewerAvatar': null,
    });
    adapter.route = (uri) {
      if (uri.path.contains('/shows/search')) {
        return {
          'shows': [
            {
              'id': 1,
              'title': 'Fallback',
              'images': {
                'poster': 'bukan-url',
                'show': 'https://cdn.example/show1.jpg',
              },
            },
            {
              'id': 2,
              'title': 'Rusak',
              'images': {'poster': 'javascript:alert(1)'},
            },
            {
              'id': 3,
              'title': 'Valid',
              'images': {'poster': 'https://cdn.example/p3.jpg'},
            },
          ],
        };
      }
      if (uri.path.contains('/shows/member')) {
        return {
          'shows': [
            {
              'id': 4,
              'title': 'ListRusak',
              'images': {'poster': 'bukan-url'},
            },
          ],
        };
      }
      return {'movies': <Object?>[]};
    };
    final found = await svc.searchEntries('q');
    expect(found.map((e) => '${e.cover}').toList(),
        ['https://cdn.example/show1.jpg', 'null', 'https://cdn.example/p3.jpg']);
    final out = await svc.fetchList();
    expect(out.single.item.cover, isNull);
  });

  test('jarum96: Simkl updated num/Map fallback tanggal sah', () async {
    await Hive.box(SimklService.boxName)
        .putAll({'accessToken': 'tok', 'viewerName': 'S'});
    final svc = SimklService(dio);
    addTearDown(svc.dispose);
    Map<String, Object?> e(int id, Object? last, Object? added) => {
          'status': 'watching',
          'user_rating': 8,
          'last_watched_at': last,
          'added_to_watchlist_at': added,
          'show': {
            'title': 'Judul$id',
            'poster': '20/abc',
            'ids': {'simkl': id},
          },
        };
    adapter.body = {
      'anime': [
        e(1, 20260101, '2026-02-03 04:05:06'),
        e(2, {'x': 1}, '2026-03-04T05:06:07Z'),
        e(3, '2026-04-05 06:07:08', '2026-01-01 00:00:00'),
        e(4, 'bukan-tanggal', null),
      ],
      'shows': [],
      'movies': [],
    };
    final out = await svc.fetchList();
    expect(out.map((x) => x.updatedAt).toList(), [
      DateTime.parse('2026-02-03T04:05:06'),
      DateTime.parse('2026-03-04T05:06:07Z'),
      DateTime.parse('2026-04-05T06:07:08'),
      null,
    ]);
  });

  test('jarum96: hub pinnedId kosong + binding pin kosong', () async {
    final fake = _FakeTracker();
    TrackerQueuedWrite entry(Object? pinned) => TrackerQueuedWrite(
          trackerName: 'Fake',
          op: 'updateEntry',
          args: {'malId': 55, 'title': 'A', 'pinnedId': pinned},
          auto: false,
          attempts: 0,
          enqueuedAtMs: 0,
          nextAttemptAtMs: 0,
        );
    for (final bad in ['', '   ', 123]) {
      final hub = TrackerHub([fake],
          retryQueue:
              TrackerRetryQueue(MemoryTrackerRetryStore([entry(bad)])));
      await hub.flushRetryQueue(force: true);
      expect(fake.pinnedSeen, isTrue);
      expect(fake.lastPinnedId, isNull, reason: '$bad');
    }
    final hub = TrackerHub([fake],
        retryQueue:
            TrackerRetryQueue(MemoryTrackerRetryStore([entry('725')])));
    await hub.flushRetryQueue(force: true);
    expect(fake.lastPinnedId, const EntityId('725'));

    final store = TrackerBindingStore();
    await Hive.box(TrackerBindingStore.boxName).put('src|url', {
      'Fake': '',
      'Lain': '   ',
      'Bagus': '725',
      '': '999',
    });
    expect(store.get('src|url'), {'Bagus': '725'});
  });

  test('jarum96: retry args nested nonfinite toMap aman', () async {
    TrackerQueuedWrite entry(Object? nested) => TrackerQueuedWrite(
          trackerName: 'Fake',
          op: 'updateEntry',
          args: {'malId': 55, 'extra': nested},
          auto: false,
          attempts: 0,
          enqueuedAtMs: 0,
          nextAttemptAtMs: 0,
        );
    final nan = entry({
      'score': double.nan,
      'list': [double.infinity],
    });
    // toMap harus JSON-able: nested NaN/Infinity tidak
    // membunuh jsonEncode (jalur relay/log/antrean).
    expect(() => jsonEncode(nan.toMap()), returnsNormally);
    final q = TrackerRetryQueue(MemoryTrackerRetryStore());
    await q.enqueue(nan);
    await q.enqueue(entry({
      'score': double.infinity,
      'list': [double.infinity],
    }));
    expect(q.length, 2);
    await q.enqueue(entry({
      'score': double.nan,
      'list': [double.infinity],
    }));
    expect(q.length, 2);
    await q.remove(nan);
    expect(q.length, 1);
  });
}
