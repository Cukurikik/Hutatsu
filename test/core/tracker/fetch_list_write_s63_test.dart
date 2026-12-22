import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/anilist/anilist_service.dart';
import 'package:hutatsu/core/anilist/anilist_store.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/tracker/mal_service.dart';
import 'package:hutatsu/core/tracker/simkl_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// S63 (review62 jarum63): fetchList MAL/AniList had the same
/// stale-mid-fetch gap fetchEntry closed in S62, and the write
/// path (updateEntry) of MAL/AniList/Simkl resolved/wrote across
/// awaits with no generation marker, so a same-value re-login
/// (disconnect + re-import of the identical token) mid-flight
/// let the old session's list render / write land under the new
/// owner. Guard: capture generation + token, recheck after
/// every await, fail closed.
class _Adapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  Completer<void>? holdMal;
  Completer<void>? holdAniList;
  Completer<void>? holdSimklPost;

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
    final Map<String, dynamic> body;
    if (options.uri.host.contains('myanimelist')) {
      if (holdMal != null) await holdMal!.future;
      if (path.contains('animelist') || path.contains('mangalist')) {
        body = {
          'data': [
            {
              'node': {'id': 21, 'title': 'Old MAL Title'},
              'list_status': {'status': 'watching', 'score': 8},
            },
          ],
        };
      } else {
        body = {'id': 21, 'title': 'Old MAL Title', 'num_episodes': 12};
      }
    } else if (options.uri.host.contains('anilist')) {
      if (holdAniList != null) await holdAniList!.future;
      final q = '${(options.data as Map?)?['query'] ?? ''}';
      if (q.contains('MediaListCollection')) {
        body = {
          'data': {
            'MediaListCollection': {
              'lists': [
                {
                  'entries': [
                    {
                      'status': 'CURRENT',
                      'media': {
                        'id': 7,
                        'idMal': 21,
                        'title': {'romaji': 'Old Ani Title'},
                      },
                    },
                  ],
                },
              ],
            },
          },
        };
      } else if (q.contains('SaveMediaListEntry')) {
        body = {
          'data': {
            'SaveMediaListEntry': {'id': 1},
          },
        };
      } else {
        body = {
          'data': {
            'Media': {
              'id': 7,
              'idMal': 21,
              'title': {'romaji': 'Old Ani Title'},
              'episodes': 12,
            },
          },
        };
      }
    } else if (path.contains('/sync/')) {
      if (holdSimklPost != null) await holdSimklPost!.future;
      body = {'ok': true};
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
    dir = await Directory.systemTemp.createTemp('fetch_list_s63');
    Hive.init(dir.path);
    await MalService.init();
    await SimklService.init();
    await AniListStore.init();
    adapter = _Adapter();
    dio = Dio()..httpClientAdapter = adapter;
  });

  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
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

  Future<void> swapMal(MalService svc, {bool sameValue = false}) async {
    if (sameValue) await svc.disconnect();
    await svc.importSession({
      'accessToken': sameValue ? 'old-token' : 'new-token',
      'refreshToken': sameValue ? 'old-refresh' : 'new-refresh',
      'expiresAt': DateTime.now().millisecondsSinceEpoch + 3600000,
      'viewerName': sameValue ? 'Old MAL' : 'New MAL',
    });
  }

  test('S63 MAL fetchList swap mid-flight returns no old list', () async {
    adapter.holdMal = Completer<void>();
    final svc = await seedMal();
    final fetch = svc.fetchList();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await swapMal(svc);
    adapter.holdMal!.complete();
    expect(await fetch, isEmpty,
        reason: 'old account list must not render under the new owner');
    svc.dispose();
  });

  test('S63 MAL fetchList same-value swap returns no old list', () async {
    adapter.holdMal = Completer<void>();
    final svc = await seedMal();
    final fetch = svc.fetchList();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await swapMal(svc, sameValue: true);
    adapter.holdMal!.complete();
    expect(await fetch, isEmpty,
        reason: 'same-value re-login mid-flight must fail closed');
    svc.dispose();
  });

  Future<AniListService> seedAniList() async {
    final store = AniListStore();
    await store.saveSession(token: 'old-token', expiresAt: 0);
    await store.saveViewer(id: EntityNumericId(1), name: 'Old Ani');
    return AniListService(dio);
  }

  Future<void> swapAniList(AniListService svc,
      {bool sameValue = false}) async {
    if (sameValue) await svc.disconnect();
    await svc.importSession({
      'accessToken': sameValue ? 'old-token' : 'new-token',
      'expiresAt': 0,
      'viewerId': sameValue ? 1 : 2,
      'viewerName': sameValue ? 'Old Ani' : 'New Ani',
    });
  }

  test('S63 AniList fetchList swap mid-flight returns no old list',
      () async {
    adapter.holdAniList = Completer<void>();
    final svc = await seedAniList();
    final fetch = svc.fetchList();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await swapAniList(svc);
    adapter.holdAniList!.complete();
    expect(await fetch, isEmpty,
        reason: 'old account list must not render under the new owner');
    svc.dispose();
  });

  test('S63 AniList fetchList same-value swap returns no old list',
      () async {
    adapter.holdAniList = Completer<void>();
    final svc = await seedAniList();
    final fetch = svc.fetchList();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await swapAniList(svc, sameValue: true);
    adapter.holdAniList!.complete();
    expect(await fetch, isEmpty,
        reason: 'same-value re-login mid-flight must fail closed');
    svc.dispose();
  });

  test('S63 MAL updateEntry same-value swap during resolve writes nothing',
      () async {
    adapter.holdMal = Completer<void>();
    final svc = await seedMal();
    final write = svc.updateEntry(
        malId: MalId(21), status: WatchStatus.watching, progress: 3);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await swapMal(svc, sameValue: true);
    adapter.holdMal!.complete();
    await expectLater(write, throwsA(anything),
        reason: 'stale write must fail closed, not land cross-session');
    expect(
        adapter.requests.where((r) => r.method == 'PATCH'), isEmpty,
        reason: 'no PATCH may be sent for the old session');
    svc.dispose();
  });

  test(
      'S63 AniList updateEntry same-value swap during resolve writes nothing',
      () async {
    adapter.holdAniList = Completer<void>();
    final svc = await seedAniList();
    final write = svc.updateEntry(
        malId: MalId(21), status: WatchStatus.watching, progress: 3);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await swapAniList(svc, sameValue: true);
    adapter.holdAniList!.complete();
    await expectLater(write, throwsA(anything),
        reason: 'stale write must fail closed, not land cross-session');
    expect(
        adapter.requests.where((r) =>
            '${(r.data as Map?)?['query'] ?? ''}'
                .contains('SaveMediaListEntry')),
        isEmpty,
        reason: 'no mutation may be sent for the old session');
    svc.dispose();
  });

  test('S63 Simkl updateEntry same-value swap between steps stops writes',
      () async {
    adapter.holdSimklPost = Completer<void>();
    final svc = SimklService(dio);
    await svc.importSession(
        {'accessToken': 'old-token', 'viewerName': 'Old Simkl'});
    final write = svc.updateEntry(
        malId: MalId(21), status: WatchStatus.watching, score: 8);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await svc.disconnect();
    await svc.importSession(
        {'accessToken': 'old-token', 'viewerName': 'Old Simkl'});
    adapter.holdSimklPost!.complete();
    await expectLater(write, throwsA(anything),
        reason: 'later steps must fail closed after a same-value swap');
    expect(
        adapter.requests
            .where((r) => r.uri.path.contains('/sync/ratings')),
        isEmpty,
        reason: 'score step must not run for the old session');
    svc.dispose();
  });

  test('S63 Simkl cache hygiene invalidate on connect and token rollback',
      () {
    // Defence in depth (review62 jarum63 #3): the session-keyed
    // cache already cannot hit cross-session, but the old
    // library must not sit in memory past a connect attempt or
    // a stored-token rollback either.
    final src =
        File('lib/core/tracker/simkl_service.dart').readAsStringSync();
    final connectOnce =
        src.substring(src.indexOf('Future<bool> _connectOnce()'));
    expect(
        connectOnce.substring(0, 400).contains('invalidateListCache()'),
        isTrue,
        reason: 'connect must invalidate the cached library up front');
    final rollback =
        src.substring(src.indexOf('Future<void> _rollbackStoredToken'));
    expect(rollback.substring(0, 600).contains('invalidateListCache()'),
        isTrue,
        reason: 'token rollback must invalidate the cached library');
  });
}
