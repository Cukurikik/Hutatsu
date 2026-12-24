import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/anilist/anilist_service.dart';
import 'package:hutatsu/core/anilist/anilist_store.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/zmode/metadata_provider_prefs.dart';

/// S68 (jarum68 review silang67 RB6->RB1):
/// 1. Pin _key() BetaSeries sinkron: situs _key( persis
///    allowlist bernama, nol situs baru di alur async.
/// 2. Beta writer publik markEpisodeWatched/markMovieWatched
///    generasi required; setStatus terikat interface Tracker
///    dipin kontrak capture-di-pintu sebelum await pertama.
/// 3. Antrean AniList legacy tanpa stamp: adopsi buta ke
///    viewer aktif mengulang bug stamp dalam bentuk migrasi
///    (baris tak membawa bukti pemilik) — buang bernama.
/// 4. _seedTitleLanguageOnce guard generasi+token test
///    runtime: swap tengah viewer-read tak men-seed bahasa
///    akun lama, seeding tak ditandai selesai.
class _Adapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  bool failAniSave = false;
  Completer<void>? holdViewer;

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
        body = failAniSave
            ? {'data': <String, dynamic>{}}
            : {
                'data': {
                  'SaveMediaListEntry': {'id': 99},
                },
              };
      } else if (q.contains('Viewer')) {
        if (holdViewer != null) await holdViewer!.future;
        final auth = '${options.headers['Authorization'] ?? ''}';
        body = {
          'data': {
            'Viewer': {
              'id': auth.contains('new-token') ? 2 : 1,
              'name': 'Ani',
              'avatar': {'medium': null, 'large': null},
              'options': {
                'titleLanguage':
                    auth.contains('new-token') ? 'NATIVE' : 'ENGLISH',
              },
            },
          },
        };
      } else if (q.contains('MediaListCollection')) {
        body = {
          'data': {
            'MediaListCollection': {'lists': <dynamic>[]},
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late _Adapter adapter;
  late Dio dio;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum68_s68');
    Hive.init(dir.path);
    await AniListStore.init();
    adapter = _Adapter();
    dio = Dio()..httpClientAdapter = adapter;
  });

  tearDown(() async {
    if (sl.isRegistered<MetadataProviderPrefs>()) {
      await sl.unregister<MetadataProviderPrefs>();
    }
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Future<AniListService> seedAni() async {
    final store = AniListStore();
    await store.saveSession(token: 'old-token', expiresAt: 0);
    await store.saveViewer(id: EntityNumericId(1), name: 'Old Ani');
    return AniListService(dio);
  }

  test('S68 legacy unstamped queue is discarded named, never flushed',
      () async {
    final svc = await seedAni();
    await AniListStore()
        .queueScrobble(malId: MalId(21), episode: 3, kind: MediaKind.anime);
    // No pendingOwnerViewerId stamp: pre-S66 legacy row whose
    // owner cannot be proven from the row itself.
    await svc.flushPending();
    expect(adapter.aniSaves(), 0,
        reason: 'legacy row must not flush onto the active viewer');
    expect(AniListStore().pendingScrobbles, isEmpty,
        reason: 'legacy row is discarded, not adopted');
    expect(
        Hive.box(AniListStore.boxName).get('pendingLegacyDiscardedCount'), 1,
        reason: 'discard is named and counted, never silent');
    expect(Hive.box(AniListStore.boxName).get('pendingOwnerViewerId'),
        isNull);
    svc.dispose();
  });

  test('S68 failed scrobble does not adopt legacy rows by queueing',
      () async {
    final svc = await seedAni();
    await AniListStore()
        .queueScrobble(malId: MalId(21), episode: 3, kind: MediaKind.anime);
    adapter.failAniSave = true;
    await svc.scrobble(malId: MalId(22), episode: 5);
    final rows = AniListStore().pendingScrobbles;
    expect(rows, hasLength(1),
        reason: 'only the new stamped row may sit in the queue');
    expect(rows.single['malId'], 22);
    expect(Hive.box(AniListStore.boxName).get('pendingOwnerViewerId'), 1);
    expect(
        Hive.box(AniListStore.boxName).get('pendingLegacyDiscardedCount'), 1);
    svc.dispose();
  });

  test('S68 pin: Beta _key sites are the named synchronous allowlist',
      () async {
    final src =
        await File('lib/core/tracker/betaseries_service.dart')
            .readAsString();
    final sites = RegExp(r"_key\(([^)]*)\)")
        .allMatches(src)
        .map((m) => m.group(1)!.trim())
        .where((a) => a.isNotEmpty && a != 'String name')
        .toList();
    expect(sites, [
      "'accessToken'", // _token getter, synchronous
      "'viewerName'", // viewerName getter, synchronous
      "'viewerAvatar'", // viewerAvatar getter, synchronous
      "'autoSync'", // autoSync getter, synchronous
      "'autoSync'", // autoSync setter, synchronous
      "'connectStartedAt'", // _connectInFlight getter, synchronous
      r"'show:${_normTitle(title", // cache key captured sync
      r"'movie:${_normTitle(title", // cache key captured sync
      'k', // exportSession str(), synchronous
    ],
        reason:
            'a new _key() site must be reviewed: async flows thread '
            '_scopedKey(scope, ...) captured at entry (S67)');
  });

  test('S68 Beta public writers require generation, setStatus door pin',
      () async {
    final src =
        await File('lib/core/tracker/betaseries_service.dart')
            .readAsString();
    for (final name in ['markEpisodeWatched', 'markMovieWatched']) {
      final start = src.indexOf('Future<bool> $name');
      expect(start, greaterThanOrEqualTo(0), reason: name);
      final sig = src.substring(start, src.indexOf(') async', start));
      expect(sig, contains('required int generation'),
          reason: '$name caller must capture generation explicitly');
    }
    // setStatus overrides the Tracker interface (hub calls it
    // without a generation), so required is impossible here;
    // pin the capture-at-door contract instead: the stale
    // check + capture run before the first await.
    final start = src.indexOf('Future<void> setStatus');
    final body = src.substring(start, src.indexOf('await _resolve', start));
    expect(body, contains('generation ??= _loginGeneration'));
    expect(body, contains('generation != _loginGeneration'));
  });

  test('S68 seed title-language guard: swap mid-viewer-read seeds nothing',
      () async {
    final prefs = await MetadataProviderPrefs.open();
    sl.registerSingleton<MetadataProviderPrefs>(prefs);
    final svc = await seedAni();
    adapter.holdViewer = Completer<void>();
    final first = svc.fetchList();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await svc.importSession({
      'accessToken': 'new-token',
      'expiresAt': 0,
      'viewerId': 2,
      'viewerName': 'New Ani',
    });
    adapter.holdViewer!.complete();
    adapter.holdViewer = null;
    await first;
    expect(prefs.titleLanguageChosen, isFalse,
        reason: 'old account language must not seed after a swap');
    // Seeding was not marked done: the next load seeds from
    // the NEW account (NATIVE), proving the guard retries.
    await svc.fetchList();
    expect(prefs.titleLanguage, TitleLanguage.native);
    svc.dispose();
  });
}
