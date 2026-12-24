import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/anilist/anilist_service.dart';
import 'package:hutatsu/core/anilist/anilist_store.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// S69 (jarum69 review silang68 RB6->RB1 #1): a failed
/// scrobble while the main pending queue is owned by another
/// account was not queued at all (S67 fail-closed) — lost if
/// no later scrobble ever retries it. The row must be held
/// per-owner, flush only for its own owner once the main
/// queue is free, and never flush onto another account.
class _Adapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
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
        body = failAniSave
            ? {'data': <String, dynamic>{}}
            : {
                'data': {
                  'SaveMediaListEntry': {'id': 99},
                },
              };
      } else if (q.contains('Viewer')) {
        body = {
          'data': {
            'Viewer': {
              'id': 1,
              'name': 'Ani',
              'avatar': {'medium': null, 'large': null},
              'options': {'titleLanguage': 'ENGLISH'},
            },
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
    dir = await Directory.systemTemp.createTemp('jarum69_s69');
    Hive.init(dir.path);
    await AniListStore.init();
    adapter = _Adapter();
    dio = Dio()..httpClientAdapter = adapter;
  });

  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Future<AniListService> seedAni() async {
    final store = AniListStore();
    await store.saveSession(token: 'old-token', expiresAt: 0);
    await store.saveViewer(id: EntityNumericId(1), name: 'Old Ani');
    return AniListService(dio);
  }

  Box box() => Hive.box(AniListStore.boxName);

  List<Map<String, dynamic>> heldRows(int owner) {
    final held = box().get('pendingHeldByOwner');
    if (held is! Map) return const [];
    final rows = held['$owner'];
    if (rows is! List) return const [];
    return rows
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  /// Main queue holds one row stamped for viewer 2 while
  /// viewer 1 is the active account.
  Future<void> seedForeignMainQueue() async {
    await AniListStore()
        .queueScrobble(malId: MalId(21), episode: 3, kind: MediaKind.anime);
    await box().put('pendingOwnerViewerId', 2);
  }

  test('S69 failed scrobble is held per-owner, main queue untouched',
      () async {
    final svc = await seedAni();
    await seedForeignMainQueue();
    adapter.failAniSave = true;
    await svc.scrobble(malId: MalId(22), episode: 5);
    final main = AniListStore().pendingScrobbles;
    expect(main, hasLength(1),
        reason: 'foreign main queue must not be mixed into');
    expect(main.single['malId'], 21);
    expect(box().get('pendingOwnerViewerId'), 2,
        reason: 'foreign stamp must not be restamped');
    final held = heldRows(1);
    expect(held, hasLength(1),
        reason: 'failed row must be held for its owner, not lost');
    expect(held.single['malId'], 22);
    expect(held.single['episode'], 5);
    svc.dispose();
  });

  test('S69 held row flushes for its owner once main queue is free',
      () async {
    final svc = await seedAni();
    await seedForeignMainQueue();
    adapter.failAniSave = true;
    await svc.scrobble(malId: MalId(22), episode: 5);
    expect(heldRows(1), hasLength(1));
    // Foreign owner flushed elsewhere: main queue + stamp gone.
    await AniListStore().removePending(malId: MalId(21));
    await box().delete('pendingOwnerViewerId');
    adapter.failAniSave = false;
    final before = adapter.aniSaves();
    await svc.flushPending();
    expect(adapter.aniSaves(), before + 1,
        reason: 'held row must flush for its own owner');
    expect(heldRows(1), isEmpty);
    expect(AniListStore().pendingScrobbles, isEmpty);
    svc.dispose();
  });

  test('S69 held row never flushes onto another viewer', () async {
    final svc = await seedAni();
    await box().put('pendingHeldByOwner', {
      '1': [
        {
          'malId': 22,
          'title': null,
          'episode': 5,
          'kind': 'anime',
          'novel': false,
        },
      ],
    });
    await AniListStore()
        .saveViewer(id: EntityNumericId(2), name: 'Other Ani');
    await svc.flushPending();
    expect(adapter.aniSaves(), 0,
        reason: 'held row belongs to viewer 1, not viewer 2');
    expect(heldRows(1), hasLength(1),
        reason: 'held row stays queued for its owner');
    svc.dispose();
  });

  test('S69 held dedupe keeps the newest episode only', () async {
    final svc = await seedAni();
    await seedForeignMainQueue();
    adapter.failAniSave = true;
    await svc.scrobble(malId: MalId(22), episode: 5);
    await svc.scrobble(malId: MalId(22), episode: 3);
    await svc.scrobble(malId: MalId(22), episode: 6);
    final held = heldRows(1);
    expect(held, hasLength(1));
    expect(held.single['episode'], 6,
        reason: 'newest episode wins, older never downgrades');
    svc.dispose();
  });

  test('S69 held queue cap drops oldest, counted named', () async {
    final svc = await seedAni();
    await seedForeignMainQueue();
    await box().put('pendingHeldByOwner', {
      '1': [
        for (var i = 0; i < 200; i++)
          {
            'malId': 1000 + i,
            'title': null,
            'episode': 1,
            'kind': 'anime',
            'novel': false,
          },
      ],
    });
    adapter.failAniSave = true;
    await svc.scrobble(malId: MalId(22), episode: 5);
    final held = heldRows(1);
    expect(held, hasLength(200), reason: 'held queue is capped per owner');
    expect(held.any((r) => r['malId'] == 22), isTrue,
        reason: 'newest row is kept');
    expect(held.any((r) => r['malId'] == 1000), isFalse,
        reason: 'oldest row is dropped first');
    expect(box().get('pendingHeldDroppedCount'), 1,
        reason: 'cap drop is named and counted, never silent');
    svc.dispose();
  });
}
