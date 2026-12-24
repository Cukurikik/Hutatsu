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

/// S70 (jarum70 review silang69 RB6->RB1 #1): a corrupt held
/// row (wrong types in the box) threw a cast inside
/// promotion, and flushPending has no catch — one corrupt
/// row poisoned every flush, main queue included. Corrupt
/// held rows must be discarded named+counted, valid held
/// rows must still flush for their owner.
class _Adapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];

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
        body = {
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
    dir = await Directory.systemTemp.createTemp('jarum70_s70');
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

  test('S70 corrupt held rows discarded counted, valid row flushes',
      () async {
    final svc = await seedAni();
    await box().put('pendingHeldByOwner', {
      '1': [
        {'malId': 'x', 'title': null, 'episode': 5, 'kind': 'anime', 'novel': false},
        {'malId': 23, 'title': null, 'episode': '3', 'kind': 'anime', 'novel': false},
        {'malId': 24, 'title': null, 'episode': null, 'kind': 'anime', 'novel': false},
        'junk-row',
        {'malId': 22, 'title': null, 'episode': 5, 'kind': 'anime', 'novel': false},
      ],
    });
    await svc.flushPending();
    expect(adapter.aniSaves(), 1,
        reason: 'valid held row must flush despite corrupt siblings');
    expect(box().get('pendingHeldByOwner'), isNull,
        reason: 'held queue cleared after promotion');
    expect(box().get('pendingHeldCorruptDiscardedCount'), 4,
        reason: 'corrupt rows discarded named and counted, never silent');
    expect(AniListStore().pendingScrobbles, isEmpty);
    svc.dispose();
  });

  test('S70 all-corrupt held queue does not poison main flush', () async {
    final svc = await seedAni();
    await box().put('pendingHeldByOwner', {
      '1': [
        {'malId': 25, 'title': 42, 'episode': 2, 'kind': 'anime', 'novel': 'yes'},
      ],
      '2': 'not-a-list',
    });
    await AniListStore()
        .queueScrobble(malId: MalId(21), episode: 3, kind: MediaKind.anime);
    await box().put('pendingOwnerViewerId', 1);
    await svc.flushPending();
    expect(adapter.aniSaves(), 1,
        reason: 'main queue must flush even with corrupt held rows');
    expect(box().get('pendingHeldCorruptDiscardedCount'), 2,
        reason: 'corrupt row + non-list owner entry counted');
    svc.dispose();
  });

  test('S70 pin: valid held row of another viewer untouched', () async {
    final svc = await seedAni();
    await box().put('pendingHeldByOwner', {
      '2': [
        {'malId': 22, 'title': null, 'episode': 5, 'kind': 'anime', 'novel': false},
      ],
    });
    await svc.flushPending();
    expect(adapter.aniSaves(), 0,
        reason: 'held row belongs to viewer 2, not viewer 1');
    final held = box().get('pendingHeldByOwner') as Map;
    expect((held['2'] as List), hasLength(1));
    expect(box().get('pendingHeldCorruptDiscardedCount'), isNull);
    svc.dispose();
  });
}
