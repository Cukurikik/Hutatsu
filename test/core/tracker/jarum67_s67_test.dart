import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/anilist/anilist_service.dart';
import 'package:hutatsu/core/anilist/anilist_store.dart';
import 'package:hutatsu/core/tracker/betaseries_service.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// S67 (ABA epoch produksi + sisa S66): BetaSeries scope is
/// computed live from scopeKey() on a singleton — a profile
/// switch mid-await bumps no generation and _key() is
/// recomputed at put time, so profile A's token/viewer could
/// land in profile B's scope. AniList queue-owner stamp was
/// overwritten by the next account's failed scrobble, mixing
/// queues; concurrent flushPending double-sent rows;
/// setCustomLists reported stale success after a swap.
class _Adapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  Completer<void>? holdSave;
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
    Object body = {'ok': true};
    if (options.uri.host.contains('anilist')) {
      final q = '${(options.data as Map?)?['query'] ?? ''}';
      if (q.contains('SaveMediaListEntry')) {
        if (holdSave != null) await holdSave!.future;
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
    }
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  int aniSaves() => requests
      .where((r) =>
          '${(r.data as Map?)?['query'] ?? ''}'
              .contains('SaveMediaListEntry'))
      .length;
}

String _prefix(String scope) =>
    's:${sha256.convert(utf8.encode(scope)).toString().substring(0, 32)}:';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late _Adapter adapter;
  late Dio dio;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum67_s67');
    Hive.init(dir.path);
    await BetaSeriesService.init();
    await AniListStore.init();
    adapter = _Adapter();
    dio = Dio()..httpClientAdapter = adapter;
  });

  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  BetaSeriesService beta(String Function() scope,
          {Future<String?> Function(String)? exchange}) =>
      BetaSeriesService(
        dio,
        apiKey: 'test-key',
        identityLoaded: () => true,
        isKids: () => false,
        incognito: () => false,
        scopeKey: scope,
        exchangeCode: exchange ?? (code) async => 'token-for-$code',
        listenForLinks: false,
      );

  test('S67 Beta profile switch during exchange plants no token in B',
      () async {
    var scope = 'account-a|profile-1';
    final exchangeHold = Completer<String?>();
    final svc = beta(() => scope, exchange: (_) => exchangeHold.future);
    await svc.importSession(
        {'accessToken': 'token-a', 'viewerName': 'Viewer A'});
    scope = 'account-a|profile-2';
    await svc.importSession(
        {'accessToken': 'token-b', 'viewerName': 'Viewer B'});
    scope = 'account-a|profile-1';
    final box = Hive.box(BetaSeriesService.boxName);
    final a = _prefix('account-a|profile-1');
    final b = _prefix('account-a|profile-2');
    await box.put('${a}connectState', 'state-nonce-1234567890');
    await box.put('${a}connectStartedAt',
        DateTime.now().millisecondsSinceEpoch);
    final callback = svc.handleCallback(Uri.parse(
        'hutatsu://auth/betaseries?code=abc&state=state-nonce-1234567890'));
    await Future<void>.delayed(const Duration(milliseconds: 80));
    scope = 'account-a|profile-2'; // profile switch mid-exchange
    exchangeHold.complete('token-a-new');
    expect(await callback, isFalse,
        reason: 'connect for profile A must not complete under B');
    expect(box.get('${b}accessToken'), 'token-b',
        reason: 'profile A token must not land in profile B scope');
    expect(box.get('${b}viewerName'), 'Viewer B');
    svc.dispose();
  });

  test('S67 Beta profile switch during import writes nothing to B',
      () async {
    var scope = 'account-a|profile-1';
    final svc = beta(() => scope);
    await svc.importSession(
        {'accessToken': 'token-a', 'viewerName': 'Viewer A'});
    scope = 'account-a|profile-2';
    await svc.importSession(
        {'accessToken': 'token-b', 'viewerName': 'Viewer B'});
    scope = 'account-a|profile-1';
    final importing = svc.importSession(
        {'accessToken': 'token-a2', 'viewerName': 'Viewer A2'});
    scope = 'account-a|profile-2'; // switch while puts are in flight
    await importing;
    final box = Hive.box(BetaSeriesService.boxName);
    final b = _prefix('account-a|profile-2');
    expect(box.get('${b}accessToken'), 'token-b');
    expect(box.get('${b}viewerName'), 'Viewer B',
        reason: 'import for profile A must not write into B scope');
    svc.dispose();
  });

  Future<AniListService> seedAni() async {
    final store = AniListStore();
    await store.saveSession(token: 'old-token', expiresAt: 0);
    await store.saveViewer(id: EntityNumericId(1), name: 'Old Ani');
    return AniListService(dio);
  }

  test('S67 AniList failed scrobble never restamps another owner queue',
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
    adapter.failAniSave = true;
    await svc.scrobble(malId: MalId(22), episode: 5);
    expect(Hive.box(AniListStore.boxName).get('pendingOwnerViewerId'), 1,
        reason: 'new account must not adopt the old queue by restamping');
    expect(AniListStore().pendingScrobbles, hasLength(1),
        reason: 'new account row must not mix into the old queue');
    svc.dispose();
  });

  test('S67 AniList concurrent flushPending sends each row once',
      () async {
    final svc = await seedAni();
    await AniListStore()
        .queueScrobble(malId: MalId(21), episode: 3, kind: MediaKind.anime);
    await Hive.box(AniListStore.boxName).put('pendingOwnerViewerId', 1);
    adapter.holdSave = Completer<void>();
    final f1 = svc.flushPending();
    final f2 = svc.flushPending();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    adapter.holdSave!.complete();
    await Future.wait([f1, f2]);
    expect(adapter.aniSaves(), 1,
        reason: 'two concurrent flushes must not double-send a row');
    expect(AniListStore().pendingScrobbles, isEmpty);
    svc.dispose();
  });

  test('S67 AniList setCustomLists swap mid-mutation reports no success',
      () async {
    final svc = await seedAni();
    adapter.holdSave = Completer<void>();
    final write = svc.setCustomLists(
        pinnedId: EntityId('7'), names: const ['Favorites']);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await svc.importSession({
      'accessToken': 'old-token',
      'expiresAt': 0,
      'viewerId': 1,
      'viewerName': 'Old Ani',
    });
    adapter.holdSave!.complete();
    expect(await write, isFalse,
        reason: 'stale session success must not be reported as current');
    svc.dispose();
  });

  test('S67 pin: AniList same-owner failed scrobble still queues+stamps',
      () async {
    final svc = await seedAni();
    adapter.failAniSave = true;
    await svc.scrobble(malId: MalId(21), episode: 3);
    expect(AniListStore().pendingScrobbles, hasLength(1));
    expect(Hive.box(AniListStore.boxName).get('pendingOwnerViewerId'), 1);
    svc.dispose();
  });
}
