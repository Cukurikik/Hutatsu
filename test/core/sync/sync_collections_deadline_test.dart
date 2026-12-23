import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/sync/sync_collection_prefs.dart';
import 'package:hutatsu/core/sync/sync_engine.dart';
import 'package:hutatsu/core/sync/sync_store.dart';
import 'package:hutatsu/core/sync/sync_types.dart';
import 'package:hutatsu/features/settings/sync_collections_screen.dart';

import 'fake_sync_server.dart';

void main() {
  testWidgets('toggle hang hits deadline, honest snackbar, switch recovers',
      (tester) async {
    final backing = <String, Object?>{};
    var writes = 0;
    final prefs = SyncCollectionPrefs(
      read: (k) => backing[k],
      write: (k, v) {
        writes++;
        if (writes == 1) return Completer<void>().future;
        if (v == null) {
          backing.remove(k);
        } else {
          backing[k] = v;
        }
        return Future.value();
      },
    );
    final engine = SyncEngine(
      transport: FakeSyncServer(),
      store: MemorySyncStateStore(),
      gate: () => const SyncGateState(
        userId: 'user-1',
        hasAccessToken: true,
        identityLoaded: true,
        incognito: false,
        isGuest: false,
      ),
      collectionEnabled: (c) => prefs.isEnabled('user-1', c),
      sleeper: (_) async {},
      random: Random(7),
      maxAttempts: 1,
    );
    await tester.pumpWidget(MaterialApp(
      home: SyncCollectionsScreen(
        prefs: prefs,
        engine: engine,
        userId: 'user-1',
        actionTimeout: const Duration(milliseconds: 50),
      ),
    ));
    await tester.pump();
    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Could not change sync for My List.'), findsOneWidget);
    final sw = tester.widget<Switch>(find.byType(Switch).first);
    expect(sw.onChanged, isNotNull);
    // Retry reaches the prefs write again and succeeds.
    await tester.pump(const Duration(seconds: 5));
    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(writes, 2);
    expect(prefs.isEnabled('user-1', 'mylist'), isFalse);
    await tester.pump(const Duration(seconds: 10));
  });
}
