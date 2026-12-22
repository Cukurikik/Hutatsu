import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/account/sync_account_sink.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/logging/app_logger.dart';
import 'package:hutatsu/core/sync/sync_engine.dart';
import 'package:hutatsu/core/sync/sync_lease.dart';
import 'package:hutatsu/core/sync/sync_rows.dart';
import 'package:hutatsu/core/sync/sync_store.dart';
import 'package:hutatsu/core/sync/sync_transport.dart';
import 'package:hutatsu/core/sync/sync_types.dart';

import 'fake_sync_server.dart';

SyncGateState _gate({
  String? userId = 'user-1',
  bool token = true,
  bool identity = true,
  bool incognito = false,
  bool guest = false,
}) => SyncGateState(
  userId: userId,
  hasAccessToken: token,
  identityLoaded: identity,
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

class _FlakyStore implements SyncStateStore {
  final MemorySyncStateStore inner = MemorySyncStateStore();
  bool failNextSave = false;

  @override
  Future<SyncPersistedState> load(String userId) => inner.load(userId);

  @override
  Future<void> save(String userId, SyncPersistedState state) async {
    if (failNextSave) {
      failNextSave = false;
      throw StateError('save gagal uji');
    }
    await inner.save(userId, state);
  }

  @override
  Future<void> clear(String userId) => inner.clear(userId);
}

/// Transport yang menahan push di tengah jalan (dispose
/// jarum review56 #3b: sync remote berjalan).
class _BlockingTransport implements SyncTransport {
  _BlockingTransport(this.inner);
  final FakeSyncServer inner;
  final Completer<void> entered = Completer<void>();
  final Completer<void> release = Completer<void>();

  @override
  Future<SyncPushResponse> push(List<SyncMutation> chunk) async {
    if (!entered.isCompleted) entered.complete();
    await release.future;
    return inner.push(chunk);
  }

  @override
  Future<SyncPullResponse> pull({
    required int sinceSeq,
    required int limit,
  }) => inner.pull(sinceSeq: sinceSeq, limit: limit);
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

  test('repeated retryable stops escalate to warning with dedupe',
      () async {
    // Jarum review44 #3/#4: deterministic poison (502 ->
    // sync_unavailable) must not stay info forever; warning at
    // the 3rd consecutive stop, carrying count + pending.
    AppLogger.instance.clearForTest();
    final e = engine(maxAttempts: 1);
    await e.enqueueUpsert(
      collection: 'mylist',
      itemId: 'a',
      payload: {'n': 1},
      kickFlush: false,
    );
    server.failCode = 'sync_unavailable';
    server.failNextPushes = 99;
    for (var i = 0; i < 4; i++) {
      final r = await e.syncNow();
      expect(r.errorCode, 'sync_unavailable');
      expect(r.pending, 1);
    }
    final log = AppLogger.instance.contents;
    expect(log, contains('run stopped: sync_unavailable consecutive=1'));
    expect(log, contains('run stopped: sync_unavailable consecutive=2'));
    expect(
      log,
      contains('W [sync] run stopped (retryable, repeated): '
          'sync_unavailable consecutive=3 pending=1'),
    );
    // 4th stop is info again (dedupe, not warning per run).
    expect(log, contains('run stopped: sync_unavailable consecutive=4'));
    expect('run stopped (retryable, repeated)'.allMatches(log), hasLength(1));
    // A clean run resets the counter.
    server.failNextPushes = 0;
    final ok = await e.syncNow();
    expect(ok.errorCode, isNull);
    await e.enqueueUpsert(
      collection: 'mylist',
      itemId: 'b',
      payload: {'n': 2},
      kickFlush: false,
    );
    server.failNextPushes = 99;
    await e.syncNow();
    expect(AppLogger.instance.contents,
        contains('run stopped: sync_unavailable consecutive=1 pending=1'));
  });

  // Jarum review45 #2 + review46 #3: one declaration per
  // behaviour, so a red run on alternating codes cannot hide
  // the restart behaviour (and vice versa).
  test('stop counts survive alternating codes', () async {
    AppLogger.instance.clearForTest();
    final e = engine(maxAttempts: 1);
    await e.enqueueUpsert(
      collection: 'mylist',
      itemId: 'a',
      payload: {'n': 1},
      kickFlush: false,
    );
    server.failNextPushes = 99;
    server.failCode = 'sync_unavailable';
    await e.syncNow();
    server.failCode = 'online_required';
    await e.syncNow();
    server.failCode = 'sync_unavailable';
    await e.syncNow();
    // Alternating must not reset: this is the 2nd unavailable.
    expect(AppLogger.instance.contents,
        contains('run stopped: sync_unavailable consecutive=2'));
    expect(AppLogger.instance.contents,
        contains('run stopped: online_required consecutive=1'));
  });

  test('stop counts survive restart', () async {
    AppLogger.instance.clearForTest();
    final e = engine(maxAttempts: 1);
    await e.enqueueUpsert(
      collection: 'mylist',
      itemId: 'a',
      payload: {'n': 1},
      kickFlush: false,
    );
    server.failNextPushes = 99;
    server.failCode = 'sync_unavailable';
    await e.syncNow();
    await e.syncNow();
    // Restart: a fresh engine over the same store keeps counts,
    // so the next unavailable stop is the 3rd and warns.
    final restarted = engine(maxAttempts: 1);
    await restarted.syncNow();
    expect(
      AppLogger.instance.contents,
      contains('W [sync] run stopped (retryable, repeated): '
          'sync_unavailable consecutive=3 pending=1'),
    );
  });

  test('persisted stop counts load bounded', () async {
    // Jarum review46 #2: engine keys come from a closed code
    // set, but the loader must not trust persisted JSON
    // (corrupt or written by a newer build) without bound.
    final state = SyncPersistedState(stopCounts: {
      for (var i = 0; i < 40; i++) 'code_$i': i + 1,
      'x' * 100: 5,
      'huge': 999999999,
    });
    await store.save('user-1', state);
    final loaded = await store.load('user-1');
    expect(loaded.stopCounts.length, lessThanOrEqualTo(16));
    expect(loaded.stopCounts.keys.every((k) => k.length <= 64), isTrue);
    expect(loaded.stopCounts.values.every((v) => v <= 1000000), isTrue);
  });

  test('persisted stop counts keep highest, drop non-positive',
      () async {
    // Jarum review47 #2: pemotongan 16 mengikuti urutan
    // iterasi map, jadi kunci asing berhitungan kecil di
    // depan bisa membuang kode sah yang sudah tereskalasi.
    // Loader harus mempertahankan hitungan tertinggi;
    // negatif/nol JSON korup dibuang. Kunci duplikat JSON
    // diselesaikan jsonDecode (terakhir menang) dan tidak
    // ada normalisasi case — kode mesin tertutup lowercase.
    final state = SyncPersistedState(stopCounts: {
      for (var i = 0; i < 40; i++) 'code_$i': i + 1,
      'negative': -3,
      'zero': 0,
    });
    await store.save('user-1', state);
    final loaded = await store.load('user-1');
    expect(loaded.stopCounts.length, 16);
    expect(loaded.stopCounts['code_39'], 40);
    expect(loaded.stopCounts['code_24'], 25);
    expect(loaded.stopCounts.containsKey('code_23'), isFalse);
    expect(loaded.stopCounts.containsKey('negative'), isFalse);
    expect(loaded.stopCounts.containsKey('zero'), isFalse);
  });

  test('persisted stop counts survive foreign flood; tie and '
      'corrupt-large pinned', () async {
    // Jarum review48 #2: batas scan 1024 membuat urutan
    // iterasi menentukan — 1100 kunci asing kecil di depan
    // tidak boleh membuang kode sah di belakangnya.
    await store.save(
      'user-1',
      SyncPersistedState(stopCounts: {
        for (var i = 0; i < 1100; i++) 'foreign_$i': 1,
        'sync_unavailable': 7,
      }),
    );
    var loaded = await store.load('user-1');
    expect(loaded.stopCounts.length, 16);
    expect(loaded.stopCounts['sync_unavailable'], 7);
    // Tie persis di batas 16: hitungan sama, tie-break kunci
    // alfabetis — 16 pertama yang bertahan, dinyatakan.
    await store.save(
      'user-1',
      SyncPersistedState(stopCounts: {
        for (var i = 0; i < 17; i++)
          'tie_${i.toString().padLeft(2, '0')}': 5,
      }),
    );
    loaded = await store.load('user-1');
    expect(loaded.stopCounts.length, 16);
    expect(loaded.stopCounts.containsKey('tie_00'), isTrue);
    expect(loaded.stopCounts.containsKey('tie_16'), isFalse);
    // Kunci asing berhitungan korup besar tidak bisa
    // dibedakan dari kode sah tereskalasi: ia ter-clamp
    // 1.000.000 dan merebut slot hitungan sah terendah.
    // Dinyatakan + dipin; akibatnya hanya eskalasi kode
    // terendah mulai ulang, bukan kegagalan sync.
    await store.save(
      'user-1',
      SyncPersistedState(stopCounts: {
        for (var i = 0; i < 16; i++) 'code_$i': i + 2,
        'foreign_huge': 999999999,
      }),
    );
    loaded = await store.load('user-1');
    expect(loaded.stopCounts.length, 16);
    expect(loaded.stopCounts['foreign_huge'], 1000000);
    expect(loaded.stopCounts['code_15'], 17);
    expect(loaded.stopCounts.containsKey('code_0'), isFalse);
  });

  test('persisted stop counts: legit-high flood and raw non-num',
      () async {
    // Jarum review49 #2: banjir >16 kunci asing berhitungan
    // sah-tinggi (bukan korup) tetap merebut slot kode sah
    // berhitungan lebih rendah — tidak bisa dibedakan dari
    // kode sah tereskalasi, dinyatakan + dipin. Akibatnya
    // hanya eskalasi kode itu mulai ulang.
    await store.save(
      'user-1',
      SyncPersistedState(stopCounts: {
        for (var i = 0; i < 17; i++)
          'foreign_${i.toString().padLeft(2, '0')}': 100,
        'sync_unavailable': 7,
      }),
    );
    var loaded = await store.load('user-1');
    expect(loaded.stopCounts.length, 16);
    expect(loaded.stopCounts.containsKey('sync_unavailable'), isFalse);
    expect(loaded.stopCounts.containsKey('foreign_00'), isTrue);
    expect(loaded.stopCounts.containsKey('foreign_16'), isFalse);
    // Entri mentah non-int dari box (bukan JSON): string/bool
    // dibuang, pecahan dipotong ke bawah (0.5 -> clamp 1),
    // NaN/Infinity korup dibuang tanpa melempar — loader
    // tidak boleh menjatuhkan load sync. Cursor/last_sync
    // non-finite sekelas: degradasi 0/null.
    final dir = await Directory.systemTemp.createTemp('rb3_s50');
    Hive.init(dir.path);
    try {
      final box = await Hive.openBox(HiveSyncStateStore.boxName);
      await box.put('user-1:stop_counts', <String, Object?>{
        'sync_unavailable': 7,
        'str': '9',
        'bool': true,
        'nan': double.nan,
        'inf': double.infinity,
        'frac': 7.9,
        'tiny': 0.5,
        'neg': -2,
      });
      await box.put('user-1:cursor', double.nan);
      await box.put('user-1:last_sync', double.infinity);
      loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.stopCounts, {
        'sync_unavailable': 7,
        'frac': 7,
        'tiny': 1,
      });
      expect(loaded.cursor, 0);
      expect(loaded.lastSyncAtMs, isNull);
    } finally {
      await Hive.deleteFromDisk();
      await dir.delete(recursive: true);
    }
  });

  test('persisted stop counts/cursor edge values review50', () async {
    // Jarum review50 #2: negatif finite dibuang, double
    // raksasa finite (>2^53, 1e300) ter-clamp 1.000.000,
    // string numerik dibuang dua jalur (box mentah + JSON),
    // kunci kosong/whitespace dibuang, kunci padded
    // dinormalisasi trim (duplikat sesudah trim: maks
    // menang), cursor negatif finite degradasi 0, cursor
    // raksasa ter-clamp 2^53-1, last_sync negatif null.
    final dir = await Directory.systemTemp.createTemp('rb3_s51');
    Hive.init(dir.path);
    try {
      final box = await Hive.openBox(HiveSyncStateStore.boxName);
      await box.put('user-1:stop_counts', <String, Object?>{
        'sync_unavailable': 7,
        ' sync_unavailable ': 3,
        'neg': -5,
        'huge': 1e300,
        'beyond53': 9007199254740993.0,
        'strnum': '7',
        '': 9,
        '   ': 9,
        ' padded_code ': 4,
      });
      await box.put('user-1:cursor', -42);
      await box.put('user-1:last_sync', -1000);
      var loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.stopCounts, {
        'sync_unavailable': 7,
        'huge': 1000000,
        'beyond53': 1000000,
        'padded_code': 4,
      });
      expect(loaded.cursor, 0);
      expect(loaded.lastSyncAtMs, isNull);
      await box.put('user-1:stop_counts',
          '{"sync_unavailable":"7"," padded_code ":4,"  ":9}');
      await box.put('user-1:cursor', 1e300);
      loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.stopCounts, {'padded_code': 4});
      expect(loaded.cursor, 9007199254740991);
    } finally {
      await Hive.deleteFromDisk();
      await dir.delete(recursive: true);
    }
  });

  test('persisted stop counts/cursor edge values review51', () async {
    // Jarum review51 #2: last_sync raksasa finite ter-clamp
    // 2^53-1 (simetri cursor), cursor/last_sync string/bool
    // degradasi 0/null dan pecahan terpotong, hitungan
    // -1e300 dibuang, kunci whitespace Unicode (NBSP/BOM
    // ter-trim Dart; zero-width/soft-hyphen TIDAK — harus
    // dinormalisasi agar dedupe maks-menang berlaku),
    // panjang kunci cap 64 (65+/raksasa dibuang), JSON
    // kunci duplikat terakhir-menang, int JSON >int64
    // ter-decode double lalu ter-clamp, bool/nested/null/
    // array JSON dibuang samakan jalur Hive mentah.
    final dir = await Directory.systemTemp.createTemp('rb3_s52');
    Hive.init(dir.path);
    try {
      final box = await Hive.openBox(HiveSyncStateStore.boxName);
      await box.put('user-1:stop_counts', <String, Object?>{
        '\u00A0sync_unavailable\u00A0': 7,
        '\u200Bsync_unavailable': 3,
        'sync\u200B_unavailable': 5,
        '\uFEFFpadded_bom': 2,
        '\u00ADsoft_code': 4,
        'neg_huge': -1e300,
        'x' * 65: 9,
        'y' * 64: 6,
        'giant_${'z' * 1000}': 9,
      });
      await box.put('user-1:cursor', '7');
      await box.put('user-1:last_sync', true);
      var loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.stopCounts, {
        'sync_unavailable': 7,
        'padded_bom': 2,
        'soft_code': 4,
        'y' * 64: 6,
      });
      expect(loaded.cursor, 0);
      expect(loaded.lastSyncAtMs, isNull);
      await box.put('user-1:cursor', 7.9);
      await box.put('user-1:last_sync', 1e300);
      loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.cursor, 7);
      expect(loaded.lastSyncAtMs, 9007199254740991);
      await box.put('user-1:cursor', -1e300);
      await box.put('user-1:last_sync', 7.9);
      loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.cursor, 0);
      expect(loaded.lastSyncAtMs, 7);
      await box.put('user-1:stop_counts',
          '{"dup":1,"dup":9,"big":99999999999999999999999,'
          '"b":true,"n":{"x":1},"z":null,"arr":[1],"frac":7.9}');
      loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.stopCounts, {
        'dup': 9,
        'big': 1000000,
        'frac': 7,
      });
    } finally {
      await Hive.deleteFromDisk();
      await dir.delete(recursive: true);
    }
  });

  test('persisted stop counts edge values review52', () async {
    // Jarum review52 #2: karakter format tak terlihat
    // selain zero-width/soft-hyphen (U+180E, U+034F,
    // bidi U+202A-U+202E, isolat U+2066-U+2069,
    // variation selector U+FE0F, mark U+200E/U+061C)
    // dalam kunci dinormalisasi agar dedupe maks-menang
    // berlaku; JSON duplikat sesudah normalisasi
    // maks-menang (bukan terakhir-menang) samakan jalur
    // Hive mentah; kunci beda kapital DISENGAJA terpisah
    // (kode mesin himpunan tertutup huruf kecil, loader
    // tidak melipat kapital); string numerik "5" dibuang
    // sama di jalur Hive mentah dan JSON.
    final dir = await Directory.systemTemp.createTemp('rb3_s53');
    Hive.init(dir.path);
    try {
      final box = await Hive.openBox(HiveSyncStateStore.boxName);
      await box.put('user-1:stop_counts', <String, Object?>{
        'fmt\u180E180e': 1,
        'fmt\u034F034f': 2,
        'fmt\u202A202a': 3,
        'fmt\u202B202b': 4,
        'fmt\u202C202c': 5,
        'fmt\u202D202d': 6,
        'fmt\u202E202e': 7,
        'fmt\u20662066': 8,
        'fmt\u20672067': 9,
        'fmt\u20682068': 10,
        'fmt\u20692069': 11,
        'fmt\uFE0Ffe0f': 12,
        'fmt\u200E200e': 13,
        'fmt\u061C061c': 14,
        'Sync_Unavailable': 5,
        'sync_unavailable': 7,
        'strnum': '5',
      });
      var loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.stopCounts, {
        'fmt180e': 1,
        'fmt034f': 2,
        'fmt202a': 3,
        'fmt202b': 4,
        'fmt202c': 5,
        'fmt202d': 6,
        'fmt202e': 7,
        'fmt2066': 8,
        'fmt2067': 9,
        'fmt2068': 10,
        'fmt2069': 11,
        'fmtfe0f': 12,
        'fmt200e': 13,
        'fmt061c': 14,
        'Sync_Unavailable': 5,
        'sync_unavailable': 7,
      });
      await box.put('user-1:stop_counts',
          '{"sync\u200bx":1,"syncx":9,"strnum":"5","ok":2}');
      loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.stopCounts, {'syncx': 9, 'ok': 2});
      // Urutan terbalik: maks tetap menang, bukan terakhir.
      await box.put('user-1:stop_counts',
          '{"syncx":9,"sync\u200bx":1,"a\u202eb":3,"ab":2}');
      loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.stopCounts, {'syncx': 9, 'ab': 3});
    } finally {
      await Hive.deleteFromDisk();
      await dir.delete(recursive: true);
    }
  });

  test('persisted stop counts edge values review53', () async {
    // Jarum review53 #2: filler Hangul, U+17B4/17B5,
    // U+206A-206F, U+FFF0-FFF9, tag U+E0001/U+E0020-U+E007F,
    // VS suplemen U+E0100-U+E01EF dalam kunci dinormalisasi
    // agar dedupe maks-menang berlaku. Kunci fullwidth/
    // underscore fullwidth DISENGAJA terpisah seperti kapital
    // (kode mesin himpunan tertutup ASCII huruf kecil, loader
    // tidak NFKC). Cap 64 diukur SESUDAH buang karakter
    // format; duplikat ternormalisasi tidak memakan slot
    // cap-16 ekstra. String numerik varian dibuang dua jalur.
    final dir = await Directory.systemTemp.createTemp('rb3_s54');
    Hive.init(dir.path);
    try {
      final box = await Hive.openBox(HiveSyncStateStore.boxName);
      await box.put('user-1:stop_counts', <String, Object?>{
        'fmt\u115F115f': 1,
        'fmt\u11601160': 2,
        'fmt\u31643164': 3,
        'fmt\uFFA0ffa0': 4,
        'fmt\u17B417b4': 5,
        'fmt\u17B517b5': 6,
        'fmt\u206A206a': 7,
        'fmt\u206F206f': 8,
        'fmt\uFFF0fff0': 9,
        'fmt\uFFF8fff8': 10,
        'fmt\uFFF9fff9': 11,
      });
      var loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.stopCounts, {
        'fmt115f': 1,
        'fmt1160': 2,
        'fmt3164': 3,
        'fmtffa0': 4,
        'fmt17b4': 5,
        'fmt17b5': 6,
        'fmt206a': 7,
        'fmt206f': 8,
        'fmtfff0': 9,
        'fmtfff8': 10,
        'fmtfff9': 11,
      });
      await box.put('user-1:stop_counts', <String, Object?>{
        'fmt\u{E0001}e0001': 1,
        'fmt\u{E0020}e0020': 2,
        'fmt\u{E007F}e007f': 3,
        'fmt\u{E0100}e0100': 4,
        'fmt\u{E01EF}e01ef': 5,
        // Fullwidth + underscore fullwidth: terpisah disengaja.
        '\uFF53\uFF59\uFF4E\uFF43_unavailable': 5,
        'sync_unavailable': 7,
        'sync\uFF3Funavailable': 3,
      });
      loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.stopCounts, {
        'fmte0001': 1,
        'fmte0020': 2,
        'fmte007f': 3,
        'fmte0100': 4,
        'fmte01ef': 5,
        '\uFF53\uFF59\uFF4E\uFF43_unavailable': 5,
        'sync_unavailable': 7,
        'sync\uFF3Funavailable': 3,
      });
      // Cap 64 sesudah buang format: 64 terlihat + 100 format
      // hidup; 65 terlihat dibuang walau berformat.
      await box.put('user-1:stop_counts', <String, Object?>{
        '${'a' * 64}${'\u200B' * 100}': 5,
        '${'b' * 65}\u200B': 9,
        'ok': 2,
      });
      loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.stopCounts, {'a' * 64: 5, 'ok': 2});
      // Duplikat ternormalisasi tidak memakan slot cap-16:
      // 15 kode + pasangan duplikat = 16 entri, maks menang,
      // tidak ada kode sah terbuang.
      final flood = <String, Object?>{
        for (var i = 0; i < 15; i++) 'code_$i': 10 + i,
        'dup\u200Bcode': 1,
        'dupcode': 100,
      };
      await box.put('user-1:stop_counts', flood);
      loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.stopCounts.length, 16);
      expect(loaded.stopCounts['dupcode'], 100);
      expect(loaded.stopCounts['code_0'], 10);
      // String numerik varian dibuang jalur Hive + JSON.
      await box.put('user-1:stop_counts', <String, Object?>{
        'a': ' 5 ',
        'b': '+5',
        'c': '5.0',
        'd': '0x5',
        'ok': 2,
      });
      loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.stopCounts, {'ok': 2});
      await box.put('user-1:stop_counts',
          '{"a":" 5 ","b":"+5","c":"5.0","d":"0x5","ok":2}');
      loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.stopCounts, {'ok': 2});
    } finally {
      await Hive.deleteFromDisk();
      await dir.delete(recursive: true);
    }
  });

  test('persisted stop counts edge values review54', () async {
    // Jarum review54 #2: matematik/circled DISENGAJA terpisah
    // seperti fullwidth/kapital (tanpa NFKC, dinyatakan di
    // sini + kode loader). U+FFFC + combining mark sama kelas
    // tak terlihat dengan format siklus51-53. Lone surrogate
    // JSON dibuang agar dedupe maks-menang berlaku. Kunci
    // mentah >512 code unit dibuang sebelum normalisasi
    // (cap byte; 64 terlihat + 100 format siklus53 tetap
    // hidup). Duplikat ternormalisasi tiba sesudah 16 kunci
    // beda: maks menang masuk, rendah tidak menggeser.
    // String numerik varian + digit fullwidth dibuang dua
    // jalur (non-num).
    final dir = await Directory.systemTemp.createTemp('rb3_s55');
    Hive.init(dir.path);
    try {
      final box = await Hive.openBox(HiveSyncStateStore.boxName);
      await box.put('user-1:stop_counts', <String, Object?>{
        '\u{1D42C}\u{1D432}\u{1D427}\u{1D41C}_unavailable': 5,
        '\u24E2\u24E8\u24DD\u24D2_unavailable': 6,
        'sync_unavailable': 7,
        'fmt\uFFFCfffc': 1,
        'sync\u0301_unavailable': 9,
        'pin\u00AD00ad': 2,
        'pin\u20602060': 3,
        'pin\uFEFFfeff': 4,
      });
      var loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.stopCounts, {
        '\u{1D42C}\u{1D432}\u{1D427}\u{1D41C}_unavailable': 5,
        '\u24E2\u24E8\u24DD\u24D2_unavailable': 6,
        'sync_unavailable': 9,
        'fmtfffc': 1,
        'pin00ad': 2,
        'pin2060': 3,
        'pinfeff': 4,
      });
      // Lone surrogate JSON (high tak berpasangan + low
      // tak berpasangan) ternormalisasi ke kode yang sama.
      await box.put('user-1:stop_counts',
          '{"sync\\udb40_unavailable":5,'
          '"sync\\udc00_unavailable":8,"ok":2}');
      loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.stopCounts, {'sync_unavailable': 8, 'ok': 2});
      // Payload format raksasa: cap mentah 512 sebelum
      // normalisasi; bentuk siklus53 (64+100) tetap hidup.
      await box.put('user-1:stop_counts', <String, Object?>{
        '${'a' * 64}${'\u200B' * 100}': 5,
        '${'b' * 64}${'\u200B' * 100000}': 9,
        'ok': 2,
      });
      loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.stopCounts, {'a' * 64: 5, 'ok': 2});
      // Duplikat ternormalisasi sesudah 16 kunci beda.
      final flood = <String, Object?>{
        for (var i = 0; i < 16; i++) 'code_$i': 10 + i,
        'code_0\u200B': 100,
        'code_15\u200B': 1,
      };
      await box.put('user-1:stop_counts', flood);
      loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.stopCounts.length, 16);
      expect(loaded.stopCounts['code_0'], 100);
      expect(loaded.stopCounts['code_15'], 25);
      // String numerik varian + digit fullwidth dua jalur.
      await box.put('user-1:stop_counts', <String, Object?>{
        'a': '5e0',
        'b': '05',
        'c': '5.',
        'd': '-0',
        'e': 'NaN',
        'f': '\uFF15',
        'ok': 2,
      });
      loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.stopCounts, {'ok': 2});
      await box.put('user-1:stop_counts',
          '{"a":"5e0","b":"05","c":"5.","d":"-0",'
          '"e":"NaN","f":"\uFF15","ok":2}');
      loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.stopCounts, {'ok': 2});
    } finally {
      await Hive.deleteFromDisk();
      await dir.delete(recursive: true);
    }
  });

  test('two engines over one store are cross-locked review54',
      () async {
    // Jarum review54 #4: kunci lintas-engine. Dua engine di
    // atas objek store yang sama terserialisasi bersama dan
    // cache basi terinvalidasi sesudah engine lain persist:
    // stopCounts tidak regresi (penulis-terakhir-menang
    // hilang) dan antrean tidak saling menimpa.
    AppLogger.instance.clearForTest();
    final a = engine(maxAttempts: 1);
    final b = engine(maxAttempts: 1);
    await a.enqueueUpsert(
      collection: 'mylist',
      itemId: 'item-a',
      payload: {'n': 1},
      kickFlush: false,
    );
    await b.enqueueUpsert(
      collection: 'mylist',
      itemId: 'item-b',
      payload: {'n': 2},
      kickFlush: false,
    );
    await a.enqueueUpsert(
      collection: 'mylist',
      itemId: 'item-c',
      payload: {'n': 3},
      kickFlush: false,
    );
    var loaded = await store.load('user-1');
    expect(loaded.queue.map((m) => m.itemId),
        ['item-a', 'item-b', 'item-c']);
    server.failCode = 'sync_unavailable';
    server.failNextPushes = 99;
    await a.syncNow();
    await b.syncNow();
    await a.syncNow();
    expect(
      AppLogger.instance.contents,
      contains('sync_unavailable consecutive=3'),
    );
    loaded = await store.load('user-1');
    expect(loaded.stopCounts, {'sync_unavailable': 3});
    // Logout wipe satu engine terlihat engine lain: antrean
    // lama tidak bangkit dari cache basi.
    await b.clearLoadedUser();
    await a.enqueueUpsert(
      collection: 'mylist',
      itemId: 'item-d',
      payload: {'n': 4},
      kickFlush: false,
    );
    loaded = await store.load('user-1');
    expect(loaded.queue.map((m) => m.itemId), ['item-d']);
  });

  test('stop counts clear only after push and pull reach server',
      () async {
    // Jarum review47 #3: pin urutan bersih-peta. Push gagal
    // (pull sukses) dan pull gagal (push sukses) sama-sama
    // TIDAK membersihkan hitungan; lease-held membersihkan
    // karena run mencapai server.
    AppLogger.instance.clearForTest();
    final e = engine(maxAttempts: 1);
    await e.enqueueUpsert(
      collection: 'mylist',
      itemId: 'a',
      payload: {'n': 1},
      kickFlush: false,
    );
    server.failCode = 'sync_unavailable';
    server.failNextPushes = 99;
    await e.syncNow();
    await e.syncNow();
    // Push ok, pull gagal: hitungan lanjut ke 3, bukan reset.
    server.failNextPushes = 0;
    server.failNextPulls = 1;
    final pullFail = await e.syncNow();
    expect(pullFail.errorCode, 'sync_unavailable');
    expect(
      AppLogger.instance.contents,
      contains('sync_unavailable consecutive=3'),
    );
    // Lease-held: run mencapai server, peta dibersihkan.
    leaseGate.held = true;
    await e.enqueueUpsert(
      collection: 'mylist',
      itemId: 'b',
      payload: {'n': 2},
      kickFlush: false,
      leaseProfileId: 'p1',
    );
    final lease = await e.syncNow();
    expect(lease.errorCode, 'lease_held');
    leaseGate.held = false;
    server.failNextPushes = 99;
    await e.syncNow();
    expect(
      AppLogger.instance.contents,
      contains('run stopped: sync_unavailable consecutive=1'),
    );
  });

  test('persisted stop counts edge values review55', () async {
    // Jarum review55 #2: tepi cap mentah persis 512 hidup,
    // 513 dibuang; kunci sah-terlihat tapi >512 mentah
    // karena format dibuang eksplisit (perilaku siklus54
    // dipin, bukan senyap). Superscript/modifier +
    // enclosed-supplement DISENGAJA terpisah seperti
    // matematik/circled/fullwidth (tanpa NFKC). U+FFFD
    // terlihat, bukan format: terpisah, tidak digabung ke
    // kode mesin (fail-closed korup encoding).
    final dir = await Directory.systemTemp.createTemp('rb3_s56');
    Hive.init(dir.path);
    try {
      final box = await Hive.openBox(HiveSyncStateStore.boxName);
      await box.put('user-1:stop_counts', <String, Object?>{
        '${'a' * 64}${'\u200B' * 448}': 5,
        '${'b' * 64}${'\u200B' * 449}': 9,
        'sync_unavailable${'\u200B' * 500}': 7,
        'ok': 2,
        '\u02E2ync_unavailable': 3,
        '\u{1F142}ync_unavailable': 4,
        'sync\uFFFD_unavailable': 6,
        'sync_unavailable': 8,
      });
      var loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.stopCounts, {
        'a' * 64: 5,
        'ok': 2,
        '\u02E2ync_unavailable': 3,
        '\u{1F142}ync_unavailable': 4,
        'sync\uFFFD_unavailable': 6,
        'sync_unavailable': 8,
      });
      await box.put('user-1:stop_counts',
          '{"sync\\ufffd_unavailable":6,"ok":2}');
      loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.stopCounts, {'sync\uFFFD_unavailable': 6, 'ok': 2});
    } finally {
      await Hive.deleteFromDisk();
      await dir.delete(recursive: true);
    }
  });

  test('cross-engine lock review55: hive instance, tail error, '
      'logout-login', () async {
    // Jarum review55 #3: instance HiveSyncStateStore beda
    // di atas box yang sama harus satu kunci (store
    // stateless, singleton); error persist satu engine
    // tidak meracuni tail engine lain (item gagal persist
    // hilang eksplisit ke pemanggil, bukan senyap);
    // logout wipe + login akun lain lintas engine tidak
    // membangkitkan antrean akun lama.
    final dir = await Directory.systemTemp.createTemp('rb3_s56x');
    Hive.init(dir.path);
    try {
      SyncEngine hiveEngine() => SyncEngine(
            transport: server,
            store: HiveSyncStateStore(),
            gate: () => gate,
            leaseGate: leaseGate,
            mutationIdGenerator: () => 'mut-${++idCounter}',
            sleeper: (d) async => sleeps.add(d),
            random: Random(7),
            maxAttempts: 1,
          );
      final ha = hiveEngine();
      final hb = hiveEngine();
      await ha.enqueueUpsert(
          collection: 'mylist',
          itemId: 'item-a',
          payload: {'n': 1},
          kickFlush: false);
      await hb.enqueueUpsert(
          collection: 'mylist',
          itemId: 'item-b',
          payload: {'n': 2},
          kickFlush: false);
      await ha.enqueueUpsert(
          collection: 'mylist',
          itemId: 'item-c',
          payload: {'n': 3},
          kickFlush: false);
      var loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.queue.map((m) => m.itemId),
          ['item-a', 'item-b', 'item-c']);
      // Logout wipe engine B, login akun lain di engine A.
      await hb.clearLoadedUser();
      gate = _gate(userId: 'user-2');
      await ha.enqueueUpsert(
          collection: 'mylist',
          itemId: 'item-d',
          payload: {'n': 4},
          kickFlush: false);
      loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.queue, isEmpty);
      loaded = await HiveSyncStateStore().load('user-2');
      expect(loaded.queue.map((m) => m.itemId), ['item-d']);
      expect(identical(HiveSyncStateStore(), HiveSyncStateStore()),
          isTrue);
    } finally {
      await Hive.deleteFromDisk();
      await dir.delete(recursive: true);
    }
  });

  test('cross-engine tail error review55 tidak meracuni', () async {
    // Persist gagal di A, B + A berikutnya tetap jalan.
    gate = _gate();
    final flaky = _FlakyStore();
    SyncEngine flakyEngine() => SyncEngine(
          transport: server,
          store: flaky,
          gate: () => gate,
          leaseGate: leaseGate,
          mutationIdGenerator: () => 'mut-${++idCounter}',
          sleeper: (d) async => sleeps.add(d),
          random: Random(7),
          maxAttempts: 1,
        );
    final fa = flakyEngine();
    final fb = flakyEngine();
    flaky.failNextSave = true;
    await expectLater(
      fa.enqueueUpsert(
          collection: 'mylist',
          itemId: 'item-x',
          payload: {'n': 1},
          kickFlush: false),
      throwsStateError,
    );
    await fb.enqueueUpsert(
        collection: 'mylist',
        itemId: 'item-y',
        payload: {'n': 2},
        kickFlush: false);
    await fa.enqueueUpsert(
        collection: 'mylist',
        itemId: 'item-z',
        payload: {'n': 3},
        kickFlush: false);
    final loadedFlaky = await flaky.load('user-1');
    expect(loadedFlaky.queue.map((m) => m.itemId),
        ['item-y', 'item-z']);
  });

  test('dispose review55: antrean jalan selesai, op baru ditolak, '
      'peer utuh', () async {
    // Jarum review55 #3: dispose di tengah antrean tidak
    // membatalkan op yang sudah terserialisasi, op baru
    // sesudah dispose ditolak eksplisit StateError (bukan
    // senyap), engine peer di store sama tetap jalan dan
    // melihat hasil op terakhir engine yang di-dispose.
    final a = engine(maxAttempts: 1);
    final b = engine(maxAttempts: 1);
    final inFlight = a.enqueueUpsert(
        collection: 'mylist',
        itemId: 'item-a',
        payload: {'n': 1},
        kickFlush: false);
    a.dispose();
    a.dispose();
    await inFlight;
    await expectLater(
      a.enqueueUpsert(
          collection: 'mylist',
          itemId: 'item-x',
          payload: {'n': 9},
          kickFlush: false),
      throwsStateError,
    );
    await b.enqueueUpsert(
        collection: 'mylist',
        itemId: 'item-b',
        payload: {'n': 2},
        kickFlush: false);
    final loaded = await store.load('user-1');
    expect(loaded.queue.map((m) => m.itemId), ['item-a', 'item-b']);
  });

  test('loader tepi surrogate/combining review56', () async {
    // Jarum review56 #2: pasangan surrogate/combining tepat
    // di batas cap mentah 512/513, dua jalur Hive/JSON.
    // Lone high surrogate sebagai unit ke-512 dibuang saat
    // normalisasi, kunci sah hidup; unit ke-513 membuang
    // seluruh kunci sebelum normalisasi. Pasangan utuh di
    // dalam cap tetap kunci terpisah (tanpa NFKC).
    final dir = await Directory.systemTemp.createTemp('rb3_s57');
    Hive.init(dir.path);
    try {
      final box = await Hive.openBox(HiveSyncStateStore.boxName);
      // 16 terlihat + 495 format + lone high = 512 hidup.
      // 16 + 496 format + lone high = 513 dibuang.
      // Combining di batas: 16 + 496 combining = 512 hidup,
      // 497 combining = 513 dibuang.
      await box.put('user-1:stop_counts', <String, Object?>{
        'sync_unavailable${'\u200B' * 495}\uD83D': 5,
        'ok': 2,
      });
      var loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.stopCounts, {'sync_unavailable': 5, 'ok': 2});
      await box.put('user-1:stop_counts', <String, Object?>{
        'sync_unavailable${'\u200B' * 496}\uD83D': 5,
        'ok': 2,
      });
      loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.stopCounts, {'ok': 2});
      await box.put('user-1:stop_counts', <String, Object?>{
        'sync_unavailable${'\u0301' * 496}': 6,
        'ok': 2,
      });
      loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.stopCounts, {'sync_unavailable': 6, 'ok': 2});
      await box.put('user-1:stop_counts', <String, Object?>{
        'sync_unavailable${'\u0301' * 497}': 6,
        'ok': 2,
      });
      loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.stopCounts, {'ok': 2});
      // Jalur JSON: lone high di batas 512 (escape \ud83d
      // satu code unit) hidup, 513 dibuang; pasangan utuh
      // enclosed di dalam cap terpisah dari kode mesin.
      final fmt495 = '\u200B' * 495;
      await box.put('user-1:stop_counts',
          '{"sync_unavailable$fmt495\\ud83d":5,"ok":2}');
      loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.stopCounts, {'sync_unavailable': 5, 'ok': 2});
      final fmt496 = '\u200B' * 496;
      await box.put('user-1:stop_counts',
          '{"sync_unavailable$fmt496\\ud83d":5,"ok":2}');
      loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.stopCounts, {'ok': 2});
      await box.put('user-1:stop_counts', <String, Object?>{
        '\u{1F142}ync_unavailable${'\u200B' * 494}': 4,
        'sync_unavailable': 8,
      });
      loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.stopCounts, {
        '\u{1F142}ync_unavailable': 4,
        'sync_unavailable': 8,
      });
    } finally {
      await Hive.deleteFromDisk();
      await dir.delete(recursive: true);
    }
  });

  test('dispose review56: shared revive, syncNow hasil, '
      'tengah remote', () async {
    // Jarum review56 #3: dispose atas shared engine tidak
    // boleh meninggalkan engine mati di SyncEngine.shared
    // selamanya — requireSyncEngine fail-closed
    // sync_unavailable sampai DI memasang engine baru
    // (revive). syncNow sesudah dispose mengembalikan
    // hasil error eksplisit, bukan throw (kontrak
    // never-throws; pemanggil unawaited kickFlush aman).
    // Enqueue non-trigger sesudah dispose tetap
    // StateError eksplisit ke pemanggil. Dispose di
    // tengah sync remote berjalan: run selesai+persisten.
    final a = engine(maxAttempts: 1);
    SyncEngine.shared = a;
    try {
      a.dispose();
      expect(SyncEngine.shared, isNull);
      expect(
        () => requireSyncEngine(null),
        throwsA(isA<SyncException>()
            .having((e) => e.code, 'code', 'sync_unavailable')),
      );
      expect(
        () => requireSyncEngine(a),
        throwsA(isA<SyncException>()
            .having((e) => e.code, 'code', 'sync_unavailable')),
      );
      final result = await a.syncNow();
      expect(result.errorCode, 'sync_unavailable');
      expect(result.clean, isFalse);
      await expectLater(
        a.enqueueUpsert(
            collection: 'mylist',
            itemId: 'item-x',
            payload: {'n': 9},
            kickFlush: false),
        throwsStateError,
      );
      // Revive: engine baru dipasang, antrean lama utuh.
      final revived = engine(maxAttempts: 1);
      SyncEngine.shared = revived;
      expect(requireSyncEngine(null), same(revived));
      await revived.enqueueUpsert(
          collection: 'mylist',
          itemId: 'item-r',
          payload: {'n': 1},
          kickFlush: false);
      var loaded = await store.load('user-1');
      expect(loaded.queue.map((m) => m.itemId), ['item-r']);
    } finally {
      SyncEngine.shared = null;
    }
    // Dispose di tengah push remote berjalan.
    final blocking = _BlockingTransport(server);
    final b = SyncEngine(
      transport: blocking,
      store: store,
      gate: () => gate,
      leaseGate: leaseGate,
      mutationIdGenerator: () => 'mut-${++idCounter}',
      sleeper: (d) async => sleeps.add(d),
      random: Random(7),
      maxAttempts: 1,
    );
    final run = b.syncNow();
    await blocking.entered.future;
    b.dispose();
    blocking.release.complete();
    final runResult = await run;
    expect(runResult.errorCode, isNull);
    expect(runResult.pushed, 1);
    final loaded = await store.load('user-1');
    expect(loaded.queue, isEmpty);
    expect(loaded.mirror.keys, contains('mylist/item-r'));
  });

  test('hive box tutup-buka review56 singleton utuh', () async {
    // Jarum review56 #3a: box Hive ditutup lalu dibuka
    // ulang tidak membasi singleton store/kunci Expando —
    // load membuka ulang box, enqueue sesudahnya
    // persisten dan terlihat engine peer.
    final dir = await Directory.systemTemp.createTemp('rb3_s57h');
    Hive.init(dir.path);
    try {
      SyncEngine hiveEngine() => SyncEngine(
            transport: server,
            store: HiveSyncStateStore(),
            gate: () => gate,
            leaseGate: leaseGate,
            mutationIdGenerator: () => 'mut-${++idCounter}',
            sleeper: (d) async => sleeps.add(d),
            random: Random(7),
            maxAttempts: 1,
          );
      final ha = hiveEngine();
      await ha.enqueueUpsert(
          collection: 'mylist',
          itemId: 'item-a',
          payload: {'n': 1},
          kickFlush: false);
      await Hive.box(HiveSyncStateStore.boxName).close();
      final hb = hiveEngine();
      await hb.enqueueUpsert(
          collection: 'mylist',
          itemId: 'item-b',
          payload: {'n': 2},
          kickFlush: false);
      final loaded = await HiveSyncStateStore().load('user-1');
      expect(loaded.queue.map((m) => m.itemId),
          ['item-a', 'item-b']);
      expect(identical(HiveSyncStateStore(), HiveSyncStateStore()),
          isTrue);
    } finally {
      await Hive.deleteFromDisk();
      await dir.delete(recursive: true);
    }
  });

  test('loader tepi bidi/ZWJ/VS/BOM/low-surrogate review57',
      () async {
    // Jarum review57 #2: kontrol arah/format di tepi cap
    // mentah 512/513 dua jalur Hive/JSON. Semua kelas ini
    // dibuang normalisasi (bidi U+202E, ZWJ U+200D, VS
    // U+FE0F, BOM U+FEFF, lone low surrogate) — unit
    // ke-512 hidup sebagai kunci sah, ke-513 membuang
    // seluruh kunci sebelum normalisasi.
    final dir = await Directory.systemTemp.createTemp('rb3_s58');
    Hive.init(dir.path);
    try {
      final box = await Hive.openBox(HiveSyncStateStore.boxName);
      for (final ctrl in ['\u202E', '\u200D', '\uFE0F', '\uFEFF', '\uDC00', '\u2066']) {
        await box.put('user-1:stop_counts', <String, Object?>{
          'sync_unavailable${'\u200B' * 495}$ctrl': 5,
          'ok': 2,
        });
        var loaded = await HiveSyncStateStore().load('user-1');
        expect(loaded.stopCounts, {'sync_unavailable': 5, 'ok': 2},
            reason: 'kontrol ${ctrl.codeUnits} di 512 hidup');
        await box.put('user-1:stop_counts', <String, Object?>{
          'sync_unavailable${'\u200B' * 496}$ctrl': 5,
          'ok': 2,
        });
        loaded = await HiveSyncStateStore().load('user-1');
        expect(loaded.stopCounts, {'ok': 2},
            reason: 'kontrol ${ctrl.codeUnits} di 513 dibuang');
      }
      // Jalur JSON: escape bidi/ZWJ/VS/BOM/low di batas sama.
      final fmt495 = '\u200B' * 495;
      final fmt496 = '\u200B' * 496;
      for (final esc in [r'\u202e', r'\u200d', r'\ufe0f', r'\ufeff', r'\udc00', r'\u2066']) {
        await box.put('user-1:stop_counts',
            '{"sync_unavailable$fmt495$esc":5,"ok":2}');
        var loaded = await HiveSyncStateStore().load('user-1');
        expect(loaded.stopCounts, {'sync_unavailable': 5, 'ok': 2},
            reason: 'JSON $esc di 512 hidup');
        await box.put('user-1:stop_counts',
            '{"sync_unavailable$fmt496$esc":5,"ok":2}');
        loaded = await HiveSyncStateStore().load('user-1');
        expect(loaded.stopCounts, {'ok': 2},
            reason: 'JSON $esc di 513 dibuang');
      }
    } finally {
      await Hive.deleteFromDisk();
      await dir.delete(recursive: true);
    }
  });

  test('revive DI nyata + TOCTOU + dispose ganda review57',
      () async {
    // Jarum review57 #3: sesudah shared dibersihkan, DI
    // memasang engine baru sebagai shared; remote yang
    // masih memegang instance ter-dispose hasil injeksi
    // lama wajib revive ke shared baru, bukan fail-closed
    // selamanya. TOCTOU require->dispose->enqueue:
    // StateError eksplisit, syncNow hasil error. Dispose
    // ganda/bersamaan idempoten.
    final stale = engine(maxAttempts: 1);
    SyncEngine.shared = stale;
    try {
      expect(requireSyncEngine(stale), same(stale));
      stale.dispose();
      stale.dispose();
      expect(SyncEngine.shared, isNull);
      final revived = engine(maxAttempts: 1);
      SyncEngine.shared = revived;
      expect(requireSyncEngine(stale), same(revived),
          reason: 'injeksi basi revive ke shared baru');
      expect(requireSyncEngine(null), same(revived));
      await requireSyncEngine(stale).enqueueUpsert(
          collection: 'mylist',
          itemId: 'item-revive',
          payload: {'n': 1},
          kickFlush: false);
      final loaded = await store.load('user-1');
      expect(loaded.queue.map((m) => m.itemId), ['item-revive']);
      // TOCTOU: require lolos, dispose di antaranya.
      final held = requireSyncEngine(revived);
      revived.dispose();
      revived.dispose();
      await expectLater(
        held.enqueueUpsert(
            collection: 'mylist',
            itemId: 'item-toctou',
            payload: {'n': 2},
            kickFlush: false),
        throwsStateError,
      );
      final result = await held.syncNow();
      expect(result.errorCode, 'sync_unavailable');
      expect(
        () => requireSyncEngine(held),
        throwsA(isA<SyncException>()
            .having((e) => e.code, 'code', 'sync_unavailable')),
      );
    } finally {
      SyncEngine.shared = null;
    }
  });

  test('sink revive + shared berganti dua kali review58', () async {
    // Jarum review58 #2: closure/sink pemegang instance awal
    // ikut revive ke shared hidup; shared berganti dua kali
    // (dispose di antara) selalu resolve yang terakhir hidup;
    // tanpa shared hidup sink fail-closed sync_unavailable,
    // bukan StateError bocor ke pemanggil UI.
    final first = engine(maxAttempts: 1);
    final sink = SyncAccountSink(first);
    SyncEngine.shared = first;
    try {
      first.dispose();
      final second = engine(maxAttempts: 1);
      SyncEngine.shared = second;
      var flush = await sink.refresh();
      expect(flush.errorCode, isNull,
          reason: 'sink revive ke shared kedua');
      second.dispose();
      expect(SyncEngine.shared, isNull);
      flush = await sink.refresh();
      expect(flush.errorCode, 'sync_unavailable',
          reason: 'tanpa shared hidup fail-closed eksplisit');
      final third = engine(maxAttempts: 1);
      SyncEngine.shared = third;
      flush = await sink.refresh();
      expect(flush.errorCode, isNull,
          reason: 'sink revive ke shared ketiga');
      await sink.enqueueTombstone('mylist', 'item-sink-revive');
      final loaded = await store.load('user-1');
      expect(loaded.queue.map((m) => m.itemId),
          contains('item-sink-revive'));
    } finally {
      SyncEngine.shared = null;
    }
  });

  test('re-register injector sesudah dispose review58', () async {
    // Jarum review58 #2: sl<SyncEngine>() tidak boleh
    // mengembalikan instance ter-dispose selamanya;
    // reregister mengganti singleton + shared, dua kali.
    final first = engine(maxAttempts: 1);
    installSharedSyncEngine(first);
    sl.registerSingleton<SyncEngine>(first);
    try {
      first.dispose();
      final second = engine(maxAttempts: 1);
      await reregisterSyncEngine(second);
      expect(sl<SyncEngine>(), same(second));
      expect(SyncEngine.shared, same(second));
      expect(requireSyncEngine(first), same(second));
      second.dispose();
      final third = engine(maxAttempts: 1);
      await reregisterSyncEngine(third);
      expect(sl<SyncEngine>(), same(third));
      expect(SyncEngine.shared, same(third));
      // Engine ter-dispose tidak bisa dipasang ulang.
      expect(() => installSharedSyncEngine(first),
          throwsA(isA<SyncException>()));
      expect(SyncEngine.shared, same(third));
    } finally {
      if (sl.isRegistered<SyncEngine>()) {
        await sl.unregister<SyncEngine>();
      }
      SyncEngine.shared = null;
    }
  });

  test('desync dua pintu install vs reregister review59', () async {
    // Jarum review59 #2: sesudah DI mendaftarkan hook,
    // installSharedSyncEngine langsung (pintu pertama) wajib
    // menyinkronkan GetIt juga — shared != sl adalah desync
    // dua engine hidup. Re-register instance sama/ter-dispose
    // dan dispose sesudah register lalu trigger dipin.
    // Hook dari test re-register sebelumnya dibersihkan
    // agar urutan test tidak menentukan keadaan awal.
    registerSharedSyncInstallHook(null);
    final first = engine(maxAttempts: 1);
    installSharedSyncEngine(first);
    sl.registerSingleton<SyncEngine>(first);
    try {
      first.dispose();
      final second = engine(maxAttempts: 1);
      await reregisterSyncEngine(second);
      expect(sl<SyncEngine>(), same(second));
      // Pintu langsung sesudah hook DI terdaftar.
      final third = engine(maxAttempts: 1);
      installSharedSyncEngine(third);
      expect(SyncEngine.shared, same(third));
      expect(sl<SyncEngine>(), same(third),
          reason: 'install langsung tidak boleh desync GetIt');
      // Re-register instance yang sama: no-op sinkron.
      await reregisterSyncEngine(third);
      expect(sl<SyncEngine>(), same(third));
      expect(SyncEngine.shared, same(third));
      // Re-register instance ter-dispose ditolak, keadaan utuh.
      await expectLater(
        reregisterSyncEngine(first),
        throwsA(isA<SyncException>()
            .having((e) => e.code, 'code', 'sync_unavailable')),
      );
      expect(sl<SyncEngine>(), same(third));
      expect(SyncEngine.shared, same(third));
      // Dispose sesudah register lalu trigger: shared kosong,
      // resolve fail-closed, bukan StateError bocor.
      third.dispose();
      expect(SyncEngine.shared, isNull);
      expect(liveSyncEngineOrNull(third), isNull);
      expect(
        () => requireSyncEngine(sl<SyncEngine>()),
        throwsA(isA<SyncException>()
            .having((e) => e.code, 'code', 'sync_unavailable')),
      );
      final sink = SyncAccountSink(third);
      final flush = await sink.refresh();
      expect(flush.errorCode, 'sync_unavailable');
      // Dua re-register bersamaan: yang terakhir menang di
      // kedua pintu, tidak ada keadaan campur.
      final fourth = engine(maxAttempts: 1);
      final fifth = engine(maxAttempts: 1);
      await Future.wait([
        reregisterSyncEngine(fourth),
        reregisterSyncEngine(fifth),
      ]);
      expect(SyncEngine.shared, same(fifth));
      expect(sl<SyncEngine>(), same(fifth));
    } finally {
      registerSharedSyncInstallHook(null);
      if (sl.isRegistered<SyncEngine>()) {
        await sl.unregister<SyncEngine>();
      }
      SyncEngine.shared = null;
    }
  });

  test('sink TOCTOU dispose tengah enqueue revive review59',
      () async {
    // Jarum review59 #2: dispose di antara resolve sink dan
    // enqueue (callback collectionEnabled) tidak boleh
    // membocorkan StateError — sink resolve ulang ke shared
    // revive dan mengantre di sana; tanpa revive hasil
    // SyncException sync_unavailable bernama.
    late SyncEngine first;
    var armed = true;
    first = SyncEngine(
      transport: server,
      store: store,
      gate: () => gate,
      leaseGate: leaseGate,
      collectionEnabled: (collection) {
        if (armed) {
          armed = false;
          first.dispose();
          installSharedSyncEngine(engine(maxAttempts: 1));
        }
        return true;
      },
      maxAttempts: 1,
    );
    SyncEngine.shared = first;
    try {
      final sink = SyncAccountSink(first);
      await sink.enqueueTombstone('mylist', 'item-toctou-revive');
      final loaded = await store.load('user-1');
      expect(loaded.queue.map((m) => m.itemId),
          contains('item-toctou-revive'));
      // Tanpa revive: dispose tengah enqueue, shared kosong.
      late SyncEngine doomed;
      var armed2 = true;
      doomed = SyncEngine(
        transport: server,
        store: store,
        gate: () => gate,
        leaseGate: leaseGate,
        collectionEnabled: (collection) {
          if (armed2) {
            armed2 = false;
            doomed.dispose();
          }
          return true;
        },
        maxAttempts: 1,
      );
      SyncEngine.shared = doomed;
      final sink2 = SyncAccountSink(doomed);
      await expectLater(
        sink2.enqueueTombstone('mylist', 'item-toctou-dead'),
        throwsA(isA<SyncException>()
            .having((e) => e.code, 'code', 'sync_unavailable')),
      );
    } finally {
      registerSharedSyncInstallHook(null);
      if (sl.isRegistered<SyncEngine>()) {
        await sl.unregister<SyncEngine>();
      }
      SyncEngine.shared = null;
    }
  });

  test('hook install kedua tidak menimpa pertama review60',
      () async {
    // Jarum review60 #2: pendaftar kedua (gabung AY
    // injector) tidak boleh menimpa hook DI — semua hook
    // dipanggil urutan daftar, daftar ulang hook sama
    // dedupe, hook melempar tidak menghentikan hook lain
    // dan shared/GetIt tetap sinkron pada fresh.
    registerSharedSyncInstallHook(null);
    final calls = <String>[];
    void hookA(SyncEngine e) => calls.add('a');
    void hookB(SyncEngine e) => calls.add('b');
    registerSharedSyncInstallHook(hookA);
    registerSharedSyncInstallHook(hookB);
    registerSharedSyncInstallHook(hookA);
    try {
      final first = engine(maxAttempts: 1);
      installSharedSyncEngine(first);
      expect(calls, ['a', 'b'],
          reason: 'kedua hook dipanggil, hookA sekali');
      expect(SyncEngine.shared, same(first));
      // Hook melempar di tengah daftar: hook sesudahnya
      // tetap jalan, error diteruskan ke pemanggil, dan
      // shared tetap fresh (bukan keadaan campur).
      registerSharedSyncInstallHook(null);
      calls.clear();
      void hookThrow(SyncEngine e) =>
          throw StateError('hook uji melempar');
      registerSharedSyncInstallHook(hookA);
      registerSharedSyncInstallHook(hookThrow);
      registerSharedSyncInstallHook(hookB);
      final second = engine(maxAttempts: 1);
      expect(() => installSharedSyncEngine(second),
          throwsA(isA<StateError>()));
      expect(calls, ['a', 'b'],
          reason: 'hook sesudah yang melempar tetap dipanggil');
      expect(SyncEngine.shared, same(second),
          reason: 'shared fresh walau satu hook melempar');
      // Dengan hook injector DI terdaftar lebih dulu,
      // hook asing yang melempar tidak mendesync GetIt.
      registerSharedSyncInstallHook(null);
      await reregisterSyncEngine(second);
      expect(sl<SyncEngine>(), same(second));
      registerSharedSyncInstallHook(hookThrow);
      final third = engine(maxAttempts: 1);
      expect(() => installSharedSyncEngine(third),
          throwsA(isA<StateError>()));
      expect(SyncEngine.shared, same(third));
      expect(sl<SyncEngine>(), same(third),
          reason: 'GetIt sinkron walau hook asing melempar');
    } finally {
      registerSharedSyncInstallHook(null);
      if (sl.isRegistered<SyncEngine>()) {
        await sl.unregister<SyncEngine>();
      }
      SyncEngine.shared = null;
    }
  });

  test('sink retry revive dispose lagi + parsial tidak dobel '
      'review60', () async {
    // Jarum review60 #2: revive lalu dispose lagi tengah
    // retry = SyncException sync_unavailable bernama,
    // bukan StateError kedua bocor; enqueue yang gagal
    // parsial (save StateError sesudah antre in-memory)
    // tidak dobel saat retry pada revive.
    registerSharedSyncInstallHook(null);
    try {
      late SyncEngine first;
      late SyncEngine revived;
      var armedFirst = true;
      var armedRevived = true;
      revived = SyncEngine(
        transport: server,
        store: store,
        gate: () => gate,
        leaseGate: leaseGate,
        collectionEnabled: (collection) {
          if (armedRevived) {
            armedRevived = false;
            revived.dispose();
          }
          return true;
        },
        maxAttempts: 1,
      );
      first = SyncEngine(
        transport: server,
        store: store,
        gate: () => gate,
        leaseGate: leaseGate,
        collectionEnabled: (collection) {
          if (armedFirst) {
            armedFirst = false;
            first.dispose();
            installSharedSyncEngine(revived);
          }
          return true;
        },
        maxAttempts: 1,
      );
      SyncEngine.shared = first;
      final sink = SyncAccountSink(first);
      await expectLater(
        sink.enqueueTombstone('mylist', 'item-retry-dead'),
        throwsA(isA<SyncException>()
            .having((e) => e.code, 'code', 'sync_unavailable')),
        reason: 'StateError kedua bernama, tidak bocor',
      );
      final afterDead = await store.load('user-1');
      expect(
        afterDead.queue
            .where((m) => m.itemId == 'item-retry-dead'),
        isEmpty,
        reason: 'enqueue ditolak pintu disposed tidak terantre',
      );
      // Parsial: save gagal StateError sesudah mutasi
      // masuk antre in-memory; retry revive antre tepat
      // satu entri (coalesce kunci sama), bukan dobel.
      final flaky = _FlakyStore();
      final flakyFirst = SyncEngine(
        transport: server,
        store: flaky,
        gate: () => gate,
        leaseGate: leaseGate,
        maxAttempts: 1,
      );
      SyncEngine.shared = flakyFirst;
      flaky.failNextSave = true;
      final sink2 = SyncAccountSink(flakyFirst);
      await sink2.enqueueTombstone('mylist', 'item-partial');
      final loaded = await flaky.inner.load('user-1');
      expect(
        loaded.queue.where((m) => m.itemId == 'item-partial'),
        hasLength(1),
        reason: 'retry parsial tepat satu entri antre',
      );
    } finally {
      registerSharedSyncInstallHook(null);
      if (sl.isRegistered<SyncEngine>()) {
        await sl.unregister<SyncEngine>();
      }
      SyncEngine.shared = null;
    }
  });

  test('hook daftar tengah install + sink revive dua kali '
      'review61', () async {
    // Jarum review61 #2: hook yang mendaftar hook lain
    // tengah install (gabung injector AY) wajib dipanggil
    // pada install yang sama; null tengah install
    // membersihkan sisa daftar lama tetapi hook yang
    // didaftarkan sesudahnya tetap dipanggil; hook
    // melempar + null bersamaan tidak mendesync.
    registerSharedSyncInstallHook(null);
    final calls = <String>[];
    void hookB(SyncEngine e) => calls.add('b');
    void hookA(SyncEngine e) {
      calls.add('a');
      registerSharedSyncInstallHook(hookB);
    }
    registerSharedSyncInstallHook(hookA);
    try {
      installSharedSyncEngine(engine(maxAttempts: 1));
      expect(calls, ['a', 'b'],
          reason: 'hook daftar tengah install dipanggil');
      registerSharedSyncInstallHook(null);
      calls.clear();
      void hookD(SyncEngine e) => calls.add('d');
      void hookC(SyncEngine e) {
        calls.add('c');
        registerSharedSyncInstallHook(null);
        registerSharedSyncInstallHook(hookD);
      }
      void hookE(SyncEngine e) => calls.add('e');
      registerSharedSyncInstallHook(hookC);
      registerSharedSyncInstallHook(hookE);
      installSharedSyncEngine(engine(maxAttempts: 1));
      expect(calls, ['c', 'd'],
          reason: 'null tengah install bersihkan sisa lama, '
              'hook sesudah null tetap dipanggil');
      // Melempar + null bersamaan: error pertama tetap
      // diteruskan, hook sesudah null tetap jalan.
      registerSharedSyncInstallHook(null);
      calls.clear();
      void hookLate(SyncEngine e) => calls.add('late');
      void hookThrowClear(SyncEngine e) {
        registerSharedSyncInstallHook(null);
        registerSharedSyncInstallHook(hookLate);
        throw StateError('hook uji melempar+null');
      }
      registerSharedSyncInstallHook(hookThrowClear);
      registerSharedSyncInstallHook(hookE);
      expect(() => installSharedSyncEngine(engine(maxAttempts: 1)),
          throwsA(isA<StateError>()));
      expect(calls, ['late'],
          reason: 'hook sesudah throw+null tetap dipanggil, '
              'sisa lama terbersihkan');
      // Sink revive dua kali: revive pertama mati tengah
      // retry, revive kedua hidup terpasang — enqueue
      // wajib mendarat di revive kedua tepat satu entri.
      registerSharedSyncInstallHook(null);
      late SyncEngine first;
      late SyncEngine revived1;
      late SyncEngine revived2;
      var armedFirst = true;
      var armedRevived1 = true;
      revived2 = SyncEngine(
        transport: server,
        store: store,
        gate: () => gate,
        leaseGate: leaseGate,
        maxAttempts: 1,
      );
      revived1 = SyncEngine(
        transport: server,
        store: store,
        gate: () => gate,
        leaseGate: leaseGate,
        collectionEnabled: (collection) {
          if (armedRevived1) {
            armedRevived1 = false;
            revived1.dispose();
            installSharedSyncEngine(revived2);
          }
          return true;
        },
        maxAttempts: 1,
      );
      first = SyncEngine(
        transport: server,
        store: store,
        gate: () => gate,
        leaseGate: leaseGate,
        collectionEnabled: (collection) {
          if (armedFirst) {
            armedFirst = false;
            first.dispose();
            installSharedSyncEngine(revived1);
          }
          return true;
        },
        maxAttempts: 1,
      );
      SyncEngine.shared = first;
      final sink = SyncAccountSink(first);
      await sink.enqueueTombstone('mylist', 'item-revive-twice');
      final loaded = await store.load('user-1');
      expect(
        loaded.queue
            .where((m) => m.itemId == 'item-revive-twice'),
        hasLength(1),
        reason: 'revive kedua menampung enqueue tepat satu',
      );
    } finally {
      registerSharedSyncInstallHook(null);
      if (sl.isRegistered<SyncEngine>()) {
        await sl.unregister<SyncEngine>();
      }
      SyncEngine.shared = null;
    }
  });

  test('hook injector nyata urutan dedupe reentrancy + sink '
      'batas3 review62', () async {
    // Jarum review62 #2: hook gaya-AY terdaftar sebelum
    // hook injector DI nyata (reregister) — urutan daftar
    // pertama dipertahankan, daftar ulang keduanya dedupe,
    // GetIt sinkron; kombinasi daftar+null+throw satu
    // install urutan persis; install reentrancy dari dalam
    // hook tidak mendesync hook berikutnya/shared; sink
    // hitung percobaan persis batas 3, revive ketiga
    // ditolak bernama; dispose saat op sink jalan.
    registerSharedSyncInstallHook(null);
    final calls = <String>[];
    void hookAy(SyncEngine e) => calls.add('ay');
    registerSharedSyncInstallHook(hookAy);
    try {
      final first = engine(maxAttempts: 1);
      await reregisterSyncEngine(first);
      expect(calls, ['ay']);
      expect(sl<SyncEngine>(), same(first));
      // Daftar ulang hook AY + reregister (hook DI sama):
      // dedupe keduanya, urutan ay lalu DI tetap.
      registerSharedSyncInstallHook(hookAy);
      final second = engine(maxAttempts: 1);
      await reregisterSyncEngine(second);
      expect(calls, ['ay', 'ay'],
          reason: 'hook AY sekali per install walau daftar ulang');
      expect(sl<SyncEngine>(), same(second));
      expect(SyncEngine.shared, same(second));
      // Kombinasi daftar + null + throw satu install.
      registerSharedSyncInstallHook(null);
      calls.clear();
      void hookB(SyncEngine e) => calls.add('b');
      void hookC(SyncEngine e) => calls.add('c');
      void hookD(SyncEngine e) => calls.add('d');
      void hookA(SyncEngine e) {
        calls.add('a');
        registerSharedSyncInstallHook(hookB);
        registerSharedSyncInstallHook(null);
        registerSharedSyncInstallHook(hookC);
        throw StateError('hook uji daftar+null+throw');
      }

      registerSharedSyncInstallHook(hookA);
      registerSharedSyncInstallHook(hookD);
      expect(() => installSharedSyncEngine(engine(maxAttempts: 1)),
          throwsA(isA<StateError>()));
      expect(calls, ['a', 'c'],
          reason: 'b/d terbersihkan null, c sesudah null jalan');
      calls.clear();
      installSharedSyncEngine(engine(maxAttempts: 1));
      expect(calls, ['c'],
          reason: 'install berikut hanya hook sesudah null');
      // Reentrancy: hook memasang engine lain tengah
      // install — hook berikutnya wajib menerima engine
      // akhir yang sama dengan shared, bukan yang basi.
      registerSharedSyncInstallHook(null);
      calls.clear();
      final seen = <SyncEngine>[];
      late SyncEngine outer;
      late SyncEngine inner;
      var reentered = false;
      void hookReenter(SyncEngine e) {
        calls.add('reenter');
        if (!reentered) {
          reentered = true;
          installSharedSyncEngine(inner);
        }
      }

      void hookSeen(SyncEngine e) {
        calls.add('seen');
        seen.add(e);
      }

      outer = engine(maxAttempts: 1);
      inner = engine(maxAttempts: 1);
      registerSharedSyncInstallHook(hookReenter);
      registerSharedSyncInstallHook(hookSeen);
      final installed = installSharedSyncEngine(outer);
      expect(SyncEngine.shared, same(inner));
      expect(installed, same(inner),
          reason: 'install reentrancy hasil akhir inner');
      expect(seen.last, same(inner),
          reason: 'hook terakhir menerima engine akhir');
      // Sink batas 3 persis: tiga percobaan gagal, revive
      // ketiga hidup tetapi ditolak bernama, nol antre.
      registerSharedSyncInstallHook(null);
      final attempts = <String>[];
      late SyncEngine e1;
      late SyncEngine e2;
      late SyncEngine e3;
      final e4 = engine(maxAttempts: 1);
      SyncEngine chain(String name, SyncEngine? next) {
        late SyncEngine self;
        var armed = true;
        self = SyncEngine(
          transport: server,
          store: store,
          gate: () => gate,
          leaseGate: leaseGate,
          collectionEnabled: (collection) {
            if (armed) {
              armed = false;
              attempts.add(name);
              self.dispose();
              if (next != null) installSharedSyncEngine(next);
            }
            return true;
          },
          maxAttempts: 1,
        );
        return self;
      }

      e3 = chain('e3', e4);
      e2 = chain('e2', e3);
      e1 = chain('e1', e2);
      SyncEngine.shared = e1;
      final sink = SyncAccountSink(e1);
      await expectLater(
        sink.enqueueTombstone('mylist', 'item-bound3'),
        throwsA(isA<SyncException>()
            .having((e) => e.code, 'code', 'sync_unavailable')),
        reason: 'revive ketiga ditolak bernama sesudah batas 3',
      );
      expect(attempts, ['e1', 'e2', 'e3'],
          reason: 'hitung percobaan persis batas 3');
      final afterBound = await store.load('user-1');
      expect(
        afterBound.queue.where((m) => m.itemId == 'item-bound3'),
        isEmpty,
      );
      // Dispose saat op sink sudah jalan + revive
      // terpasang: op awal selesai tepat satu entri.
      final running = engine(maxAttempts: 1);
      SyncEngine.shared = running;
      final sink2 = SyncAccountSink(running);
      final inFlight =
          sink2.enqueueTombstone('mylist', 'item-dispose-running');
      running.dispose();
      installSharedSyncEngine(engine(maxAttempts: 1));
      await inFlight;
      final loaded = await store.load('user-1');
      expect(
        loaded.queue
            .where((m) => m.itemId == 'item-dispose-running'),
        hasLength(1),
      );
    } finally {
      registerSharedSyncInstallHook(null);
      if (sl.isRegistered<SyncEngine>()) {
        await sl.unregister<SyncEngine>();
      }
      SyncEngine.shared = null;
    }
  });

  test('hook pending reentrancy throw daftar null batas3 '
      'review63', () async {
    // Jarum review63 #2: pending reentrancy tidak terbuang
    // saat hook lain melempar pada putaran ber-pending —
    // error pertama tetap diteruskan sesudah pending
    // terpasang dan hook menerima engine akhir; daftar/
    // null tengah putaran pending urutan persis;
    // reentrancy berantai mendekati batas 3 fail-closed
    // bernama, engine keempat tidak terpasang. Injector
    // AY nyata belum gabung stack (unit saja, dinyatakan).
    registerSharedSyncInstallHook(null);
    try {
      // Pending + throw: inner tetap terpasang.
      final seen = <SyncEngine>[];
      late SyncEngine outer;
      late SyncEngine inner;
      var reentered = false;
      void hookReenter(SyncEngine e) {
        if (!reentered) {
          reentered = true;
          installSharedSyncEngine(inner);
        }
      }

      void hookThrowOuter(SyncEngine e) {
        if (identical(e, outer)) {
          throw StateError('hook uji throw ber-pending');
        }
      }

      void hookSeen(SyncEngine e) => seen.add(e);
      outer = engine(maxAttempts: 1);
      inner = engine(maxAttempts: 1);
      registerSharedSyncInstallHook(hookReenter);
      registerSharedSyncInstallHook(hookThrowOuter);
      registerSharedSyncInstallHook(hookSeen);
      expect(() => installSharedSyncEngine(outer),
          throwsA(isA<StateError>()));
      expect(SyncEngine.shared, same(inner),
          reason: 'pending inner tidak terbuang saat throw');
      expect(seen.last, same(inner),
          reason: 'hook terakhir menerima engine akhir');
      // Daftar tengah pending: hook baru menerima putaran
      // luar (daftar hidup) lalu putaran pending inner.
      registerSharedSyncInstallHook(null);
      final lateSeen = <SyncEngine>[];
      late SyncEngine outer2;
      late SyncEngine inner2;
      var reentered2 = false;
      void hookLate(SyncEngine e) => lateSeen.add(e);
      void hookRegisterReenter(SyncEngine e) {
        if (!reentered2) {
          reentered2 = true;
          registerSharedSyncInstallHook(hookLate);
          installSharedSyncEngine(inner2);
        }
      }

      outer2 = engine(maxAttempts: 1);
      inner2 = engine(maxAttempts: 1);
      registerSharedSyncInstallHook(hookRegisterReenter);
      installSharedSyncEngine(outer2);
      expect(lateSeen, [outer2, inner2],
          reason: 'daftar tengah pending: luar lalu inner');
      expect(SyncEngine.shared, same(inner2));
      // Null tengah pending: hook lama tidak menerima
      // inner, hook sesudah null menerima luar lalu inner.
      registerSharedSyncInstallHook(null);
      final oldSeen = <SyncEngine>[];
      final afterNullSeen = <SyncEngine>[];
      late SyncEngine outer3;
      late SyncEngine inner3;
      var reentered3 = false;
      void hookOld(SyncEngine e) => oldSeen.add(e);
      void hookAfterNull(SyncEngine e) => afterNullSeen.add(e);
      void hookNullReenter(SyncEngine e) {
        if (!reentered3) {
          reentered3 = true;
          registerSharedSyncInstallHook(null);
          registerSharedSyncInstallHook(hookAfterNull);
          installSharedSyncEngine(inner3);
        }
      }

      outer3 = engine(maxAttempts: 1);
      inner3 = engine(maxAttempts: 1);
      registerSharedSyncInstallHook(hookNullReenter);
      registerSharedSyncInstallHook(hookOld);
      installSharedSyncEngine(outer3);
      expect(oldSeen, isEmpty,
          reason: 'null tengah pending membersihkan hook lama');
      expect(afterNullSeen, [outer3, inner3],
          reason: 'hook sesudah null: luar lalu inner');
      expect(SyncEngine.shared, same(inner3));
      // Berantai mendekati batas 3: e1->e2->e3 terpasang,
      // e4 ditolak bernama, shared tetap e3.
      registerSharedSyncInstallHook(null);
      final chainSeen = <SyncEngine>[];
      final e1 = engine(maxAttempts: 1);
      final e2 = engine(maxAttempts: 1);
      final e3 = engine(maxAttempts: 1);
      final e4 = engine(maxAttempts: 1);
      final nextOf = <SyncEngine, SyncEngine>{
        e1: e2,
        e2: e3,
        e3: e4,
      };
      void hookChain(SyncEngine e) {
        chainSeen.add(e);
        final next = nextOf[e];
        if (next != null) installSharedSyncEngine(next);
      }

      registerSharedSyncInstallHook(hookChain);
      expect(
        () => installSharedSyncEngine(e1),
        throwsA(isA<SyncException>()
            .having((e) => e.code, 'code', 'sync_unavailable')),
        reason: 'reentrancy melewati batas 3 fail-closed',
      );
      expect(chainSeen, [e1, e2, e3],
          reason: 'tiga putaran persis, e4 tidak terpasang');
      expect(SyncEngine.shared, same(e3));
    } finally {
      registerSharedSyncInstallHook(null);
      if (sl.isRegistered<SyncEngine>()) {
        await sl.unregister<SyncEngine>();
      }
      SyncEngine.shared = null;
    }
  });

  test('hook pending throw se-hook daftar-throw disposed '
      'review64', () async {
    // Jarum review64 #2: pending dipasang hook yang sama
    // lalu hook itu melempar (pending tetap terpasang,
    // error diteruskan); dua pending satu putaran =
    // terakhir menang, yang pertama tidak pernah shared
    // (dinyatakan); hook mendaftar hook baru lalu
    // melempar (hook baru tetap dipanggil putaran sama);
    // install disposed dari dalam hook fail-closed
    // sync_unavailable, hook lain tetap dipanggil,
    // shared tetap luar; error putaran pending tidak
    // menimpa error pertama. Injector AY nyata belum
    // gabung stack (unit saja, dinyatakan).
    registerSharedSyncInstallHook(null);
    try {
      // Install + throw se-hook: pending tetap terpasang.
      final seen = <SyncEngine>[];
      late SyncEngine outer;
      late SyncEngine inner;
      var reentered = false;
      void hookInstallThrow(SyncEngine e) {
        if (!reentered) {
          reentered = true;
          installSharedSyncEngine(inner);
          throw StateError('hook uji install lalu throw');
        }
      }

      void hookSeen(SyncEngine e) => seen.add(e);
      outer = engine(maxAttempts: 1);
      inner = engine(maxAttempts: 1);
      registerSharedSyncInstallHook(hookInstallThrow);
      registerSharedSyncInstallHook(hookSeen);
      expect(() => installSharedSyncEngine(outer),
          throwsA(isA<StateError>()));
      expect(SyncEngine.shared, same(inner),
          reason: 'pending se-hook throw tidak terbuang');
      expect(seen, [outer, inner]);
      // Dua pending satu putaran: terakhir menang.
      registerSharedSyncInstallHook(null);
      final seen2 = <SyncEngine>[];
      late SyncEngine first;
      late SyncEngine second;
      var reentered2 = false;
      void hookTwoPending(SyncEngine e) {
        seen2.add(e);
        if (!reentered2) {
          reentered2 = true;
          installSharedSyncEngine(first);
          installSharedSyncEngine(second);
        }
      }

      final outer2 = engine(maxAttempts: 1);
      first = engine(maxAttempts: 1);
      second = engine(maxAttempts: 1);
      registerSharedSyncInstallHook(hookTwoPending);
      installSharedSyncEngine(outer2);
      expect(SyncEngine.shared, same(second),
          reason: 'pending terakhir satu putaran menang');
      expect(seen2, [outer2, second],
          reason: 'pending pertama tidak pernah shared');
      // Daftar hook baru lalu throw: hook baru dipanggil.
      registerSharedSyncInstallHook(null);
      final lateSeen = <SyncEngine>[];
      void hookLate(SyncEngine e) => lateSeen.add(e);
      var registered = false;
      void hookRegisterThrow(SyncEngine e) {
        if (!registered) {
          registered = true;
          registerSharedSyncInstallHook(hookLate);
          throw StateError('hook uji daftar lalu throw');
        }
      }

      final outer3 = engine(maxAttempts: 1);
      registerSharedSyncInstallHook(hookRegisterThrow);
      expect(() => installSharedSyncEngine(outer3),
          throwsA(isA<StateError>()));
      expect(lateSeen, [outer3],
          reason: 'hook baru tetap dipanggil walau throw');
      expect(SyncEngine.shared, same(outer3));
      // Install disposed dari hook: fail-closed bernama.
      registerSharedSyncInstallHook(null);
      final seen4 = <SyncEngine>[];
      late SyncEngine dead;
      var triedDead = false;
      void hookDead(SyncEngine e) {
        if (!triedDead) {
          triedDead = true;
          installSharedSyncEngine(dead);
        }
      }

      void hookSeen4(SyncEngine e) => seen4.add(e);
      final outer4 = engine(maxAttempts: 1);
      dead = engine(maxAttempts: 1);
      dead.dispose();
      registerSharedSyncInstallHook(hookDead);
      registerSharedSyncInstallHook(hookSeen4);
      expect(
        () => installSharedSyncEngine(outer4),
        throwsA(isA<SyncException>()
            .having((e) => e.code, 'code', 'sync_unavailable')),
        reason: 'install disposed dari hook fail-closed',
      );
      expect(seen4, [outer4],
          reason: 'hook lain tetap dipanggil');
      expect(SyncEngine.shared, same(outer4));
      // Error putaran pending tidak menimpa error pertama.
      registerSharedSyncInstallHook(null);
      late SyncEngine outer5;
      late SyncEngine inner5;
      var reentered5 = false;
      void hookFirstThrow(SyncEngine e) {
        if (!reentered5) {
          reentered5 = true;
          installSharedSyncEngine(inner5);
          throw StateError('error pertama');
        }
        throw StateError('error pending');
      }

      outer5 = engine(maxAttempts: 1);
      inner5 = engine(maxAttempts: 1);
      registerSharedSyncInstallHook(hookFirstThrow);
      expect(
        () => installSharedSyncEngine(outer5),
        throwsA(isA<StateError>().having(
            (e) => e.message, 'message', 'error pertama')),
        reason: 'error pertama diteruskan, bukan pending',
      );
      expect(SyncEngine.shared, same(inner5));
    } finally {
      registerSharedSyncInstallHook(null);
      if (sl.isRegistered<SyncEngine>()) {
        await sl.unregister<SyncEngine>();
      }
      SyncEngine.shared = null;
    }
  });

  test('hook dispose terpasang pending identik pending '
      'dispose siklus66', () async {
    // Siklus66 audit kategori sync/offline: hook yang
    // men-dispose engine yang baru terpasang tidak boleh
    // meninggalkan shared menunjuk engine mati sambil
    // install melaporkan sukses; pending yang identik
    // dengan engine terpasang adalah no-op (bukan
    // menghabiskan batas 3 putaran lalu fail-closed);
    // pending yang di-dispose sesudah diantrekan tetap
    // fail-closed dan shared tetap engine luar.
    registerSharedSyncInstallHook(null);
    try {
      // Hook dispose engine terpasang: fail-closed bernama,
      // shared dibersihkan, hook lain tetap dipanggil.
      final seen = <SyncEngine>[];
      void hookDispose(SyncEngine e) => e.dispose();
      void hookSeen(SyncEngine e) => seen.add(e);
      final outer = engine(maxAttempts: 1);
      registerSharedSyncInstallHook(hookDispose);
      registerSharedSyncInstallHook(hookSeen);
      expect(
        () => installSharedSyncEngine(outer),
        throwsA(isA<SyncException>()
            .having((e) => e.code, 'code', 'sync_unavailable')),
        reason: 'dispose di hook fail-closed bernama',
      );
      expect(seen, [outer], reason: 'hook lain tetap dipanggil');
      expect(SyncEngine.shared, isNull,
          reason: 'shared tidak menunjuk engine mati');
      // Pending identik: no-op, hook dipanggil sekali.
      registerSharedSyncInstallHook(null);
      final seen2 = <SyncEngine>[];
      void hookSelf(SyncEngine e) {
        seen2.add(e);
        installSharedSyncEngine(e);
      }

      final outer2 = engine(maxAttempts: 1);
      registerSharedSyncInstallHook(hookSelf);
      expect(installSharedSyncEngine(outer2), same(outer2));
      expect(seen2, [outer2],
          reason: 'pending identik tidak putaran ulang');
      expect(SyncEngine.shared, same(outer2));
      // Pending di-dispose sesudah antre: fail-closed,
      // shared tetap luar.
      registerSharedSyncInstallHook(null);
      late SyncEngine inner3;
      var queued = false;
      void hookQueueDispose(SyncEngine e) {
        if (!queued) {
          queued = true;
          installSharedSyncEngine(inner3);
          inner3.dispose();
        }
      }

      final outer3 = engine(maxAttempts: 1);
      inner3 = engine(maxAttempts: 1);
      registerSharedSyncInstallHook(hookQueueDispose);
      expect(
        () => installSharedSyncEngine(outer3),
        throwsA(isA<SyncException>()
            .having((e) => e.code, 'code', 'sync_unavailable')),
        reason: 'pending ter-dispose fail-closed',
      );
      expect(SyncEngine.shared, same(outer3));
    } finally {
      registerSharedSyncInstallHook(null);
      if (sl.isRegistered<SyncEngine>()) {
        await sl.unregister<SyncEngine>();
      }
      SyncEngine.shared = null;
    }
  });

  test('hook dispose pending hidup flood registrasi '
      'siklus67', () async {
    // Siklus67 audit kategori sync/offline lapis berikut
    // siklus66: (1) hook men-dispose engine terpasang
    // sekaligus mengantre pending hidup — keadaan akhir
    // shared = pending hidup dan hook tersinkron padanya,
    // jadi install sukses mengembalikan pending, bukan
    // fail-closed padahal keadaan akhir benar; error hook
    // NYATA tetap menang (pin review63). (2) Flood
    // registrasi hook tengah install (closure beda terus)
    // berbatas: install tidak berputar tanpa henti,
    // fail-closed bernama sesudah batas. (3) Pin: pending
    // yang di-dispose hook pada putaran kedua tetap
    // fail-closed dan shared dibersihkan.
    registerSharedSyncInstallHook(null);
    try {
      // (1) Dispose + pending hidup: sukses, shared pending.
      late SyncEngine inner;
      var queued = false;
      final seen = <SyncEngine>[];
      void hookDisposeQueue(SyncEngine e) {
        seen.add(e);
        if (!queued) {
          queued = true;
          e.dispose();
          installSharedSyncEngine(inner);
        }
      }

      final outer = engine(maxAttempts: 1);
      inner = engine(maxAttempts: 1);
      registerSharedSyncInstallHook(hookDisposeQueue);
      expect(installSharedSyncEngine(outer), same(inner),
          reason: 'pending hidup menggantikan ter-dispose');
      expect(SyncEngine.shared, same(inner));
      expect(seen, [outer, inner],
          reason: 'hook melihat engine akhir = shared');
      // Pin review63: error hook nyata + pending hidup,
      // error pertama tetap diteruskan.
      registerSharedSyncInstallHook(null);
      late SyncEngine inner2;
      var queued2 = false;
      void hookThrowQueue(SyncEngine e) {
        if (!queued2) {
          queued2 = true;
          installSharedSyncEngine(inner2);
          throw StateError('hook nyata');
        }
      }

      final outer2 = engine(maxAttempts: 1);
      inner2 = engine(maxAttempts: 1);
      registerSharedSyncInstallHook(hookThrowQueue);
      expect(() => installSharedSyncEngine(outer2),
          throwsA(isA<StateError>()),
          reason: 'error hook nyata menang atas pending');
      expect(SyncEngine.shared, same(inner2));
      // (2) Flood registrasi tengah install berbatas.
      registerSharedSyncInstallHook(null);
      var registered = 0;
      var called = 0;
      void registerChain() {
        if (registered >= 200) return;
        registered++;
        registerSharedSyncInstallHook((SyncEngine e) {
          called++;
          registerChain();
        });
      }

      registerSharedSyncInstallHook((SyncEngine e) {
        called++;
        registerChain();
      });
      final outer3 = engine(maxAttempts: 1);
      expect(
        () => installSharedSyncEngine(outer3),
        throwsA(isA<SyncException>()
            .having((e) => e.code, 'code', 'sync_unavailable')),
        reason: 'flood registrasi hook fail-closed bernama',
      );
      expect(called, lessThanOrEqualTo(64),
          reason: 'hook dipanggil berbatas per install');
      expect(SyncEngine.shared, same(outer3),
          reason: 'shared tetap engine terpasang');
      // (3) Pin: pending di-dispose hook putaran kedua.
      registerSharedSyncInstallHook(null);
      late SyncEngine inner4;
      var queued4 = false;
      void hookQueueThenDispose(SyncEngine e) {
        if (!queued4) {
          queued4 = true;
          installSharedSyncEngine(inner4);
        } else {
          e.dispose();
        }
      }

      final outer4 = engine(maxAttempts: 1);
      inner4 = engine(maxAttempts: 1);
      registerSharedSyncInstallHook(hookQueueThenDispose);
      expect(
        () => installSharedSyncEngine(outer4),
        throwsA(isA<SyncException>()
            .having((e) => e.code, 'code', 'sync_unavailable')),
        reason: 'pending ter-dispose di hook fail-closed',
      );
      expect(SyncEngine.shared, isNull,
          reason: 'shared tidak menunjuk engine mati');
    } finally {
      registerSharedSyncInstallHook(null);
      if (sl.isRegistered<SyncEngine>()) {
        await sl.unregister<SyncEngine>();
      }
      SyncEngine.shared = null;
    }
  });

  test('hook registry berbatas presedensi bertiga dua pending '
      'dispose asinkron siklus68', () async {
    // Siklus68 jarum68 hook: (1) daftar hook registrasi
    // LUAR install berbatas 64 (memori daftar, bukan hanya
    // kerja per install siklus67) — hook berbeda ke-65
    // fail-closed bernama, dedupe hook sama di batas tetap
    // sah, null membersihkan. (2) Pin presedensi bertiga:
    // dispose terpasang + pending hidup + error hook nyata
    // sekaligus = error nyata menang, shared = pending.
    // (3) Pin dua pending satu putaran = last-wins
    // dinyatakan (pending pertama tidak pernah terpasang/
    // dilihat hook, milik pemanggil). (4) Pin dispose
    // asinkron pending sesudah install kembali:
    // requireSyncEngine fail-closed, install segar revive.
    registerSharedSyncInstallHook(null);
    try {
      // (1) Registry berbatas.
      final hooks = <void Function(SyncEngine)>[
        for (var i = 0; i < 64; i++) (SyncEngine e) {},
      ];
      for (final hook in hooks) {
        registerSharedSyncInstallHook(hook);
      }
      registerSharedSyncInstallHook(hooks.first);
      expect(
        () => registerSharedSyncInstallHook((SyncEngine e) {}),
        throwsA(isA<SyncException>()
            .having((e) => e.code, 'code', 'sync_unavailable')),
        reason: 'hook berbeda ke-65 fail-closed bernama',
      );
      registerSharedSyncInstallHook(null);
      registerSharedSyncInstallHook(hooks.first);
      // (2) Presedensi bertiga.
      registerSharedSyncInstallHook(null);
      late SyncEngine inner;
      var queued = false;
      final seen = <SyncEngine>[];
      void hookDisposeQueue(SyncEngine e) {
        seen.add(e);
        if (!queued) {
          queued = true;
          e.dispose();
          installSharedSyncEngine(inner);
        }
      }

      var threw = false;
      void hookThrowOnce(SyncEngine e) {
        if (!threw) {
          threw = true;
          throw StateError('hook nyata bertiga');
        }
      }

      final outer = engine(maxAttempts: 1);
      inner = engine(maxAttempts: 1);
      registerSharedSyncInstallHook(hookDisposeQueue);
      registerSharedSyncInstallHook(hookThrowOnce);
      expect(
        () => installSharedSyncEngine(outer),
        throwsA(isA<StateError>().having(
            (e) => e.message, 'message', 'hook nyata bertiga')),
        reason: 'error nyata menang atas dispose+pending',
      );
      expect(SyncEngine.shared, same(inner),
          reason: 'shared tetap pending hidup');
      expect(seen, [outer, inner]);
      // (3) Dua pending satu putaran: last-wins.
      registerSharedSyncInstallHook(null);
      late SyncEngine pendingA;
      late SyncEngine pendingB;
      var queuedTwice = false;
      final seen2 = <SyncEngine>[];
      void hookQueueTwice(SyncEngine e) {
        seen2.add(e);
        if (!queuedTwice) {
          queuedTwice = true;
          installSharedSyncEngine(pendingA);
          installSharedSyncEngine(pendingB);
        }
      }

      final outer2 = engine(maxAttempts: 1);
      pendingA = engine(maxAttempts: 1);
      pendingB = engine(maxAttempts: 1);
      registerSharedSyncInstallHook(hookQueueTwice);
      expect(installSharedSyncEngine(outer2), same(pendingB),
          reason: 'dua pending last-wins dinyatakan');
      expect(SyncEngine.shared, same(pendingB));
      expect(seen2, [outer2, pendingB],
          reason: 'pending pertama tidak dilihat hook');
      expect(pendingA.isDisposed, isFalse,
          reason: 'pending kalah milik pemanggil');
      // (4) Dispose asinkron sesudah install kembali.
      registerSharedSyncInstallHook(null);
      late SyncEngine inner4;
      var queued4 = false;
      void hookQueue4(SyncEngine e) {
        if (!queued4) {
          queued4 = true;
          installSharedSyncEngine(inner4);
        }
      }

      final outer4 = engine(maxAttempts: 1);
      inner4 = engine(maxAttempts: 1);
      registerSharedSyncInstallHook(hookQueue4);
      expect(installSharedSyncEngine(outer4), same(inner4));
      await Future<void>.microtask(inner4.dispose);
      expect(
        () => requireSyncEngine(null),
        throwsA(isA<SyncException>()
            .having((e) => e.code, 'code', 'sync_unavailable')),
        reason: 'shared ter-dispose asinkron fail-closed',
      );
      registerSharedSyncInstallHook(null);
      final fresh = engine(maxAttempts: 1);
      expect(installSharedSyncEngine(fresh), same(fresh),
          reason: 'install segar revive sesudah dispose');
      expect(requireSyncEngine(null), same(fresh));
    } finally {
      registerSharedSyncInstallHook(null);
      if (sl.isRegistered<SyncEngine>()) {
        await sl.unregister<SyncEngine>();
      }
      SyncEngine.shared = null;
    }
  });

  test('hook flood putaran kedua pending supersede siklus69',
      () async {
    // Siklus69 jarum69 hook: flood registrasi/pending pada
    // putaran KEDUA sesudah pending supersede dienumerasi
    // persis — registry cap 64 + panggilan per install 64
    // + batas 3 putaran menutupnya; sub-bentuk pin dalam
    // satu test, bukan merah terpisah (produksi siklus68
    // sudah berbatas, dibuktikan di sini).
    registerSharedSyncInstallHook(null);
    try {
      // (1) Flood registrasi putaran kedua: hook mendaftar
      // hook baru tiap panggilan + antre pending sekali;
      // putaran kedua hook baru ikut dipanggil, install
      // selesai di pending, tidak berputar tanpa henti.
      late SyncEngine inner1;
      var queued1 = false;
      var floodCalls = 0;
      var spawnedCalls = 0;
      void hookFlood(SyncEngine e) {
        floodCalls++;
        registerSharedSyncInstallHook((SyncEngine e2) {
          spawnedCalls++;
        });
        if (!queued1) {
          queued1 = true;
          installSharedSyncEngine(inner1);
        }
      }

      final outer1 = engine(maxAttempts: 1);
      inner1 = engine(maxAttempts: 1);
      registerSharedSyncInstallHook(hookFlood);
      expect(installSharedSyncEngine(outer1), same(inner1),
          reason: 'flood putaran kedua selesai di pending');
      expect(SyncEngine.shared, same(inner1));
      expect(floodCalls, 2, reason: 'flood dipanggil dua putaran');
      expect(spawnedCalls, greaterThanOrEqualTo(2),
          reason: 'hook hasil flood ikut dipanggil');
      // (2) Registry penuh pada putaran kedua: registrasi
      // baru fail-closed bernama, pending tetap terpasang
      // sebagai shared, error diteruskan ke pemanggil.
      registerSharedSyncInstallHook(null);
      late SyncEngine inner2;
      var queued2 = false;
      var round2 = false;
      void hookFloodFull(SyncEngine e) {
        if (!queued2) {
          queued2 = true;
          installSharedSyncEngine(inner2);
          return;
        }
        if (!round2) {
          round2 = true;
          registerSharedSyncInstallHook((SyncEngine e2) {});
        }
      }

      final outer2 = engine(maxAttempts: 1);
      inner2 = engine(maxAttempts: 1);
      registerSharedSyncInstallHook(hookFloodFull);
      for (var i = 0; i < 63; i++) {
        registerSharedSyncInstallHook((SyncEngine e) {});
      }
      expect(
        () => installSharedSyncEngine(outer2),
        throwsA(isA<SyncException>()
            .having((e) => e.code, 'code', 'sync_unavailable')),
        reason: 'flood registry penuh putaran kedua fail-closed',
      );
      expect(SyncEngine.shared, same(inner2),
          reason: 'pending putaran kedua tetap shared');
      // (3) Flood pending tiap putaran: batas 3 putaran
      // fail-closed bernama, shared = engine putaran
      // ketiga yang dilihat hook, tidak berputar selamanya.
      registerSharedSyncInstallHook(null);
      final queuedEngines = <SyncEngine>[];
      final seen3 = <SyncEngine>[];
      void hookQueueAlways(SyncEngine e) {
        seen3.add(e);
        final next = engine(maxAttempts: 1);
        queuedEngines.add(next);
        installSharedSyncEngine(next);
      }

      final outer3 = engine(maxAttempts: 1);
      registerSharedSyncInstallHook(hookQueueAlways);
      expect(
        () => installSharedSyncEngine(outer3),
        throwsA(isA<SyncException>()
            .having((e) => e.code, 'code', 'sync_unavailable')),
        reason: 'flood pending melewati batas putaran',
      );
      expect(seen3.length, 3, reason: 'tiga putaran persis');
      expect(SyncEngine.shared, same(seen3.last),
          reason: 'shared engine putaran ketiga');
    } finally {
      registerSharedSyncInstallHook(null);
      if (sl.isRegistered<SyncEngine>()) {
        await sl.unregister<SyncEngine>();
      }
      SyncEngine.shared = null;
    }
  });
}
