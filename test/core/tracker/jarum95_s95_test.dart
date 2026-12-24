// S95 jarum95 sisa siklus94: (1) MAL search node cast +
// title stringify + score Infinity/>10/negatif;
// (2) MangaBaka title stringify + cover x1 kosong/
// bukan-url + rating NaN; (3) BetaSeries title
// stringify; (4) Simkl status/title cast + bucket
// cast + score>10 + poster prefix; (5) retry fromMap
// cast/negatif/pecahan + dedupe args NaN; (6) hub
// replay score>10. Fix satu definisi kanonik +
// guard per-reader, pin valid/clamp utuh.
// guard per-reader, pin valid utuh.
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
import 'package:hutatsu/core/tracker/tracker_hub.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _Adapter implements HttpClientAdapter {
  Object body = {};
  Object Function(Uri uri)? route;
  final List<String> paths = [];
  @override
  void close({bool force = false}) {}
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    paths.add(options.uri.path);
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
  MalId? lastMalId;
  int? lastEpisode;
  double? lastScore;
  int? lastProgress;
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
    lastMalId = malId;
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
    lastMalId = malId;
    lastEpisode = episode;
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
    lastMalId = malId;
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
    lastMalId = malId;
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
    lastMalId = malId;
    lastScore = score;
    lastProgress = progress;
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
    dir = await Directory.systemTemp.createTemp('jarum95_s95');
    Hive.init(dir.path);
    await MalService.init();
    await SimklService.init();
    await MangaBakaService.init();
    await BetaSeriesService.init();
    adapter = _Adapter();
    dio = Dio()..httpClientAdapter = adapter;
  });

  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('jarum95: MAL node cast/title stringify/score rusak', () async {
    // List page murni: title bukan String jadi '', score
    // Infinity/11/-3 null, 8 utuh.
    Map<String, Object?> row(int id, Object? title, Object? score) => {
          'node': {'id': id, 'title': title, 'num_episodes': 24},
          'list_status': {
            'status': 'watching',
            'score': score,
            'num_episodes_watched': 3,
          },
        };
    final page = parseMalListPage({
      'data': [
        row(1, {'x': 1}, double.infinity),
        row(2, 123, 11),
        row(3, 'Valid', -3),
        row(4, 'Bagus', 8),
      ],
    }, MediaKind.anime);
    expect(page.map((e) => e.item.title).toList(), ['', '', 'Valid', 'Bagus']);
    expect(page.map((e) => e.score).toList(), [null, null, null, 8.0]);

    await Hive.box('mal').putAll({'accessToken': 'tok', 'viewerName': 'V'});
    await Hive.box('mal').put(
        'expiresAt', DateTime.now().millisecondsSinceEpoch + 3600000);
    final svc = MalService(dio);
    addTearDown(svc.dispose);
    adapter.body = {
      'data': [
        {'node': 'rusak'},
        {
          'node': {'id': 5, 'title': {'x': 1}, 'num_episodes': 12}
        },
        {
          'node': {'id': 6, 'title': 'Valid', 'num_episodes': 12}
        },
      ],
    };
    final found = await svc.searchEntries('q', kind: MediaKind.anime);
    expect(found.map((e) => e.title).toList(), ['Unknown', 'Valid']);
    // Entry score 11/-3 null, 8 utuh.
    Object? entryScore;
    adapter.route = (uri) => {
          'title': 'Judul',
          'num_episodes': 24,
          'my_list_status': {'status': 'watching', 'score': entryScore},
        };
    for (final bad in [11, -3]) {
      entryScore = bad;
      final e = await svc.fetchEntry(malId: const MalId(55));
      expect(e?.score, isNull, reason: '$bad');
    }
    entryScore = 8;
    expect((await svc.fetchEntry(malId: const MalId(55)))?.score, 8.0);
  });

  test('jarum95: MangaBaka title/cover/rating rusak', () async {
    await Hive.box(MangaBakaService.boxName).put('accessToken', 'tok');
    final svc = MangaBakaService(dio);
    addTearDown(svc.dispose);
    Map<String, Object?> row(int id, Object? title, Object? cover,
            Object? rating) =>
        {
          'state': 'reading',
          'rating': rating,
          'series': {'id': id, 'title': title, 'cover': cover},
        };
    adapter.body = {
      'data': [
        row(1, {'x': 1}, 'https://cdn.example/a.jpg', 80),
        row(2, 'Fallback', {
          'x350': {'x1': '', 'x2': 'https://cdn.example/b.jpg'}
        }, '80'),
        row(3, 'CoverRusak', 'bukan-url', 150),
        row(4, 'Valid', 'https://cdn.example/d.jpg', 86.62),
      ],
    };
    final out = await svc.fetchList();
    expect(out.map((e) => e.item.title).toList(),
        ['Fallback', 'CoverRusak', 'Valid']);
    expect('${out[0].item.cover}', 'https://cdn.example/b.jpg');
    expect(out[0].score, isNull);
    expect('${out[1].item.cover}', '');
    // Pin clamp lama: ratingIn(9999)=10, 150 tetap 10.
    expect(out[1].score, 10.0);
    expect(out[2].score, closeTo(8.662, 0.001));
    // Rating NaN tidak jadi 10 karangan.
    expect(MangaBakaService.ratingIn(double.nan), 0);
    expect(MangaBakaService.ratingOut(double.nan), 0);
  });

  test('jarum95: BetaSeries title stringify tidak karangan', () async {
    final svc =
        BetaSeriesService(dio, apiKey: 'test-key', listenForLinks: false);
    addTearDown(svc.dispose);
    await svc.importSession({
      'accessToken': 'seed-token',
      'viewerName': 'viewer7',
      'viewerAvatar': null,
    });
    adapter.route = (uri) {
      if (uri.path.contains('/shows/member')) {
        return {
          'shows': [
            {'id': 1, 'title': {'x': 1}},
            {'id': 2, 'title': 123},
            {'id': 3, 'title': 'Valid'},
          ],
        };
      }
      return {'movies': <Object?>[]};
    };
    final out = await svc.fetchList();
    expect(out.map((e) => e.item.title).toList(), ['', '', 'Valid']);
  });

  test('jarum95: Simkl cast/score>10/poster rusak', () async {
    await Hive.box(SimklService.boxName)
        .putAll({'accessToken': 'tok', 'viewerName': 'S'});
    final svc = SimklService(dio);
    addTearDown(svc.dispose);
    Map<String, Object?> e(int id, Object? status, Object? title,
            Object? rating, Object? poster) =>
        {
          'status': status,
          'user_rating': rating,
          'show': {
            'title': title,
            'poster': poster,
            'ids': {'simkl': id},
          },
        };
    adapter.body = {
      'anime': [
        e(1, 123, 'StatusRusak', 8, 'abc'),
        e(2, 'watching', 123, 11, 'httpx://evil.example/a.jpg'),
        e(3, 'watching', 'Valid', '8', '20/abc'),
        e(4, 'watching', 'PosterRusak', 999, '../rahasia'),
      ],
      'shows': {'bukan': 'list'},
      'movies': [],
    };
    final out = await svc.fetchList();
    expect(out.map((x) => x.item.title).toList(),
        ['Unknown', 'Valid', 'PosterRusak']);
    expect(out.map((x) => x.score).toList(), [null, 8.0, null]);
    expect(out[0].item.cover, isNull);
    expect('${out[1].item.cover}',
        'https://simkl.in/posters/20/abc_m.jpg');
    expect(out[2].item.cover, isNull);
  });

  test('jarum95: retry fromMap cast + dedupe NaN', () async {
    final bad = TrackerQueuedWrite.fromMap({
      'trackerName': 'Fake',
      'op': 'scrobble',
      'args': {'malId': 55},
      'auto': false,
      'attempts': '3',
      'enqueuedAtMs': -5,
      'nextAttemptAtMs': 1.5,
      'lastError': 123,
    });
    expect(bad, isNotNull);
    expect(bad!.attempts, 0);
    expect(bad.enqueuedAtMs, 0);
    expect(bad.nextAttemptAtMs, 0);
    expect(bad.lastError, isNull);
    final ok = TrackerQueuedWrite.fromMap({
      'trackerName': 'Fake',
      'op': 'scrobble',
      'args': {'malId': 55},
      'auto': true,
      'attempts': 3,
      'enqueuedAtMs': 1000,
      'nextAttemptAtMs': 2000,
      'lastError': 'offline',
    });
    expect(ok!.attempts, 3);
    expect(ok.enqueuedAtMs, 1000);
    expect(ok.lastError, 'offline');
    // Args NaN/Infinity tidak membunuh enqueue/dedupe/remove.
    final q = TrackerRetryQueue(MemoryTrackerRetryStore());
    TrackerQueuedWrite entry(double score) => TrackerQueuedWrite(
          trackerName: 'Fake',
          op: 'updateEntry',
          args: {'malId': 55, 'score': score},
          auto: false,
          attempts: 0,
          enqueuedAtMs: 0,
          nextAttemptAtMs: 0,
        );
    await q.enqueue(entry(double.nan));
    await q.enqueue(entry(double.infinity));
    expect(q.length, 2);
    await q.enqueue(entry(double.nan));
    expect(q.length, 2);
    await q.remove(entry(double.nan));
    expect(q.length, 1);
  });

  test('jarum95: hub replay score>10 null, valid utuh', () async {
    final fake = _FakeTracker();
    TrackerQueuedWrite entry(double score) => TrackerQueuedWrite(
          trackerName: 'Fake',
          op: 'updateEntry',
          args: {'malId': 55, 'score': score, 'title': 'A'},
          auto: false,
          attempts: 0,
          enqueuedAtMs: 0,
          nextAttemptAtMs: 0,
        );
    final store = MemoryTrackerRetryStore([entry(11), entry(-3)]);
    final hub = TrackerHub([fake], retryQueue: TrackerRetryQueue(store));
    final results = await hub.flushRetryQueue(force: true);
    expect(results.map((r) => r.outcome).toList(),
        List.filled(2, TrackerWriteOutcome.succeeded));
    expect(fake.lastScore, isNull);
    final store2 = MemoryTrackerRetryStore([entry(8)]);
    final hub2 = TrackerHub([fake], retryQueue: TrackerRetryQueue(store2));
    await hub2.flushRetryQueue(force: true);
    expect(fake.lastScore, 8.0);
  });
}
