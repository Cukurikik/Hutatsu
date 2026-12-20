import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/sync/sync_collection_prefs.dart';
import 'package:hutatsu/core/sync/sync_engine.dart';
import 'package:hutatsu/core/sync/sync_store.dart';
import 'package:hutatsu/core/sync/sync_types.dart';
import 'package:hutatsu/features/settings/sync_collections_screen.dart';

import 'fake_sync_server.dart';

SyncGateState _gate() => const SyncGateState(
  userId: 'user-1',
  hasAccessToken: true,
  identityLoaded: true,
  isKids: false,
  incognito: false,
  isGuest: false,
);

void main() {
  late FakeSyncServer server;
  late MemorySyncStateStore store;
  late Map<String, Object?> backing;
  late SyncCollectionPrefs prefs;
  var idCounter = 0;

  SyncEngine engine() => SyncEngine(
    transport: server,
    store: store,
    gate: _gate,
    collectionEnabled: (c) => prefs.isEnabled('user-1', c),
    mutationIdGenerator: () => 'mut-${++idCounter}',
    sleeper: (_) async {},
    random: Random(7),
    maxAttempts: 1,
  );

  setUp(() {
    server = FakeSyncServer();
    store = MemorySyncStateStore();
    backing = {};
    prefs = SyncCollectionPrefs(
      read: (key) => backing[key],
      write: (key, value) async {
        if (value == null) {
          backing.remove(key);
        } else {
          backing[key] = value;
        }
      },
    );
    idCounter = 0;
  });

  group('SyncCollectionPrefs', () {
    test('default enabled, explicit opt-out is account-scoped', () async {
      expect(prefs.isEnabled('user-1', 'mylist'), isTrue);
      await prefs.setEnabled('user-1', 'mylist', enabled: false);
      expect(prefs.isEnabled('user-1', 'mylist'), isFalse);
      expect(prefs.isEnabled('user-2', 'mylist'), isTrue);
      expect(prefs.isEnabled('user-1', 'history'), isTrue);
      await prefs.setEnabled('user-1', 'mylist', enabled: true);
      expect(prefs.isEnabled('user-1', 'mylist'), isTrue);
      expect(backing, isEmpty);
    });

    test('non-toggleable collections always read enabled and refuse set',
        () async {
      expect(prefs.isEnabled('user-1', 'viewer_profiles'), isTrue);
      expect(prefs.isEnabled('user-1', 'backups'), isTrue);
      expect(prefs.isEnabled(null, 'mylist'), isTrue);
      await expectLater(
        prefs.setEnabled('user-1', 'viewer_profiles', enabled: false),
        throwsArgumentError,
      );
      await expectLater(
        prefs.setEnabled('user-1', 'nope', enabled: false),
        throwsArgumentError,
      );
    });

    test('corrupt stored value reads enabled', () {
      backing[SyncCollectionPrefs.keyFor('user-1', 'mylist')] = 'yes';
      expect(prefs.isEnabled('user-1', 'mylist'), isTrue);
    });
  });

  group('engine opt-out enforcement', () {
    test('opted-out enqueue is dropped, other collections still sync',
        () async {
      await prefs.setEnabled('user-1', 'mylist', enabled: false);
      final e = engine();
      await e.enqueueUpsert(
        collection: 'mylist',
        itemId: 'a',
        payload: {'n': 1},
        kickFlush: false,
      );
      await e.enqueueDelete(
        collection: 'mylist',
        itemId: 'b',
        kickFlush: false,
      );
      await e.enqueueUpsert(
        collection: 'history',
        itemId: 'h1',
        payload: {'n': 2},
        kickFlush: false,
      );
      expect(e.status.value.pending, 1);
      final result = await e.syncNow();
      expect(result.clean, isTrue);
      expect(server.items.keys, ['history/h1']);
    });

    test('purge drops unattempted queued, keeps attempted', () async {
      final e = engine();
      await e.enqueueUpsert(
        collection: 'mylist',
        itemId: 'attempted',
        payload: {'n': 1},
        kickFlush: false,
      );
      server.failNextPushes = 1;
      await e.syncNow();
      await e.enqueueUpsert(
        collection: 'mylist',
        itemId: 'fresh',
        payload: {'n': 2},
        kickFlush: false,
      );
      await e.enqueueUpsert(
        collection: 'history',
        itemId: 'h1',
        payload: {'n': 3},
        kickFlush: false,
      );
      final removed = await e.purgeQueuedCollection('mylist');
      expect(removed, 1);
      expect(e.status.value.pending, 2);
      final result = await e.syncNow();
      expect(result.clean, isTrue);
      expect(server.items.keys.toSet(), {'mylist/attempted', 'history/h1'});
    });

    test('re-opt-in resumes sending', () async {
      await prefs.setEnabled('user-1', 'mylist', enabled: false);
      final e = engine();
      await e.enqueueUpsert(
        collection: 'mylist',
        itemId: 'a',
        payload: {'n': 1},
        kickFlush: false,
      );
      await prefs.setEnabled('user-1', 'mylist', enabled: true);
      await e.enqueueUpsert(
        collection: 'mylist',
        itemId: 'a',
        payload: {'n': 1},
        kickFlush: false,
      );
      await e.syncNow();
      expect(server.items['mylist/a']?.deleted, isFalse);
    });
  });

  group('deleteCollectionFromServer', () {
    test('tombstones mirror + queued, bypasses opt-out', () async {
      final e = engine();
      await e.enqueueUpsert(
        collection: 'mylist',
        itemId: 'synced',
        payload: {'n': 1},
        kickFlush: false,
      );
      await e.syncNow();
      server.otherDeviceUpsert('mylist', 'remote', {'n': 2});
      await e.syncNow();
      await e.enqueueUpsert(
        collection: 'mylist',
        itemId: 'queued',
        payload: {'n': 3},
        kickFlush: false,
      );
      await prefs.setEnabled('user-1', 'mylist', enabled: false);
      final outcome = await e.deleteCollectionFromServer('mylist');
      expect(outcome.tombstoned, 3);
      expect(outcome.result.clean, isTrue);
      for (final id in ['synced', 'remote', 'queued']) {
        expect(server.items['mylist/$id']?.deleted, isTrue, reason: id);
      }
      final effective = await e.effectiveItems('mylist');
      expect(effective.every((i) => i.deleted), isTrue);
    });

    test('empty collection deletes nothing and stays clean', () async {
      final e = engine();
      final outcome = await e.deleteCollectionFromServer('history');
      expect(outcome.tombstoned, 0);
      expect(outcome.result.clean, isTrue);
    });

    test('refuses viewer_profiles, backups and unknown collections',
        () async {
      final e = engine();
      for (final c in ['viewer_profiles', 'backups', 'nope']) {
        await expectLater(
          e.deleteCollectionFromServer(c),
          throwsA(
            isA<SyncException>().having((x) => x.code, 'code',
                'invalid_request'),
          ),
        );
      }
    });

    test('attempted upsert ahead of tombstone rebases and deletes',
        () async {
      final e = engine();
      await e.enqueueUpsert(
        collection: 'mylist',
        itemId: 'a',
        payload: {'n': 1},
        kickFlush: false,
      );
      server.failNextPushes = 1;
      await e.syncNow();
      final outcome = await e.deleteCollectionFromServer('mylist');
      expect(outcome.tombstoned, 1);
      expect(outcome.result.clean, isTrue);
      expect(server.items['mylist/a']?.deleted, isTrue);
      expect(await e.conflicts(), isEmpty);
    });

    test('offline delete reports pending, never claims clean', () async {
      final e = engine();
      await e.enqueueUpsert(
        collection: 'mylist',
        itemId: 'a',
        payload: {'n': 1},
        kickFlush: false,
      );
      await e.syncNow();
      server.failNextPushes = 5;
      final outcome = await e.deleteCollectionFromServer('mylist');
      expect(outcome.tombstoned, 1);
      expect(outcome.result.clean, isFalse);
      expect(outcome.result.pending, greaterThan(0));
      expect(server.items['mylist/a']?.deleted, isFalse);
    });
  });

  group('SyncCollectionsScreen', () {
    testWidgets('toggle off persists opt-out and purges queue',
        (tester) async {
      final e = engine();
      await e.enqueueUpsert(
        collection: 'mylist',
        itemId: 'a',
        payload: {'n': 1},
        kickFlush: false,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: SyncCollectionsScreen(
            prefs: prefs,
            engine: e,
            userId: 'user-1',
          ),
        ),
      );
      await tester.pump();
      expect(find.text('My List'), findsOneWidget);
      expect(find.text('Delete My List from server'), findsOneWidget);
      final switches = find.byType(Switch);
      expect(switches, findsWidgets);
      await tester.tap(switches.first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(prefs.isEnabled('user-1', 'mylist'), isFalse);
      expect(e.status.value.pending, 0);
    });

    testWidgets('signed out shows sign-in guidance, no switches',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: SyncCollectionsScreen(prefs: prefs, engine: engine()),
        ),
      );
      await tester.pump();
      expect(find.text('Sign in to manage sync'), findsOneWidget);
      expect(find.byType(Switch), findsNothing);
    });
  });
}
