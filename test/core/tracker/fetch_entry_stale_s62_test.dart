import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/anilist/anilist_service.dart';
import 'package:hutatsu/core/anilist/anilist_store.dart';
import 'package:hutatsu/core/tracker/mal_service.dart';
import 'package:hutatsu/core/tracker/simkl_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// S62 (review61 jarum62): fetchEntry MAL/AniList/Simkl had the
/// same stale-mid-fetch gap Beta/MangaBaka closed in S61 — MAL
/// captured a token with no recheck after the response, AniList
/// captured nothing (token read lazily at request time), Simkl
/// went through fetchList with no capture/recheck and a 5-minute
/// list cache that disconnect/importSession never invalidated,
/// so the old account's library could be served to the new
/// account with no request at all. The guard is generation +
/// token value: a same-value swap (disconnect + re-import of the
/// identical token) still fails closed because disconnect/import
/// bump the login generation.
class _Adapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  Completer<void>? holdMalEntry;
  Completer<void>? holdAniList;
  Completer<void>? holdSimklList;
  String simklTitle = 'Old Show';
  int simklListFetches = 0;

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
    if (options.uri.host.contains('myanimelist') &&
        path.contains('/anime/')) {
      if (holdMalEntry != null) await holdMalEntry!.future;
      body = {
        'id': 21,
        'title': 'Old MAL Title',
        'num_episodes': 1000,
        'my_list_status': {'status': 'watching', 'score': 8},
      };
    } else if (options.uri.host.contains('anilist')) {
      if (holdAniList != null) await holdAniList!.future;
      body = {
        'data': {
          'Media': {
            'title': {'romaji': 'Old Ani Title'},
            'episodes': 12,
            'mediaListEntry': {'status': 'CURRENT', 'progress': 3},
          },
        },
      };
    } else if (path.contains('/sync/all-items')) {
      simklListFetches++;
      if (holdSimklList != null) await holdSimklList!.future;
      body = {
        'anime': [
          {
            'status': 'watching',
            'show': {
              'title': simklTitle,
              'ids': {'simkl': 5, 'mal': 21},
            },
          },
        ],
        'shows': <dynamic>[],
        'movies': <dynamic>[],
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
    dir = await Directory.systemTemp.createTemp('fetch_entry_s62');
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

  test('S62 MAL fetchEntry swap mid-flight returns no old entry',
      () async {
    adapter.holdMalEntry = Completer<void>();
    final svc = await seedMal();
    final fetch = svc.fetchEntry(pinnedId: EntityId('21'));
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await svc.importSession({
      'accessToken': 'new-token',
      'refreshToken': 'new-refresh',
      'expiresAt': DateTime.now().millisecondsSinceEpoch + 3600000,
      'viewerName': 'New MAL',
    });
    adapter.holdMalEntry!.complete();
    expect(await fetch, isNull,
        reason: 'old account entry must not render under the new owner');
    svc.dispose();
  });

  test('S62 MAL fetchEntry same-value swap returns no old entry',
      () async {
    // Disconnect + re-import of the IDENTICAL token: value-only
    // guards pass, the generation marker must fail closed.
    adapter.holdMalEntry = Completer<void>();
    final svc = await seedMal();
    final fetch = svc.fetchEntry(pinnedId: EntityId('21'));
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await svc.disconnect();
    await svc.importSession({
      'accessToken': 'old-token',
      'refreshToken': 'old-refresh',
      'expiresAt': DateTime.now().millisecondsSinceEpoch + 3600000,
      'viewerName': 'Old MAL',
    });
    adapter.holdMalEntry!.complete();
    expect(await fetch, isNull,
        reason: 'same-value re-login mid-flight must fail closed');
    svc.dispose();
  });

  Future<AniListService> seedAniList() async {
    final store = AniListStore();
    await store.saveSession(token: 'old-token', expiresAt: 0);
    await store.saveViewer(id: EntityNumericId(1), name: 'Old Ani');
    return AniListService(dio);
  }

  test('S62 AniList fetchEntry swap mid-flight returns no old entry',
      () async {
    adapter.holdAniList = Completer<void>();
    final svc = await seedAniList();
    final fetch = svc.fetchEntry(pinnedId: EntityId('7'));
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await svc.importSession({
      'accessToken': 'new-token',
      'expiresAt': 0,
      'viewerId': 2,
      'viewerName': 'New Ani',
    });
    adapter.holdAniList!.complete();
    expect(await fetch, isNull,
        reason: 'old account entry must not render under the new owner');
    svc.dispose();
  });

  test('S62 AniList fetchEntry same-value swap returns no old entry',
      () async {
    adapter.holdAniList = Completer<void>();
    final svc = await seedAniList();
    final fetch = svc.fetchEntry(pinnedId: EntityId('7'));
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await svc.disconnect();
    await svc.importSession({
      'accessToken': 'old-token',
      'expiresAt': 0,
      'viewerId': 1,
      'viewerName': 'Old Ani',
    });
    adapter.holdAniList!.complete();
    expect(await fetch, isNull,
        reason: 'same-value re-login mid-flight must fail closed');
    svc.dispose();
  });

  Future<SimklService> seedSimkl() async {
    final svc = SimklService(dio);
    await svc.importSession(
        {'accessToken': 'old-token', 'viewerName': 'Old Simkl'});
    return svc;
  }

  test('S62 Simkl fetchEntry swap mid-flight returns no old entry',
      () async {
    adapter.holdSimklList = Completer<void>();
    final svc = await seedSimkl();
    final fetch = svc.fetchEntry(malId: MalId(21));
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await svc.importSession(
        {'accessToken': 'new-token', 'viewerName': 'New Simkl'});
    adapter.holdSimklList!.complete();
    expect(await fetch, isNull,
        reason: 'old account entry must not render under the new owner');
    svc.dispose();
  });

  test('S62 Simkl list cache not served after importSession swap',
      () async {
    final svc = await seedSimkl();
    final first = await svc.fetchList();
    expect(first.single.item.title, 'Old Show');
    expect(adapter.simklListFetches, 1);
    // Same account again: cache hit, no new request (TTL purpose).
    await svc.fetchList();
    expect(adapter.simklListFetches, 1);
    // Account swap: the old library must not be served from the
    // 5-minute cache; a fresh fetch under the new token happens.
    adapter.simklTitle = 'New Show';
    await svc.importSession(
        {'accessToken': 'new-token', 'viewerName': 'New Simkl'});
    final second = await svc.fetchList();
    expect(adapter.simklListFetches, 2,
        reason: 'cache must be invalidated/keyed per account');
    expect(second.single.item.title, 'New Show');
    svc.dispose();
  });

  test('S62 Simkl list cache not served after disconnect+reimport',
      () async {
    final svc = await seedSimkl();
    await svc.fetchList();
    expect(adapter.simklListFetches, 1);
    adapter.simklTitle = 'New Show';
    await svc.disconnect();
    await svc.importSession(
        {'accessToken': 'new-token', 'viewerName': 'New Simkl'});
    final second = await svc.fetchList();
    expect(adapter.simklListFetches, 2,
        reason: 'disconnect must invalidate the cached library');
    expect(second.single.item.title, 'New Show');
    svc.dispose();
  });

  test('S62 Simkl fetchEntry same-value swap returns no old entry',
      () async {
    // Disconnect + re-import of the identical token while the
    // library fetch is held must still fail closed (generation).
    final svc = await seedSimkl();
    adapter.holdSimklList = Completer<void>();
    final fetch = svc.fetchEntry(malId: MalId(21));
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await svc.disconnect();
    await svc.importSession(
        {'accessToken': 'old-token', 'viewerName': 'Old Simkl'});
    adapter.holdSimklList!.complete();
    expect(await fetch, isNull,
        reason: 'same-value re-login mid-flight must fail closed');
    svc.dispose();
  });
}
