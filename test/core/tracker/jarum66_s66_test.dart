import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/anilist/anilist_service.dart';
import 'package:hutatsu/core/anilist/anilist_store.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/tracker/betaseries_service.dart';
import 'package:hutatsu/core/tracker/mangabaka_service.dart';
import 'package:hutatsu/core/tracker/simkl_service.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// S66 (sisa jarum65 + audit residual kelas sama): MangaBaka
/// _patch checked only the token VALUE between PATCH 404 and
/// the POST-batch add, _onUnauthorized dropped the token on
/// value equality alone, and fetchEntry rechecked only the
/// value after resolution — a same-value re-login mid-flight
/// passed every one. BetaSeries writers accepted an explicit
/// stale generation and only failed deep inside resolve/post.
/// Simkl _post/_addToList/_fetchViewer and BetaSeries
/// _fetchViewer generation parameters were optional, so a
/// forgotten threading compiled silently.
class _Adapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  Completer<void>? holdPatch;
  Completer<void>? holdSearch;
  Completer<void>? holdLibrary;
  Completer<void>? holdDelete;
  int libraryStatus = 200;
  bool failAniSave = false;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final path = options.uri.path;
    var status = 200;
    Object body = {'ok': true};
    if (options.uri.host.contains('anilist')) {
      final q = '${(options.data as Map?)?['query'] ?? ''}';
      if (q.contains('SaveMediaListEntry')) {
        if (holdPatch != null) await holdPatch!.future;
        body = failAniSave
            ? {'data': <String, dynamic>{}}
            : {
                'data': {
                  'SaveMediaListEntry': {'id': 99},
                },
              };
      } else {
        body = {
          'data': {
            'Media': {'id': 7, 'episodes': 12},
          },
        };
      }
    } else if (options.method == 'PATCH') {
      if (holdPatch != null) await holdPatch!.future;
      status = 404;
      body = {'error': 'not in library'};
    } else if (options.method == 'DELETE') {
      if (holdDelete != null) await holdDelete!.future;
      status = 401;
      body = {'error': 'unauthorized'};
    } else if (path.endsWith('/series/search')) {
      if (holdSearch != null) await holdSearch!.future;
      body = {
        'data': [
          {'id': 725, 'title': 'One Punch Man', 'type': 'manga'},
        ],
      };
    } else if (path.endsWith('/my/library')) {
      if (holdLibrary != null) await holdLibrary!.future;
      status = libraryStatus;
      body = {
        'data': [
          {
            'state': 'reading',
            'progress_chapter': 3,
            'Series': {'id': 725, 'title': 'One Punch Man', 'type': 'manga'},
          },
        ],
      };
    } else if (path.contains('/my/library/')) {
      body = {
        'data': {'state': 'reading', 'progress_chapter': 3},
      };
    } else if (path.contains('/series/')) {
      body = {
        'data': {'id': 725, 'title': 'One Punch Man', 'total_chapters': 100},
      };
    }
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  int count(String method, String pathPart) => requests
      .where((r) => r.method == method && r.uri.path.contains(pathPart))
      .length;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late _Adapter adapter;
  late Dio dio;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum66_s66');
    Hive.init(dir.path);
    await MangaBakaService.init();
    await BetaSeriesService.init();
    await SimklService.init();
    await AniListStore.init();
    adapter = _Adapter();
    dio = Dio()..httpClientAdapter = adapter;
  });

  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Future<MangaBakaService> seedMb() async {
    final svc = MangaBakaService(dio);
    await svc.importSession(
        {'accessToken': 'old-token', 'viewerName': 'Old'});
    return svc;
  }

  Future<void> swapMbSameValue(MangaBakaService svc) =>
      svc.importSession({'accessToken': 'old-token', 'viewerName': 'Old'});

  test('S66 MangaBaka patch 404 swap same-value sends no POST batch',
      () async {
    adapter.holdPatch = Completer<void>();
    final svc = await seedMb();
    final write =
        svc.markWatching(title: 'One Punch Man', kind: MediaKind.manga);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await swapMbSameValue(svc);
    adapter.holdPatch!.complete();
    await expectLater(write, throwsA(isA<TrackerWriteException>()));
    expect(adapter.count('POST', '/my/library/batch'), 0,
        reason: 'old entry must not be added under the new session');
    svc.dispose();
  });

  test('S66 MangaBaka fetchList 401 swap same-value keeps new token',
      () async {
    adapter.holdLibrary = Completer<void>();
    adapter.libraryStatus = 401;
    final svc = await seedMb();
    final read = svc.fetchList();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await swapMbSameValue(svc);
    adapter.holdLibrary!.complete();
    expect(await read, isEmpty);
    expect(Hive.box(MangaBakaService.boxName).get('accessToken'),
        'old-token',
        reason: 'old session 401 must not drop the new session token');
    svc.dispose();
  });

  test('S66 MangaBaka remove 401 swap same-value keeps new token',
      () async {
    adapter.holdDelete = Completer<void>();
    final svc = await seedMb();
    final write = svc.removeFromList(
        title: 'One Punch Man',
        pinnedId: EntityId('725'),
        kind: MediaKind.manga);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await swapMbSameValue(svc);
    adapter.holdDelete!.complete();
    await expectLater(write, throwsA(isA<TrackerWriteException>()));
    expect(Hive.box(MangaBakaService.boxName).get('accessToken'),
        'old-token');
    svc.dispose();
  });

  test('S66 MangaBaka fetchEntry swap during search reads no library',
      () async {
    adapter.holdSearch = Completer<void>();
    final svc = await seedMb();
    final read =
        svc.fetchEntry(title: 'One Punch Man', kind: MediaKind.manga);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await swapMbSameValue(svc);
    adapter.holdSearch!.complete();
    expect(await read, isNull);
    expect(adapter.count('GET', '/my/library/'), 0,
        reason: 'new account entry must not be read for old sheet');
    svc.dispose();
  });

  test('S66 BetaSeries setStatus stale generation aborts at entry',
      () async {
    final svc = BetaSeriesService(
      dio,
      apiKey: 'test-key',
      identityLoaded: () => true,
      isKids: () => false,
      incognito: () => false,
      scopeKey: () => 'account-a|profile-1',
      exchangeCode: (code) async => 'token-for-$code',
      listenForLinks: false,
    );
    await svc.importSession(
        {'accessToken': 'seed-token', 'viewerName': 'viewer7'});
    adapter.requests.clear();
    await expectLater(
      svc.setStatus(
        title: 'Some Movie',
        status: WatchStatus.completed,
        kind: MediaKind.movie,
        generation: 999999,
      ),
      throwsA(isA<TrackerWriteException>().having(
          (e) => e.message, 'message', contains('account changed'))),
    );
    expect(adapter.requests, isEmpty);
    svc.dispose();
  });

  test('S66 Simkl playback swap same-value sends no scrobble', () async {
    final svc = SimklService(dio);
    await svc.importSession(
        {'accessToken': 'old-token', 'viewerName': 'Old'});
    final session = svc.playbackSession(
      malId: MalId(21),
      episode: 3,
      allowed: () => true,
    );
    expect(session, isNotNull);
    await svc.importSession(
        {'accessToken': 'old-token', 'viewerName': 'Old'});
    session!.update(positionMs: 1000, durationMs: 100000, playing: true);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(adapter.count('POST', '/scrobble/'), 0);
    svc.dispose();
  });

  Future<AniListService> seedAni() async {
    final store = AniListStore();
    await store.saveSession(token: 'old-token', expiresAt: 0);
    await store.saveViewer(id: EntityNumericId(1), name: 'Old Ani');
    return AniListService(dio);
  }

  test('S66 AniList stale scrobble is stale, not failed', () async {
    adapter.holdPatch = Completer<void>();
    final svc = await seedAni();
    final logs = <String>[];
    final oldDebugPrint = debugPrint;
    debugPrint = (message, {wrapWidth}) {
      if (message != null) logs.add(message);
    };
    try {
      final write = svc.scrobble(malId: MalId(21), episode: 3);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      await svc.importSession({
        'accessToken': 'old-token',
        'expiresAt': 0,
        'viewerId': 1,
        'viewerName': 'Old Ani',
      });
      adapter.holdPatch!.complete();
      await write;
    } finally {
      debugPrint = oldDebugPrint;
    }
    expect(logs.join('\n'), contains('stale'),
        reason: 'account change mid-mutation is not a sync failure');
    expect(AniListStore().pendingScrobbles, isEmpty);
    svc.dispose();
  });

  test('S66 AniList queued scrobble stamps its owner viewer', () async {
    adapter.failAniSave = true;
    final svc = await seedAni();
    await svc.scrobble(malId: MalId(21), episode: 3);
    expect(AniListStore().pendingScrobbles, hasLength(1));
    expect(
        Hive.box(AniListStore.boxName).get('pendingOwnerViewerId'), 1,
        reason: 'queue must be scoped to the account that queued it');
    svc.dispose();
  });

  test('S66 AniList flushPending never flushes another owner queue',
      () async {
    final svc = await seedAni();
    await AniListStore()
        .queueScrobble(malId: MalId(21), episode: 3, kind: MediaKind.anime);
    await Hive.box(AniListStore.boxName).put('pendingOwnerViewerId', 1);
    await svc.importSession({
      'accessToken': 'new-token',
      'expiresAt': 0,
      'viewerId': 2,
      'viewerName': 'New Ani',
    });
    adapter.requests.clear();
    await svc.flushPending();
    expect(
        adapter.requests.where((r) =>
            '${(r.data as Map?)?['query'] ?? ''}'
                .contains('SaveMediaListEntry')),
        isEmpty,
        reason: 'old account queue must not land on the new account');
    expect(AniListStore().pendingScrobbles, hasLength(1));
    svc.dispose();
  });

  test('S66 AniList flushPending same owner still flushes', () async {
    final svc = await seedAni();
    await AniListStore()
        .queueScrobble(malId: MalId(21), episode: 3, kind: MediaKind.anime);
    await Hive.box(AniListStore.boxName).put('pendingOwnerViewerId', 1);
    await svc.flushPending();
    expect(AniListStore().pendingScrobbles, isEmpty);
    svc.dispose();
  });
}
