import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/sync/sync_engine.dart';
import 'package:hutatsu/core/sync/sync_lease.dart';
import 'package:hutatsu/core/sync/sync_store.dart';
import 'package:hutatsu/core/sync/sync_types.dart';

import 'fake_sync_server.dart';

SyncGateState _gate({
  String? userId = 'user-1',
  bool token = true,
  bool identity = true,
  bool kids = false,
  bool incognito = false,
  bool guest = false,
}) => SyncGateState(
  userId: userId,
  hasAccessToken: token,
  identityLoaded: identity,
  isKids: kids,
  incognito: incognito,
  isGuest: guest,
);

class _LeaseGate implements SyncLeaseGate {
  bool held = false;
  final List<String> acquired = [];

  @override
  Future<T> withLease<T>(String profileId, Future<T> Function() body) async {
    if (held) {
      throw const SyncException(
        'lease_held',
        retryAfter: Duration(seconds: 5),
      );
    }
    acquired.add(profileId);
    return body();
  }
}

void main() {
  late FakeSyncServer server;
  late MemorySyncStateStore store;
  late SyncGateState gate;
  late List<Duration> sleeps;
  late _LeaseGate leaseGate;
  var idCounter = 0;

  SyncEngine engine({int maxAttempts = 3}) => SyncEngine(
    transport: server,
    store: store,
    gate: () => gate,
    leaseGate: leaseGate,
    mutationIdGenerator: () => 'mut-${++idCounter}',
    sleeper: (d) async => sleeps.add(d),
    random: Random(7),
    maxAttempts: maxAttempts,
  );

  setUp(() {
    server = FakeSyncServer();
    store = MemorySyncStateStore();
    gate = _gate();
    sleeps = [];
    leaseGate = _LeaseGate();
    idCounter = 0;
  });

  test('push chunks at 50 mutations, one per item, in queue order', () async {
    final e = engine();
    for (var i = 0; i < 120; i++) {
      await e.enqueueUpsert(
        collection: 'mylist',
        itemId: 'item-$i',
        payload: {'n': i},
        kickFlush: false,
      );
    }
    final result = await e.syncNow();
    expect(result.clean, isTrue);
    expect(server.pushChunks.map((c) => c.length), [50, 50, 20]);
    expect(e.status.value.pending, 0);
    expect(e.status.value.cursor, 120);
  });

  test('chunk respects the Worker body budget, not just the count', () async {
    final e = engine();
    // ~20 KB each: two fit the 240 KB budget many times over, but
    // 50 of them (1 MB) must never go in one body.
    final big = 'x' * 20000;
    for (var i = 0; i < 30; i++) {
      await e.enqueueUpsert(
        collection: 'history',
        itemId: 'item-$i',
        payload: {'blob': big},
        kickFlush: false,
      );
    }
    await e.syncNow();
    for (final chunk in server.pushChunks) {
      final bytes = chunk.fold<int>(
        0,
        (sum, m) => sum + m.toString().length,
      );
      expect(bytes, lessThan(300 * 1024));
      expect(chunk.length, lessThan(30));
    }
    expect(e.status.value.pending, 0);
  });

  test('offline queue persists and retry resends the identical mutation',
      () async {
    server.failNextPushes = 10;
    final e = engine(maxAttempts: 1);
    await e.enqueueUpsert(
      collection: 'mylist',
      itemId: 'a',
      payload: {'title': 'A'},
      kickFlush: false,
    );
    final failed = await e.syncNow();
    expect(failed.pending, 1);
    expect(failed.errorCode, 'online_required');

    // A fresh engine over the same store (app restart) sees the
    // same queued mutation and retries it byte-for-byte.
    server.failNextPushes = 0;
    final restarted = engine();
    final result = await restarted.syncNow();
    expect(result.clean, isTrue);
    final attempts = [
      for (final chunk in server.pushChunks)
        for (final m in chunk) m,
    ];
    expect(attempts.length, 2);
    expect(attempts[0], attempts[1]);
    expect(server.items['mylist/a']?.version, 1);
  });

  test('unknown outcome (missing result) retries idempotently', () async {
    final e = engine();
    await e.enqueueUpsert(
      collection: 'mylist',
      itemId: 'a',
      payload: {'title': 'A'},
      kickFlush: false,
    );
    server.dropLastResult = true;
    final first = await e.syncNow();
    expect(first.errorCode, 'invalid_response');
    // The pull in the same run confirms the server holds this
    // exact edit, so the queued copy drops instead of replaying.
    expect(first.pending, 0);
    server.dropLastResult = false;
    final second = await e.syncNow();
    expect(second.clean, isTrue);
    // Applied once on the server despite two sends.
    expect(server.items['mylist/a']?.version, 1);
    expect(server.seq, 1);
  });

  test('unattempted edits coalesce; attempted edits queue behind', () async {
    server.failNextPushes = 1;
    final e = engine(maxAttempts: 1);
    await e.enqueueUpsert(
      collection: 'history',
      itemId: 'a',
      payload: {'pos': 1},
      kickFlush: false,
    );
    await e.enqueueUpsert(
      collection: 'history',
      itemId: 'a',
      payload: {'pos': 2},
      kickFlush: false,
    );
    expect(e.status.value.pending, 1);
    // First attempt fails after marking attempted; the next edit
    // must not rewrite the attempted mutation.
    await e.syncNow();
    await e.enqueueUpsert(
      collection: 'history',
      itemId: 'a',
      payload: {'pos': 3},
      kickFlush: false,
    );
    expect(e.status.value.pending, 2);
    final result = await e.syncNow();
    expect(result.clean, isTrue);
    expect(server.items['history/a']?.payload?['pos'], 3);
    expect(server.items['history/a']?.version, 2);
  });

  test('base_version conflict is explicit and preserves both sides',
      () async {
    final e = engine();
    await e.enqueueUpsert(
      collection: 'history',
      itemId: 'a',
      payload: {'pos': 1},
      kickFlush: false,
    );
    await e.syncNow();
    // Another device advances the item; this device edits offline
    // based on the old version.
    server.otherDeviceUpsert('history', 'a', {'pos': 99});
    await e.enqueueUpsert(
      collection: 'history',
      itemId: 'a',
      payload: {'pos': 2},
      kickFlush: false,
    );
    // Pull inside syncNow detects the concurrent edit before push.
    final result = await e.syncNow();
    expect(result.conflicts, 1);
    expect(result.pending, 0);
    final conflicts = await e.conflicts();
    expect(conflicts.single.localPayload?['pos'], 2);
    expect(conflicts.single.serverPayload?['pos'], 99);
    expect(conflicts.single.error, 'base_version_conflict');
    // Server truth was not overwritten; local edit is the
    // effective view so a snapshot pull cannot delete it.
    expect(server.items['history/a']?.payload?['pos'], 99);
    final effective = await e.effectiveItems('history');
    expect(effective.single.payload?['pos'], 2);
    expect(effective.single.conflicted, isTrue);

    // Explicit resolution: keep local, based on the server version.
    await e.resolveConflictKeepLocal('history', 'a');
    expect(await e.conflicts(), isEmpty);
    expect(server.items['history/a']?.payload?['pos'], 2);
    expect(server.items['history/a']?.version, 3);
  });

  test('resolve keep-server drops the conflict, mirror wins', () async {
    final e = engine();
    server.otherDeviceUpsert('mylist', 'a', {'title': 'server'});
    await e.enqueueUpsert(
      collection: 'mylist',
      itemId: 'a',
      payload: {'title': 'local'},
      kickFlush: false,
    );
    await e.syncNow();
    expect((await e.conflicts()).length, 1);
    await e.resolveConflictKeepServer('mylist', 'a');
    expect(await e.conflicts(), isEmpty);
    final effective = await e.effectiveItems('mylist');
    expect(effective.single.payload?['title'], 'server');
  });

  test('editing a conflicted item updates its local side only', () async {
    final e = engine();
    server.otherDeviceUpsert('mylist', 'a', {'title': 'server'});
    await e.enqueueUpsert(
      collection: 'mylist',
      itemId: 'a',
      payload: {'title': 'local-1'},
      kickFlush: false,
    );
    await e.syncNow();
    await e.enqueueUpsert(
      collection: 'mylist',
      itemId: 'a',
      payload: {'title': 'local-2'},
      kickFlush: false,
    );
    final result = await e.syncNow();
    expect(result.pending, 0);
    expect((await e.conflicts()).single.localPayload?['title'], 'local-2');
    expect(server.items['mylist/a']?.payload?['title'], 'server');
  });

  test('tombstone pull deletes the effective item and stays known',
      () async {
    final e = engine();
    await e.enqueueUpsert(
      collection: 'mylist',
      itemId: 'a',
      payload: {'title': 'A'},
      kickFlush: false,
    );
    await e.syncNow();
    server.otherDeviceDelete('mylist', 'a');
    await e.syncNow();
    final effective = await e.effectiveItems('mylist');
    expect(effective.single.deleted, isTrue);
    final mirror = await e.mirrorItems('mylist');
    expect(mirror.single.deleted, isTrue);
    expect(mirror.single.version, 2);
    // A deliberate resurrect bases on the tombstone version.
    await e.enqueueUpsert(
      collection: 'mylist',
      itemId: 'a',
      payload: {'title': 'back'},
      kickFlush: false,
    );
    final result = await e.syncNow();
    expect(result.clean, isTrue);
    expect(server.items['mylist/a']?.version, 3);
  });

  test('pull paginates by server_seq cursor until has_more ends', () async {
    for (var i = 0; i < 250; i++) {
      server.otherDeviceUpsert('history', 'item-$i', {'n': i});
    }
    final e = engine();
    final result = await e.syncNow();
    expect(result.pulled, 250);
    expect(e.status.value.cursor, 250);
    expect(server.pullCursors, [0, 100, 200]);
    expect((await e.mirrorItems('history')).length, 250);
  });

  test('backoff grows with jitter and stops at max attempts', () async {
    server.failNextPushes = 10;
    final e = engine(maxAttempts: 3);
    await e.enqueueUpsert(
      collection: 'mylist',
      itemId: 'a',
      payload: {'title': 'A'},
      kickFlush: false,
    );
    final result = await e.syncNow();
    expect(result.errorCode, 'online_required');
    expect(sleeps.length, 2);
    // 500ms then 1000ms base, ±50% jitter.
    expect(sleeps[0].inMilliseconds, inInclusiveRange(250, 750));
    expect(sleeps[1].inMilliseconds, inInclusiveRange(500, 1500));
    expect(result.pending, 1);
  });

  test('every gate block fails closed: no enqueue, no traffic', () async {
    final blocks = <(SyncGateState, SyncGateBlock)>[
      (_gate(userId: null), SyncGateBlock.signInRequired),
      (_gate(token: false), SyncGateBlock.signInRequired),
      (_gate(identity: false), SyncGateBlock.identityNotLoaded),
      (_gate(kids: true), SyncGateBlock.kidsProfile),
      (_gate(incognito: true), SyncGateBlock.incognito),
      (_gate(guest: true), SyncGateBlock.guest),
    ];
    for (final (state, block) in blocks) {
      gate = state;
      final e = engine();
      await expectLater(
        e.enqueueUpsert(
          collection: 'mylist',
          itemId: 'a',
          payload: {'title': 'A'},
        ),
        throwsA(
          isA<SyncException>().having((x) => x.block, 'block', block),
        ),
      );
      final result = await e.syncNow();
      expect(result.block, block);
    }
    expect(server.pushChunks, isEmpty);
    expect(server.pullCursors, isEmpty);
  });

  test('oversized payload is rejected explicitly, never queued', () async {
    final e = engine();
    await expectLater(
      e.enqueueUpsert(
        collection: 'backups',
        itemId: 'backup',
        payload: {'payload': 'x' * 40000},
      ),
      throwsA(
        isA<SyncException>().having(
          (x) => x.code,
          'code',
          'payload_too_large',
        ),
      ),
    );
    expect(e.status.value.pending, 0);
    expect(server.pushChunks, isEmpty);
  });

  test('unknown collection and padded item id are rejected', () async {
    final e = engine();
    await expectLater(
      e.enqueueUpsert(collection: 'nope', itemId: 'a', payload: {}),
      throwsA(isA<SyncException>()),
    );
    await expectLater(
      e.enqueueUpsert(collection: 'mylist', itemId: ' a', payload: {}),
      throwsA(isA<SyncException>()),
    );
  });

  test('lease-held exclusive mutations stay queued, the rest syncs',
      () async {
    leaseGate.held = true;
    final e = engine();
    await e.enqueueUpsert(
      collection: 'viewer_profiles',
      itemId: 'p1',
      payload: {'name': 'P'},
      leaseProfileId: 'p1',
      kickFlush: false,
    );
    await e.enqueueUpsert(
      collection: 'mylist',
      itemId: 'a',
      payload: {'title': 'A'},
      kickFlush: false,
    );
    final result = await e.syncNow();
    expect(result.errorCode, 'lease_held');
    expect(result.pending, 1);
    expect(server.items.containsKey('mylist/a'), isTrue);
    expect(server.items.containsKey('viewer_profiles/p1'), isFalse);

    leaseGate.held = false;
    final second = await e.syncNow();
    expect(second.clean, isTrue);
    expect(leaseGate.acquired, contains('p1'));
    expect(server.items.containsKey('viewer_profiles/p1'), isTrue);
  });

  test('account switch never pushes the previous account queue', () async {
    server.failNextPushes = 5;
    final e = engine(maxAttempts: 1);
    await e.enqueueUpsert(
      collection: 'mylist',
      itemId: 'a',
      payload: {'title': 'A'},
      kickFlush: false,
    );
    await e.syncNow();
    expect(e.status.value.pending, 1);

    gate = _gate(userId: 'user-2');
    server.failNextPushes = 0;
    server.pushChunks.clear();
    final result = await e.syncNow();
    expect(result.pending, 0);
    expect(server.pushChunks, isEmpty);

    gate = _gate();
    final back = await e.syncNow();
    expect(back.clean, isTrue);
    expect(server.items.containsKey('mylist/a'), isTrue);
  });

  test('clearLoadedUser wipes local sync state only', () async {
    final e = engine();
    await e.enqueueUpsert(
      collection: 'mylist',
      itemId: 'a',
      payload: {'title': 'A'},
      kickFlush: false,
    );
    await e.syncNow();
    await e.clearLoadedUser();
    expect(e.status.value.pending, 0);
    expect(e.status.value.cursor, 0);
    // Server copy survives and re-pulls from cursor 0.
    final result = await e.syncNow();
    expect(result.pulled, 1);
    expect((await e.effectiveItems('mylist')).single.payload?['title'], 'A');
  });

  test('incognito edit never syncs, even retried after incognito', () async {
    final e = engine();
    gate = _gate(incognito: true);
    await expectLater(
      e.enqueueUpsert(
        collection: 'mylist',
        itemId: 'a',
        payload: {'title': 'secret'},
      ),
      throwsA(isA<SyncException>()),
    );
    gate = _gate();
    // Store pending queues retry the identical edit: still refused.
    await expectLater(
      e.enqueueUpsert(
        collection: 'mylist',
        itemId: 'a',
        payload: {'title': 'secret'},
      ),
      throwsA(
        isA<SyncException>().having(
          (x) => x.block,
          'block',
          SyncGateBlock.incognito,
        ),
      ),
    );
    expect(server.pushChunks, isEmpty);
    // A genuinely new edit to the same item syncs normally.
    await e.enqueueUpsert(
      collection: 'mylist',
      itemId: 'a',
      payload: {'title': 'public'},
      kickFlush: false,
    );
    final result = await e.syncNow();
    expect(result.clean, isTrue);
    expect(server.items['mylist/a']?.payload?['title'], 'public');
  });

  test('oversized identity hashes into the item id cap', () async {
    final longId = syncItemId(['', 'src', 'https://example.test/${'x' * 400}']);
    expect(longId.length, lessThanOrEqualTo(256));
    expect(longId, startsWith('h:'));
    final e = engine();
    await e.enqueueUpsert(
      collection: 'mylist',
      itemId: longId,
      payload: {'source_id': 'src', 'item_id': 'big', 'title': 'Big'},
      kickFlush: false,
    );
    await e.syncNow();
    await e.enqueueDelete(
      collection: 'mylist',
      itemId: longId,
      kickFlush: false,
    );
    await e.syncNow();
    final mirror = await e.mirrorItems('mylist');
    expect(mirror.single.deleted, isTrue);
    // Identity retained locally for tombstone mapping.
    expect(mirror.single.payload?['item_id'], 'big');
  });

  test('identical edit from another device drops the queued copy', () async {
    final e = engine();
    await e.enqueueUpsert(
      collection: 'history',
      itemId: 'a',
      payload: {'pos': 5},
      kickFlush: false,
    );
    server.otherDeviceUpsert('history', 'a', {'pos': 5});
    // Push would conflict on base_version; pull-first ordering is
    // not guaranteed, so force the pull path by failing pushes.
    server.failNextPushes = 1;
    final result = await engine(maxAttempts: 1).syncNow();
    expect(result.pending, 0);
    expect(result.conflicts, 0);
  });
}
