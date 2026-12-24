// S101 jarum101 sisa siklus100: (1) hub replay bool/
// enum/title/imdb varian sah hilang; (2) retry fromMap
// auto string + nama/op spasi; (3) Simkl
// poster spasi tepi kosong; (4) MangaBaka type novel
// spasi-case jatuh entri manga; (5) MAL fetchEntry
// title kosong bukan null; (6) hub pinnedId spasi
// tidak sampai tracker. Fix definisi kanonik S99/S100,
// pin valid utuh.
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/tracker/mal_service.dart';
import 'package:hutatsu/core/tracker/mangabaka_service.dart';
import 'package:hutatsu/core/tracker/simkl_service.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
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

class _Fake extends ChangeNotifier implements Tracker {
  bool? tmdbIsTv;
  bool? novel;
  bool? isPrivate;
  MediaKind? kind;
  WatchStatus? status;
  String? title;
  String? imdb;
  String? pinned;
  @override
  String get displayName => 'Fake';
  @override
  bool get supportsReading => true;
  @override
  bool get isConnected => true;
  @override
  String? get viewerName => 'v';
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
  }) async {}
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
    this.tmdbIsTv = tmdbIsTv;
    this.novel = novel;
    this.kind = kind;
    this.title = title;
    imdb = imdbId?.toString();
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
  }) async {}
  @override
  Future<void> removeFromList({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    EntityId? pinnedId,
    MediaKind kind = MediaKind.anime,
  }) async {}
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
  }) async {
    pinned = pinnedId?.toString();
    return const TrackerEntry(trackerName: 'Fake', onList: true);
  }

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
    this.status = status;
    this.isPrivate = isPrivate;
    this.kind = kind;
    pinned = pinnedId?.toString();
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
    dir = await Directory.systemTemp.createTemp('jarum101_s101');
    Hive.init(dir.path);
    await MalService.init();
    await SimklService.init();
    await MangaBakaService.init();
    adapter = _Adapter();
    dio = Dio()..httpClientAdapter = adapter;
  });

  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('jarum101: hub replay varian sah kanonik', () async {
    final fake = _Fake();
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
    final hub = TrackerHub(
      [fake],
      retryQueue: TrackerRetryQueue(MemoryTrackerRetryStore([
        entry('scrobble', {
          'title': '  Judul  ',
          'imdbId': ' tt123 ',
          'tmdbIsTv': 'true',
          'novel': 1,
          'kind': ' Manga ',
          'episode': 3,
        }),
        entry('updateEntry', {
          'status': ' Watching ',
          'isPrivate': '1',
          'kind': 'MOVIE',
          'pinnedId': ' 725 ',
        }),
      ])),
    );
    final out = await hub.flushRetryQueue(force: true);
    expect(out.map((e) => e.outcome).toList(), [
      TrackerWriteOutcome.succeeded,
      TrackerWriteOutcome.succeeded,
    ]);
    expect(fake.title, 'Judul');
    expect(fake.imdb, contains('tt123'));
    expect(fake.imdb, isNot(contains(' tt123 ')));
    expect(fake.tmdbIsTv, isTrue);
    expect(fake.novel, isTrue);
    expect(fake.status, WatchStatus.watching);
    expect(fake.isPrivate, isTrue);
    expect(fake.kind, MediaKind.movie);
    expect(fake.pinned, contains('725'));
    expect(fake.pinned, isNot(contains(' 725 ')));
  });

  test('jarum101: retry fromMap varian sah kanonik', () {
    final e = TrackerQueuedWrite.fromMap({
      'trackerName': ' Fake ',
      'op': ' scrobble ',
      'args': <String, Object?>{},
      'auto': 'true',
      'attempts': '3',
      'enqueuedAtMs': '1000',
      'nextAttemptAtMs': 2000,
      'lastError': '  offline  ',
    });
    expect(e, isNotNull);
    expect(e!.trackerName, 'Fake');
    expect(e.op, 'scrobble');
    expect(e.auto, isTrue);
    // Pin S95 utuh: hitungan string rusak jadi 0.
    expect(e.attempts, 0);
    expect(e.enqueuedAtMs, 0);
    expect(e.nextAttemptAtMs, 2000);
    expect(e.lastError, 'offline');
    final blank = TrackerQueuedWrite.fromMap({
      'trackerName': 'Fake',
      'op': 'scrobble',
      'args': <String, Object?>{},
      'auto': 0,
      'attempts': -1,
      'enqueuedAtMs': 0,
      'nextAttemptAtMs': 0,
      'lastError': '   ',
    });
    expect(blank!.auto, isFalse);
    expect(blank.attempts, 0);
    expect(blank.lastError, isNull);
  });

  test('jarum101: Simkl poster spasi tepi tidak kosong', () async {
    await Hive.box(SimklService.boxName)
        .putAll({'accessToken': 'tok', 'viewerName': 'S'});
    final svc = SimklService(dio);
    addTearDown(svc.dispose);
    Map<String, Object?> row(int id, Object? poster) => {
          'status': 'watching',
          'show': {
            'title': 'Judul$id',
            'poster': poster,
            'ids': {'simkl': id},
          },
        };
    adapter.body = {
      'anime': [
        row(1, ' 12/abc123 '),
        row(2, ' https://cdn.example/p.jpg '),
        row(3, '12/def456'),
      ],
      'shows': [],
      'movies': [],
    };
    final out = await svc.fetchList();
    expect(out.map((e) => '${e.item.cover}').toList(), [
      'https://simkl.in/posters/12/abc123_m.jpg',
      'https://cdn.example/p.jpg',
      'https://simkl.in/posters/12/def456_m.jpg',
    ]);
  });

  test('jarum101: MangaBaka type novel spasi-case', () async {
    await Hive.box(MangaBakaService.boxName).put('accessToken', 'tok');
    final svc = MangaBakaService(dio);
    addTearDown(svc.dispose);
    adapter.route = (uri) {
      if (uri.path.contains('/series/search')) {
        return {
          'data': [
            {'id': 11, 'type': 'manga'},
            {'id': 22, 'type': ' Novel '},
          ],
        };
      }
      final id = uri.path.endsWith('/22') ? 22 : 11;
      return {
        'data': {
          'state': 'reading',
          'progress_chapter': 3,
          'Series': {
            'id': id,
            'title': 'Judul',
            'type': 'novel',
            'canonical_url': 'https://mangabaka.example/series/$id',
          },
        },
      };
    };
    final entry = await svc.fetchEntry(title: 'Judul', kind: MediaKind.manga, novel: true);
    expect(entry, isNotNull);
    expect('${entry!.url}', contains('22'));
  });

  test('jarum101: MAL fetchEntry title kosong null', () async {
    await Hive.box('mal').putAll({'accessToken': 'tok', 'viewerName': 'V'});
    await Hive.box('mal').put(
        'expiresAt', DateTime.now().millisecondsSinceEpoch + 3600000);
    final svc = MalService(dio);
    addTearDown(svc.dispose);
    adapter.body = {
      'id': 1,
      'title': '   ',
      'num_episodes': 12,
      'my_list_status': {'status': 'watching', 'score': 8},
    };
    final blank = await svc.fetchEntry(malId: const MalId(1));
    expect(blank, isNotNull);
    expect(blank!.title, isNull);
    adapter.body = {
      'id': 1,
      'title': '  Judul  ',
      'num_episodes': 12,
      'my_list_status': {'status': 'watching', 'score': 8},
    };
    final ok = await svc.fetchEntry(malId: const MalId(1));
    expect(ok!.title, 'Judul');
  });

  test('jarum101: hub pinnedId spasi sampai tracker', () async {
    final fake = _Fake();
    final hub = TrackerHub(
      [fake],
      retryQueue: TrackerRetryQueue(MemoryTrackerRetryStore()),
    );
    await hub.fetchEntries(pinnedIds: {'Fake': EntityId(' 725 ')});
    expect(fake.pinned, contains('725'));
    expect(fake.pinned, isNot(contains(' 725 ')));
    await hub.fetchEntries(pinnedIds: {'Fake': EntityId('   ')});
    expect(fake.pinned, isNull);
  });
}
