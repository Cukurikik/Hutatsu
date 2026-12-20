import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/sync/sync_engine.dart';
import 'package:hutatsu/core/sync/sync_store.dart';
import 'package:hutatsu/core/sync/sync_transport.dart';
import 'package:hutatsu/core/sync/sync_types.dart';
import 'package:hutatsu/features/profiles/sync_center_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

class _StubTransport implements SyncTransport {
  int pushes = 0;
  int pulls = 0;

  @override
  Future<SyncPushResponse> push(List<SyncMutation> chunk) async {
    pushes++;
    return const SyncPushResponse(results: [], latestSeq: 0);
  }

  @override
  Future<SyncPullResponse> pull({
    required int sinceSeq,
    required int limit,
  }) async {
    pulls++;
    return SyncPullResponse(
      items: const [],
      nextCursor: sinceSeq,
      hasMore: false,
    );
  }
}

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

Future<MemorySyncStateStore> _seededStore() async {
  final store = MemorySyncStateStore();
  await store.save(
    'user-1',
    SyncPersistedState(
      queue: [
        SyncMutation(
          clientMutationId: 'm1',
          collection: 'mylist',
          itemId: 'secret-item-id',
          baseVersion: 1,
          payload: {'title': 'SECRET TITLE'},
          deleted: false,
          enqueuedAtMs: 1000,
        ),
      ],
      conflicts: {
        'mylist/secret-item-id': const SyncConflict(
          collection: 'mylist',
          itemId: 'secret-item-id',
          localPayload: {'title': 'SECRET TITLE'},
          localDeleted: false,
          serverPayload: {'title': 'SECRET TITLE 2'},
          serverVersion: 7,
          serverSeq: 42,
          serverDeleted: false,
          error: 'base_version_conflict',
          detectedAtMs: 1700000000000,
        ),
      },
      cursor: 42,
      lastSyncAtMs: 1700000000000,
    ),
  );
  return store;
}

SyncEngine _engine(
  MemorySyncStateStore store,
  _StubTransport transport,
  SyncGateState Function() gate,
) => SyncEngine(transport: transport, store: store, gate: gate);

Widget _host(SyncEngine engine) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: SyncCenterScreen(engine: engine),
);

void main() {
  testWidgets('allowed: counts, last sync, generic conflict, no title leak', (
    tester,
  ) async {
    final store = await _seededStore();
    final engine = _engine(store, _StubTransport(), () => _gate());
    await tester.pumpWidget(_host(engine));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('sync-center-last-sync')), findsOneWidget);
    expect(find.textContaining('Last synced'), findsOneWidget);
    expect(find.textContaining('1 waiting to sync'), findsOneWidget);
    expect(find.text('My List'), findsOneWidget);
    expect(find.textContaining('version 7'), findsOneWidget);
    expect(find.textContaining('not registered'), findsOneWidget);
    // Payloads, titles and item ids never render.
    expect(find.textContaining('SECRET'), findsNothing);
    expect(find.textContaining('secret-item-id'), findsNothing);
  });

  for (final (name, gate) in <(String, SyncGateState)>[
    ('kids', _gate(kids: true)),
    ('incognito', _gate(incognito: true)),
    ('guest', _gate(guest: true)),
    ('identity not loaded', _gate(identity: false)),
    ('signed out', _gate(userId: null, token: false)),
  ]) {
    testWidgets('blocked ($name): paused note only, nothing leaks', (
      tester,
    ) async {
      final store = await _seededStore();
      final transport = _StubTransport();
      final engine = _engine(store, transport, () => gate);
      await tester.pumpWidget(_host(engine));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('sync-center-paused')), findsOneWidget);
      expect(find.byKey(const ValueKey('sync-center-sync-now')), findsNothing);
      expect(find.byKey(const ValueKey('sync-center-counts')), findsNothing);
      expect(find.textContaining('SECRET'), findsNothing);
      expect(find.textContaining('My List'), findsNothing);
      expect(find.textContaining('Last synced'), findsNothing);
      // Incognito/Kids/etc: zero sync traffic from this screen.
      expect(transport.pushes, 0);
      expect(transport.pulls, 0);
      // Engine read itself is fail-closed too.
      expect(await engine.conflicts(), isEmpty);
    });
  }

  testWidgets('resolve keep other device drops the conflict after confirm', (
    tester,
  ) async {
    final store = await _seededStore();
    final engine = _engine(store, _StubTransport(), () => _gate());
    await tester.pumpWidget(_host(engine));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('sync-center-keep-other-mylist-1700000000000-42')),
      200,
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('sync-center-keep-other-mylist-1700000000000-42')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('sync-center-confirm-resolve')),
    );
    await tester.pumpAndSettle();

    expect(await engine.conflicts(), isEmpty);
    await tester.scrollUntilVisible(
      find.textContaining('No conflicts'),
      200,
    );
    expect(find.textContaining('No conflicts'), findsOneWidget);
  });

  test('last sync persists across engine reload, not across accounts',
      () async {
    final store = MemorySyncStateStore();
    var gate = _gate();
    final first = _engine(store, _StubTransport(), () => gate);
    final result = await first.syncNow();
    expect(result.errorCode, isNull);
    expect(first.status.value.lastSyncAtMs, isNotNull);

    final reloaded = _engine(store, _StubTransport(), () => gate);
    await reloaded.conflicts(); // loads persisted state
    expect(
      reloaded.status.value.lastSyncAtMs,
      first.status.value.lastSyncAtMs,
    );

    await reloaded.clearLoadedUser();
    expect(reloaded.status.value.lastSyncAtMs, isNull);
    gate = _gate(userId: 'user-2');
    await reloaded.conflicts();
    expect(reloaded.status.value.lastSyncAtMs, isNull);
  });

  test('gate block is re-read fresh', () async {
    final store = await _seededStore();
    var incognito = false;
    final engine = _engine(
      store,
      _StubTransport(),
      () => _gate(incognito: incognito),
    );
    expect(engine.gateBlock, isNull);
    expect((await engine.conflicts()).length, 1);
    incognito = true;
    expect(engine.gateBlock, SyncGateBlock.incognito);
    expect(await engine.conflicts(), isEmpty);
  });
}
