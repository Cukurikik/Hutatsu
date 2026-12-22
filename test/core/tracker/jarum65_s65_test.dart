import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/anilist/anilist_service.dart';
import 'package:hutatsu/core/anilist/anilist_store.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/tracker/mal_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// S65 (audit residual kelas jarum64): AniList local writes
/// AFTER a mutation await (scrobbled mark, pending queue,
/// remove-pending, completed mark, removal mark reset,
/// updateEntry mark) sat outside the generation guard, and
/// AniList/MAL resolve caches were put after awaits with no
/// marker (Beta resolve cache was guarded in S64). A
/// same-value re-login mid-mutation/mid-resolve wrote the old
/// session's mark/queue/cache under the new owner; a queued
/// scrobble would later flush onto the new account.
class _Adapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  Completer<void>? holdAniMutation;
  Completer<void>? holdAniResolve;
  Completer<void>? holdMal;
  bool failAniMutation = false;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final Object body;
    if (options.uri.host.contains('anilist')) {
      final q = '${(options.data as Map?)?['query'] ?? ''}';
      if (q.contains('SaveMediaListEntry') ||
          q.contains('DeleteMediaListEntry') ||
          q.contains('mediaListEntry')) {
        if (holdAniMutation != null) await holdAniMutation!.future;
        if (failAniMutation) {
          body = {'data': <String, dynamic>{}};
        } else if (q.contains('DeleteMediaListEntry')) {
          body = {
            'data': {
              'DeleteMediaListEntry': {'deleted': true},
            },
          };
        } else if (q.contains('mediaListEntry')) {
          body = {
            'data': {
              'Media': {
                'mediaListEntry': {'id': 55},
              },
            },
          };
        } else {
          body = {
            'data': {
              'SaveMediaListEntry': {'id': 99},
            },
          };
        }
      } else {
        if (holdAniResolve != null) await holdAniResolve!.future;
        body = {
          'data': {
            'Media': {'id': 7, 'episodes': 12},
          },
        };
      }
    } else if (options.uri.host.contains('myanimelist')) {
      if (holdMal != null) await holdMal!.future;
      if (options.method == 'GET' &&
          options.uri.queryParameters.containsKey('q')) {
        body = {
          'data': [
            {
              'node': {'id': 21, 'title': 'Old MAL Title', 'num_episodes': 12},
            },
          ],
        };
      } else if (options.method == 'GET') {
        body = {'id': 21, 'title': 'Old MAL Title', 'num_episodes': 12};
      } else {
        body = {'ok': true};
      }
    } else {
      body = <String, dynamic>{};
    }
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late _Adapter adapter;
  late Dio dio;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum65_s65');
    Hive.init(dir.path);
    await MalService.init();
    await AniListStore.init();
    adapter = _Adapter();
    dio = Dio()..httpClientAdapter = adapter;
  });

  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Future<AniListService> seedAniList() async {
    final store = AniListStore();
    await store.saveSession(token: 'old-token', expiresAt: 0);
    await store.saveViewer(id: EntityNumericId(1), name: 'Old Ani');
    return AniListService(dio);
  }

  Future<void> swapAniListSameValue(AniListService svc) async {
    await svc.disconnect();
    await svc.importSession({
      'accessToken': 'old-token',
      'expiresAt': 0,
      'viewerId': 1,
      'viewerName': 'Old Ani',
    });
  }

  test('S65 AniList scrobble swap during saveProgress writes no local mark',
      () async {
    adapter.holdAniMutation = Completer<void>();
    final svc = await seedAniList();
    final write = svc.scrobble(malId: MalId(21), episode: 3);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await swapAniListSameValue(svc);
    adapter.holdAniMutation!.complete();
    await write;
    expect(AniListStore().scrobbledProgress(MediaId(7)), 0,
        reason: 'old session mark must not land under new owner');
    expect(AniListStore().pendingScrobbles, isEmpty);
    svc.dispose();
  });

  test('S65 AniList scrobble swap during failed saveProgress queues nothing',
      () async {
    adapter.holdAniMutation = Completer<void>();
    adapter.failAniMutation = true;
    final svc = await seedAniList();
    final write = svc.scrobble(malId: MalId(21), episode: 3);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await swapAniListSameValue(svc);
    adapter.holdAniMutation!.complete();
    await write;
    expect(AniListStore().pendingScrobbles, isEmpty,
        reason: 'old session queue must not flush onto new account');
    svc.dispose();
  });

  test('S65 AniList setStatus completed swap during saveProgress no mark',
      () async {
    adapter.holdAniMutation = Completer<void>();
    final svc = await seedAniList();
    final write =
        svc.setStatus(malId: MalId(21), status: WatchStatus.completed);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await swapAniListSameValue(svc);
    adapter.holdAniMutation!.complete();
    await write;
    expect(AniListStore().scrobbledProgress(MediaId(7)), 0,
        reason: 'completed mark must not land cross-session');
    svc.dispose();
  });

  test('S65 AniList removeFromList swap during delete keeps new owner mark',
      () async {
    adapter.holdAniMutation = Completer<void>();
    final svc = await seedAniList();
    final write = svc.removeFromList(pinnedId: EntityId('7'));
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await swapAniListSameValue(svc);
    await AniListStore().setScrobbledProgress(MediaId(7), 5);
    adapter.holdAniMutation!.complete();
    await write;
    expect(AniListStore().scrobbledProgress(MediaId(7)), 5,
        reason: 'stale removal must not reset new owner mark');
    svc.dispose();
  });

  test('S65 AniList updateEntry swap during saveEntry writes no local mark',
      () async {
    adapter.holdAniMutation = Completer<void>();
    final svc = await seedAniList();
    final write = svc.updateEntry(pinnedId: EntityId('7'), progress: 4);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await swapAniListSameValue(svc);
    adapter.holdAniMutation!.complete();
    await write;
    expect(AniListStore().scrobbledProgress(MediaId(7)), 0,
        reason: 'manual-edit mark must not land cross-session');
    svc.dispose();
  });

  test('S65 AniList resolve swap writes no resolve cache', () async {
    adapter.holdAniResolve = Completer<void>();
    final svc = await seedAniList();
    final write = svc.scrobble(title: 'Old Ani Title', episode: 3);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await swapAniListSameValue(svc);
    adapter.holdAniResolve!.complete();
    await write;
    final box = Hive.box(AniListStore.boxName);
    final titleCache = box.get('title2al');
    final epsCache = box.get('mediaEps');
    expect(titleCache is Map ? titleCache['old ani title'] : null, isNull,
        reason: 'resolve cache must not be put cross-session');
    expect(epsCache is Map ? epsCache['7'] : null, isNull,
        reason: 'episodes cache must not be put cross-session');
    svc.dispose();
  });

  Future<MalService> seedMal() async {
    final svc = MalService(dio);
    await svc.importSession({
      'accessToken': 'old-token',
      'refreshToken': 'old-refresh',
      'expiresAt': DateTime.now().millisecondsSinceEpoch + 3600000,
      'viewerName': 'Old MAL',
    });
    return svc;
  }

  Future<void> swapMalSameValue(MalService svc) async {
    await svc.disconnect();
    await svc.importSession({
      'accessToken': 'old-token',
      'refreshToken': 'old-refresh',
      'expiresAt': DateTime.now().millisecondsSinceEpoch + 3600000,
      'viewerName': 'Old MAL',
    });
  }

  test('S65 MAL resolve-by-title swap writes no resolve cache', () async {
    adapter.holdMal = Completer<void>();
    final svc = await seedMal();
    final write = svc.markWatching(title: 'Old MAL Title');
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await swapMalSameValue(svc);
    adapter.holdMal!.complete();
    await expectLater(write, throwsA(anything),
        reason: 'stale writer must fail closed');
    final box = Hive.box(MalService.boxName);
    final titleCache = box.get('title2mal');
    final epsCache = box.get('eps');
    expect(titleCache is Map ? titleCache['old mal title'] : null, isNull,
        reason: 'title cache must not be put cross-session');
    expect(epsCache is Map ? epsCache['21'] : null, isNull,
        reason: 'eps cache must not be put cross-session');
    expect(adapter.requests.where((r) => r.method == 'PATCH'), isEmpty);
    svc.dispose();
  });

  test('S65 MAL total-by-id swap writes no eps cache', () async {
    adapter.holdMal = Completer<void>();
    final svc = await seedMal();
    final write = svc.scrobble(malId: MalId(21), episode: 3);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await swapMalSameValue(svc);
    adapter.holdMal!.complete();
    await expectLater(write, throwsA(anything),
        reason: 'stale scrobble must fail closed');
    final box = Hive.box(MalService.boxName);
    final epsCache = box.get('eps');
    expect(epsCache is Map ? epsCache['21'] : null, isNull,
        reason: 'eps cache must not be put cross-session');
    expect(adapter.requests.where((r) => r.method == 'PATCH'), isEmpty);
    svc.dispose();
  });
}
