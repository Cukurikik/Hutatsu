// S94 jarum94 sisa siklus93: (1) MAL resolve anime/manga
// id/total cast mentah + cached int negatif — String
// membunuh resolve, pecahan dipotong, -3/0 lolos +
// cache poison; (2) MangaBaka progress round negatif/
// pecahan, total int negatif, series id stringify
// '+55'/-3/12.5; (3) BetaSeries search poster cast
// membunuh seluruh search + cached resolve int negatif;
// (4) Simkl score _asDouble 'NaN'/'Infinity' lolos;
// (5) avatar fragment lolos; (6) tracker_hub replay
// args rusak cast/negatif. Fix satu definisi kanonik +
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
import 'package:hutatsu/core/tracker/tracker_avatar_url.dart';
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
    dir = await Directory.systemTemp.createTemp('jarum94_s94');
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

  test('jarum94: MAL resolve id/total rusak, kanonik utuh', () async {
    await Hive.box('mal').putAll({'accessToken': 'tok', 'viewerName': 'V'});
    await Hive.box('mal').put(
        'expiresAt', DateTime.now().millisecondsSinceEpoch + 3600000);
    final svc = MalService(dio);
    addTearDown(svc.dispose);
    Object? searchId;
    Object? searchTotal;
    adapter.route = (uri) {
      if (uri.queryParameters.containsKey('q')) {
        return {
          'data': [
            {
              'node': {'id': searchId, 'num_episodes': searchTotal}
            }
          ]
        };
      }
      return {'title': 'Judul', 'num_episodes': 24};
    };
    // id rusak: resolve null, entry tidak pernah diminta.
    for (final bad in ['+55', '-3', 12.5, -3, 0]) {
      searchId = bad;
      searchTotal = 24;
      adapter.paths.clear();
      expect(await svc.fetchEntry(title: 'Judul $bad'), isNull, reason: '$bad');
      expect(adapter.paths.length, 1, reason: '$bad');
    }
    // id string digit kanonik + total string digit utuh.
    searchId = '55';
    searchTotal = '24';
    final ok = await svc.fetchEntry(title: 'Judul valid');
    expect(ok, isNotNull);
    expect(ok!.title, 'Judul');
    expect(adapter.paths.last, endsWith('/anime/55'));
    // total rusak tidak membunuh resolve id valid.
    searchId = 56;
    searchTotal = '-5';
    final ok2 = await svc.fetchEntry(title: 'Judul total rusak');
    expect(ok2, isNotNull);
    expect(adapter.paths.last, endsWith('/anime/56'));
    // cached resolve negatif tidak dipakai: cari ulang.
    await Hive.box('mal').put('title2mal', {'judul cache': -3});
    searchId = 57;
    searchTotal = 12;
    final ok3 = await svc.fetchEntry(title: 'Judul Cache');
    expect(ok3, isNotNull);
    expect(adapter.paths.last, endsWith('/anime/57'));
  });

  test('jarum94: MangaBaka progress/total/series id rusak', () async {
    await Hive.box(MangaBakaService.boxName).put('accessToken', 'tok');
    final svc = MangaBakaService(dio);
    addTearDown(svc.dispose);
    Map<String, Object?> row(
            Object? id, Object? prog, Object? total, String title) =>
        {
          'state': 'reading',
          'progress_chapter': prog,
          'series': {'id': id, 'title': title, 'total_chapters': total},
        };
    adapter.body = {
      'data': [
        row(1, -3, -5, 'A'),
        row(2, 12.5, '24', 'B'),
        row('+55', 3, 24, 'C'),
        row(-3, 3, 24, 'D'),
        row(12.5, 3, 24, 'E'),
        row('55', 0, 0, 'F'),
        row(7, '3', 24, 'G'),
      ],
    };
    final out = await svc.fetchList();
    expect(out.map((e) => e.item.title).toList(), ['A', 'B', 'F', 'G']);
    expect(out[0].progress, isNull);
    expect(out[0].totalEpisodes, isNull);
    expect(out[1].progress, isNull);
    expect(out[1].totalEpisodes, 24);
    expect('${out[2].item.id}', 'tracker:mangabaka:manga:55');
    expect(out[2].progress, 0);
    expect(out[2].totalEpisodes, isNull);
    expect(out[3].progress, 3);
  });

  test('jarum94: BetaSeries search poster rusak tidak membunuh search',
      () async {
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
              'id': 11,
              'title': 'Rusak',
              'images': {'poster': 123, 'show': 456}
            },
          ]
        };
      }
      return {
        'show': {'id': 11, 'title': 'Rusak', 'user': <String, Object?>{}}
      };
    };
    final out = await svc.fetchEntry(title: 'Rusak');
    expect(out, isNotNull);
    expect(out!.title, 'Rusak');
    expect(adapter.paths.last, contains('/shows/display'));
  });

  test('jarum94: Simkl score NaN/Infinity null, kanonik utuh', () async {
    await Hive.box(SimklService.boxName)
        .putAll({'accessToken': 'tok', 'viewerName': 'S'});
    final svc = SimklService(dio);
    addTearDown(svc.dispose);
    Map<String, Object?> e(int id, Object? rating) => {
          'status': 'watching',
          'user_rating': rating,
          'show': {
            'title': 'T$id',
            'ids': {'simkl': id},
          },
        };
    adapter.body = {
      'anime': [
        e(1, 'NaN'),
        e(2, 'Infinity'),
        e(3, '-5'),
        e(4, '8'),
        e(5, 8.5),
        e(6, 0),
      ],
      'shows': [],
      'movies': [],
    };
    final out = await svc.fetchList();
    expect(out.length, 6);
    expect(out.map((x) => x.score).toList(),
        [null, null, null, 8.0, 8.5, null]);
  });

  test('jarum94: avatar fragment null, query signed utuh', () {
    for (final u in [
      'https://cdn.example/a.png#frag',
      'https://cdn.example/a.png#@evil.example',
      'https://cdn.example/a.png?x=1#token=abc',
    ]) {
      expect(cleanTrackerAvatarUrl(u), isNull, reason: u);
    }
    const ok = 'https://cdn.example/a.png?sig=abc&exp=123';
    expect(cleanTrackerAvatarUrl(ok), ok);
    const ok2 = 'https://cdn.example/a.png';
    expect(cleanTrackerAvatarUrl(ok2), ok2);
  });

  test('jarum94: tracker_hub replay args rusak fail-closed', () async {
    final fake = _FakeTracker();
    TrackerQueuedWrite entry(String op, Map<String, Object?> args) =>
        TrackerQueuedWrite(
          trackerName: 'Fake',
          op: op,
          args: args,
          auto: false,
          attempts: 0,
          enqueuedAtMs: 0,
          nextAttemptAtMs: 0,
        );
    final store = MemoryTrackerRetryStore([
      entry('scrobble', {'malId': '55', 'episode': -3, 'title': 'A'}),
      entry('updateEntry', {
        'malId': -3,
        'score': 'NaN',
        'progress': 2.5,
        'title': 'B',
      }),
      entry('scrobble', {'malId': 55, 'episode': 3, 'title': 'C'}),
    ]);
    final hub = TrackerHub([fake], retryQueue: TrackerRetryQueue(store));
    final results = await hub.flushRetryQueue(force: true);
    expect(results.length, 3);
    expect(results.map((r) => r.outcome).toList(),
        List.filled(3, TrackerWriteOutcome.succeeded));
    expect(fake.writes, 3);
    expect(await hub.pendingRetryCount, 0);
    // Args rusak tidak menulis nilai karangan ke tracker:
    // episode negatif/score NaN/progress pecahan/malId
    // negatif tidak pernah sampai sebagai nilai itu.
    expect(fake.lastEpisode, 3);
    expect(fake.lastMalId, const MalId(55));
    expect(fake.lastScore, isNull);
    expect(fake.lastProgress, isNull);
  });
}
