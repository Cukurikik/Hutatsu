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
import 'package:hutatsu/core/tracker/betaseries_service.dart';
import 'package:hutatsu/core/tracker/mal_service.dart';
import 'package:hutatsu/core/tracker/mangabaka_service.dart';
import 'package:hutatsu/core/tracker/simkl_service.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// S64 (review63 jarum64): Beta writer internals
/// (markWatching/scrobble/setStatus/markEpisodeWatched) captured
/// the token by value only, so a same-value re-login mid-step
/// passed every internal check and the write landed under the
/// new session; AniList custom-list read-write crossed awaits
/// in _api with no marker; searchEntries on all five trackers
/// had no marker; MAL's local _setScrobbled sat outside the
/// generation guard. Guard: generation threaded through
/// Beta _get/_post/_delete, stillCurrent into AniList _api
/// custom lists, capture+recheck on searchEntries, generation
/// check inside _setScrobbled. Fail closed everywhere.
class _Adapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  Completer<void>? holdBetaSearch;
  Completer<void>? holdBetaEpisodes;
  Completer<void>? holdAniList;
  Completer<void>? holdMal;
  Completer<void>? holdSimklSearch;
  Completer<void>? holdMangaSearch;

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
    final Object body;
    if (options.uri.host.contains('betaseries')) {
      if (path.endsWith('/shows/search')) {
        if (holdBetaSearch != null) await holdBetaSearch!.future;
        body = {
          'shows': [
            {'id': 42, 'title': 'Some Show'},
          ],
        };
      } else if (path.endsWith('/shows/episodes')) {
        if (holdBetaEpisodes != null) await holdBetaEpisodes!.future;
        body = {
          'episodes': [
            {'id': 1234, 'season': 1, 'episode': 3},
          ],
        };
      } else {
        body = {'ok': true};
      }
    } else if (options.uri.host.contains('anilist')) {
      if (holdAniList != null) await holdAniList!.future;
      final q = '${(options.data as Map?)?['query'] ?? ''}';
      if (q.contains('customLists') && q.contains('Viewer')) {
        body = {
          'data': {
            'Viewer': {
              'mediaListOptions': {
                'animeList': {
                  'customLists': ['Old List'],
                },
              },
            },
          },
        };
      } else if (q.contains('UpdateUser')) {
        body = {
          'data': {
            'UpdateUser': {'id': 1},
          },
        };
      } else if (q.contains('Viewer')) {
        body = {
          'data': {
            'Viewer': {'id': 1},
          },
        };
      } else {
        body = {
          'data': {
            'Page': {
              'media': [
                {
                  'id': 7,
                  'title': {'romaji': 'Old Ani Title'},
                  'episodes': 12,
                },
              ],
            },
          },
        };
      }
    } else if (options.uri.host.contains('myanimelist')) {
      if (holdMal != null) await holdMal!.future;
      if (path.contains('anime') && options.method == 'GET' &&
          options.uri.queryParameters.containsKey('q')) {
        body = {
          'data': [
            {
              'node': {'id': 21, 'title': 'Old MAL Title'},
            },
          ],
        };
      } else if (options.method == 'GET') {
        body = {'id': 21, 'title': 'Old MAL Title', 'num_episodes': 12};
      } else {
        body = {'ok': true};
      }
    } else if (path.contains('/search/')) {
      if (holdSimklSearch != null) await holdSimklSearch!.future;
      body = [
        {
          'title': 'Old Simkl Title',
          'ids': {'simkl_id': 55},
        },
      ];
    } else if (path.endsWith('/series/search')) {
      if (holdMangaSearch != null) await holdMangaSearch!.future;
      body = {
        'data': [
          {'id': 725, 'title': 'One Punch Man'},
        ],
      };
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
    dir = await Directory.systemTemp.createTemp('jarum64_s64');
    Hive.init(dir.path);
    await BetaSeriesService.init();
    await MalService.init();
    await SimklService.init();
    await MangaBakaService.init();
    await AniListStore.init();
    adapter = _Adapter();
    dio = Dio()..httpClientAdapter = adapter;
  });

  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  BetaSeriesService makeBeta() => BetaSeriesService(
        dio,
        apiKey: 'test-key',
        identityLoaded: () => true,
        isKids: () => false,
        incognito: () => false,
        scopeKey: () => 'account-a|profile-1',
        exchangeCode: (code) async => 'token-for-$code',
        listenForLinks: false,
      );

  Future<void> seedBeta(BetaSeriesService svc) => svc.importSession({
        'accessToken': 'seed-token',
        'viewerName': 'viewer7',
        'viewerAvatar': null,
      });

  Future<void> swapBetaSameValue(BetaSeriesService svc) async {
    await svc.disconnect();
    await seedBeta(svc);
  }

  test('S64 Beta markWatching same-value swap during resolve writes nothing',
      () async {
    adapter.holdBetaSearch = Completer<void>();
    final svc = makeBeta();
    await seedBeta(svc);
    final write = svc.markWatching(title: 'Some Show', kind: MediaKind.tv);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await swapBetaSameValue(svc);
    adapter.holdBetaSearch!.complete();
    await expectLater(write, throwsA(anything),
        reason: 'stale writer must fail closed, not land cross-session');
    expect(
        adapter.requests.where((r) =>
            r.method == 'POST' && r.uri.path.endsWith('/shows/show')),
        isEmpty,
        reason: 'no write may be sent for the old session');
    svc.dispose();
  });

  test('S64 Beta scrobble same-value swap during episodes read writes nothing',
      () async {
    adapter.holdBetaEpisodes = Completer<void>();
    final svc = makeBeta();
    await seedBeta(svc);
    final write = svc.scrobble(
        title: 'Some Show', episode: 3, season: 1, seasonEpisode: 3,
        kind: MediaKind.tv);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await swapBetaSameValue(svc);
    adapter.holdBetaEpisodes!.complete();
    await expectLater(write, throwsA(anything),
        reason: 'stale scrobble must fail closed');
    expect(
        adapter.requests.where((r) => r.uri.path.endsWith('/episodes/watched')),
        isEmpty,
        reason: 'episode write must not run for the old session');
    svc.dispose();
  });

  test('S64 Beta setStatus same-value swap during resolve writes nothing',
      () async {
    adapter.holdBetaSearch = Completer<void>();
    final svc = makeBeta();
    await seedBeta(svc);
    final write = svc.setStatus(
        title: 'Some Show', status: WatchStatus.completed,
        kind: MediaKind.tv);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await swapBetaSameValue(svc);
    adapter.holdBetaSearch!.complete();
    await expectLater(write, throwsA(anything),
        reason: 'stale status write must fail closed');
    expect(
        adapter.requests.where((r) =>
            r.method == 'POST' && r.uri.path.endsWith('/shows/watch')),
        isEmpty,
        reason: 'bulk-watch must not run for the old session');
    svc.dispose();
  });

  test('S64 Beta searchEntries same-value swap returns nothing', () async {
    adapter.holdBetaSearch = Completer<void>();
    final svc = makeBeta();
    await seedBeta(svc);
    final search = svc.searchEntries('Some', kind: MediaKind.tv);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await swapBetaSameValue(svc);
    adapter.holdBetaSearch!.complete();
    expect(await search, isEmpty,
        reason: 'stale search must fail closed');
    svc.dispose();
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

  test('S64 AniList customListNames same-value swap returns nothing',
      () async {
    adapter.holdAniList = Completer<void>();
    final svc = await seedAniList();
    final read = svc.customListNames();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await swapAniListSameValue(svc);
    adapter.holdAniList!.complete();
    expect(await read, isEmpty,
        reason: 'old account list names must not render under new owner');
    svc.dispose();
  });

  test('S64 AniList createCustomList same-value swap during read writes nothing',
      () async {
    adapter.holdAniList = Completer<void>();
    final svc = await seedAniList();
    final write = svc.createCustomList('New List');
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await swapAniListSameValue(svc);
    adapter.holdAniList!.complete();
    expect(await write, isNull,
        reason: 'stale custom-list create must fail closed');
    expect(
        adapter.requests.where((r) =>
            '${(r.data as Map?)?['query'] ?? ''}'.contains('UpdateUser')),
        isEmpty,
        reason: 'whole-array mutation must not run for the old session');
    svc.dispose();
  });

  test('S64 AniList searchEntries same-value swap returns nothing', () async {
    adapter.holdAniList = Completer<void>();
    final svc = await seedAniList();
    final search = svc.searchEntries('Old');
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await swapAniListSameValue(svc);
    adapter.holdAniList!.complete();
    expect(await search, isEmpty, reason: 'stale search must fail closed');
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

  test('S64 MAL searchEntries same-value swap returns nothing', () async {
    adapter.holdMal = Completer<void>();
    final svc = await seedMal();
    final search = svc.searchEntries('Old');
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await swapMalSameValue(svc);
    adapter.holdMal!.complete();
    expect(await search, isEmpty, reason: 'stale search must fail closed');
    svc.dispose();
  });

  test('S64 MAL setStatus completed same-value swap writes no local mark',
      () async {
    adapter.holdMal = Completer<void>();
    final svc = await seedMal();
    final write = svc.setStatus(
        malId: MalId(21), status: WatchStatus.completed);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await swapMalSameValue(svc);
    adapter.holdMal!.complete();
    await expectLater(write, throwsA(anything),
        reason: 'stale status write must fail closed');
    final box = Hive.box(MalService.boxName);
    final marks = box.get('scrobbled');
    expect(marks is Map ? marks['21'] : null, isNull,
        reason: 'local scrobbled mark must not be written cross-session');
    expect(adapter.requests.where((r) => r.method == 'PATCH'), isEmpty,
        reason: 'no PATCH may be sent for the old session');
    svc.dispose();
  });

  test('S64 Simkl searchEntries same-value swap returns nothing', () async {
    adapter.holdSimklSearch = Completer<void>();
    final svc = SimklService(dio);
    await svc.importSession(
        {'accessToken': 'old-token', 'viewerName': 'Old Simkl'});
    final search = svc.searchEntries('Old');
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await svc.disconnect();
    await svc.importSession(
        {'accessToken': 'old-token', 'viewerName': 'Old Simkl'});
    adapter.holdSimklSearch!.complete();
    expect(await search, isEmpty, reason: 'stale search must fail closed');
    svc.dispose();
  });

  test('S64 MangaBaka searchEntries same-value swap returns nothing',
      () async {
    adapter.holdMangaSearch = Completer<void>();
    final svc = MangaBakaService(dio);
    await svc.importSession({
      'accessToken': 'old-token',
      'refreshToken': 'old-refresh',
      'expiresAt': DateTime.now().millisecondsSinceEpoch + 3600000,
      'viewerName': 'Old Manga',
    });
    final search = svc.searchEntries('One');
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await svc.disconnect();
    await svc.importSession({
      'accessToken': 'old-token',
      'refreshToken': 'old-refresh',
      'expiresAt': DateTime.now().millisecondsSinceEpoch + 3600000,
      'viewerName': 'Old Manga',
    });
    adapter.holdMangaSearch!.complete();
    expect(await search, isEmpty, reason: 'stale search must fail closed');
    svc.dispose();
  });
}
