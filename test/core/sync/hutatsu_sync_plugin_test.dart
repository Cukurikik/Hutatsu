import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/sync/hutatsu_sync_plugin.dart';

Map<String, Object?> rule({
  String collection = 'myList',
  String direction = 'bidirectional',
  String conflict = 'manual',
  String cadence = 'onChange',
  Object? maxBatch = 100,
  Object? retention = 90,
}) =>
    {
      'collection': collection,
      'direction': direction,
      'conflict': conflict,
      'cadence': cadence,
      'maxBatch': maxBatch,
      'tombstoneRetentionDays': retention,
    };

Map<String, Object?> entry({
  String pluginId = 'sync.example',
  Object? priority = 10,
  List<Object?>? collections,
}) =>
    {
      'pluginId': pluginId,
      'kind': 'sync',
      'hook': 'sync',
      'runtime': 'declarative',
      'priority': priority,
      'requiresEncryption': true,
      'collections': collections ?? [rule()],
    };

const openGate = SyncPluginGateContext(
  identityLoaded: true,
  isKids: false,
  incognito: false,
  accountSignedIn: true,
);

SyncPluginConsent consent({
  Set<SyncPluginCollection> approved = const {SyncPluginCollection.myList},
  bool destructive = false,
  bool capability = true,
}) =>
    SyncPluginConsent(
      capabilityApproved: capability,
      approvedCollections: approved,
      destructiveApproved: destructive,
    );

void main() {
  group('parseSyncPluginEntry', () {
    test('accepts a closed declarative entry', () {
      final parsed = parseSyncPluginEntry(entry());
      expect(parsed, isNotNull);
      expect(parsed!.pluginId, 'sync.example');
      expect(parsed.collections.single.collection,
          SyncPluginCollection.myList);
    });

    test('rejects credential and URL fields anywhere', () {
      expect(parseSyncPluginEntry(entry()..['apiKey'] = 'x'), isNull);
      expect(
        parseSyncPluginEntry(entry(collections: [
          rule()..['endpoint'] = 'https://example.com',
        ])),
        isNull,
      );
      expect(parseSyncPluginEntry(entry()..remove('priority')), isNull);
    });

    test('rejects wrong kind hook runtime and unencrypted sync', () {
      expect(parseSyncPluginEntry(entry()..['kind'] = 'tracker'), isNull);
      expect(parseSyncPluginEntry(entry()..['hook'] = 'backup'), isNull);
      expect(parseSyncPluginEntry(entry()..['runtime'] = 'quickjs'), isNull);
      expect(
        parseSyncPluginEntry(entry()..['requiresEncryption'] = false),
        isNull,
      );
    });

    test('rejects builtin impersonation and bad plugin ids', () {
      expect(parseSyncPluginEntry(entry(pluginId: 'builtin')), isNull);
      expect(parseSyncPluginEntry(entry(pluginId: '../evil')), isNull);
      expect(parseSyncPluginEntry(entry(pluginId: '')), isNull);
    });

    test('rejects out of range and non-int numbers', () {
      expect(parseSyncPluginEntry(entry(priority: 101)), isNull);
      expect(parseSyncPluginEntry(entry(priority: 1.5)), isNull);
      expect(
        parseSyncPluginEntry(entry(collections: [rule(maxBatch: 0)])),
        isNull,
      );
      expect(
        parseSyncPluginEntry(entry(collections: [rule(maxBatch: 501)])),
        isNull,
      );
      expect(
        parseSyncPluginEntry(entry(collections: [rule(retention: 6)])),
        isNull,
      );
      expect(
        parseSyncPluginEntry(entry(collections: [rule(retention: 366)])),
        isNull,
      );
    });

    test('rejects duplicate collections and empty collection list', () {
      expect(
        parseSyncPluginEntry(entry(collections: [rule(), rule()])),
        isNull,
      );
      expect(parseSyncPluginEntry(entry(collections: const [])), isNull);
    });

    test('rejects mergeUnion for history collections', () {
      expect(
        parseSyncPluginEntry(entry(collections: [
          rule(collection: 'watchHistory', conflict: 'mergeUnion'),
        ])),
        isNull,
      );
      expect(
        parseSyncPluginEntry(entry(collections: [
          rule(collection: 'categories', conflict: 'mergeUnion'),
        ])),
        isNotNull,
      );
    });

    test('rejects unknown collection direction conflict cadence', () {
      expect(
        parseSyncPluginEntry(
            entry(collections: [rule(collection: 'profiles')])),
        isNull,
      );
      expect(
        parseSyncPluginEntry(
            entry(collections: [rule(direction: 'sideways')])),
        isNull,
      );
      expect(
        parseSyncPluginEntry(entry(collections: [rule(conflict: 'yolo')])),
        isNull,
      );
      expect(
        parseSyncPluginEntry(entry(collections: [rule(cadence: 'minutely')])),
        isNull,
      );
    });
  });

  group('planSyncPlugins gate', () {
    SyncPluginPlan plan(SyncPluginGateContext gate, {SyncPluginConsent? c}) =>
        planSyncPlugins(
          entries: [entry()],
          gate: gate,
          consent: c ?? consent(),
        );

    test('identity not loaded blocks before parsing', () {
      final result = plan(const SyncPluginGateContext(
        identityLoaded: false,
        isKids: false,
        incognito: false,
        accountSignedIn: true,
      ));
      expect(result.blockReason, SyncPluginBlockReason.identityNotLoaded);
      expect(result.items, isEmpty);
    });

    test('kids incognito signed-out and unapproved capability block', () {
      expect(
        plan(const SyncPluginGateContext(
          identityLoaded: true,
          isKids: true,
          incognito: false,
          accountSignedIn: true,
        )).blockReason,
        SyncPluginBlockReason.kidsProfile,
      );
      expect(
        plan(const SyncPluginGateContext(
          identityLoaded: true,
          isKids: false,
          incognito: true,
          accountSignedIn: true,
        )).blockReason,
        SyncPluginBlockReason.incognito,
      );
      expect(
        plan(const SyncPluginGateContext(
          identityLoaded: true,
          isKids: false,
          incognito: false,
          accountSignedIn: false,
        )).blockReason,
        SyncPluginBlockReason.notSignedIn,
      );
      expect(
        plan(openGate, c: consent(capability: false)).blockReason,
        SyncPluginBlockReason.capabilityNotApproved,
      );
    });
  });

  group('planSyncPlugins consent and selection', () {
    test('unapproved collection is excluded and named', () {
      final result = planSyncPlugins(
        entries: [
          entry(collections: [
            rule(),
            rule(collection: 'watchHistory'),
          ]),
        ],
        gate: openGate,
        consent: consent(),
      );
      expect(result.items.map((i) => i.collection),
          [SyncPluginCollection.myList]);
      expect(result.unapprovedCollections,
          [SyncPluginCollection.watchHistory]);
    });

    test('destructive conflict needs separate approval', () {
      final entries = [
        entry(collections: [rule(conflict: 'remoteWins')]),
      ];
      final refused = planSyncPlugins(
        entries: entries,
        gate: openGate,
        consent: consent(),
      );
      expect(refused.items, isEmpty);
      expect(refused.unapprovedCollections, [SyncPluginCollection.myList]);
      final allowed = planSyncPlugins(
        entries: entries,
        gate: openGate,
        consent: consent(destructive: true),
      );
      expect(allowed.items.single.conflict, SyncPluginConflict.remoteWins);
    });

    test('highest priority wins, pluginId breaks ties deterministically', () {
      final result = planSyncPlugins(
        entries: [
          entry(pluginId: 'b.sync', priority: 10),
          entry(pluginId: 'a.sync', priority: 10),
          entry(pluginId: 'c.sync', priority: 5),
        ],
        gate: openGate,
        consent: consent(),
      );
      expect(result.items.single.pluginId, 'a.sync');
    });

    test('duplicate id reserved by invalid entry cannot be reused', () {
      final result = planSyncPlugins(
        entries: [
          entry(pluginId: 'dup.sync')..['requiresEncryption'] = false,
          entry(pluginId: 'dup.sync'),
        ],
        gate: openGate,
        consent: consent(),
      );
      expect(result.items, isEmpty);
      expect(result.rejectedPluginIds, ['dup.sync', 'dup.sync']);
    });

    test('host batch cap and retention floor are applied', () {
      final result = planSyncPlugins(
        entries: [
          entry(collections: [rule(maxBatch: 500, retention: 7)]),
        ],
        gate: openGate,
        consent: consent(),
        hostBatchCap: 50,
      );
      expect(result.items.single.effectiveMaxBatch, 50);
      expect(result.items.single.effectiveRetentionDays,
          syncPluginHostRetentionFloorDays);
    });

    test('plan items are unmodifiable and in collection order', () {
      final result = planSyncPlugins(
        entries: [
          entry(collections: [
            rule(collection: 'subscriptions'),
            rule(),
          ]),
        ],
        gate: openGate,
        consent: consent(approved: const {
          SyncPluginCollection.myList,
          SyncPluginCollection.subscriptions,
        }),
      );
      expect(result.items.map((i) => i.collection), [
        SyncPluginCollection.myList,
        SyncPluginCollection.subscriptions,
      ]);
      expect(() => result.items.add(result.items.first), throwsUnsupportedError);
    });
  });

  group('syncPluginItemDue', () {
    SyncPluginPlanItem item(String cadence) => planSyncPlugins(
          entries: [
            entry(collections: [rule(cadence: cadence)]),
          ],
          gate: openGate,
          consent: consent(),
        ).items.single;

    test('manual is never automatically due', () {
      expect(
        syncPluginItemDue(item('manual'),
            lastSyncEpochSeconds: null, nowEpochSeconds: 100000),
        isFalse,
      );
    });

    test('cadence floor gates due time', () {
      final hourly = item('hourly');
      expect(
        syncPluginItemDue(hourly,
            lastSyncEpochSeconds: 1000, nowEpochSeconds: 1000 + 3599),
        isFalse,
      );
      expect(
        syncPluginItemDue(hourly,
            lastSyncEpochSeconds: 1000, nowEpochSeconds: 1000 + 3600),
        isTrue,
      );
      expect(
        syncPluginItemDue(hourly,
            lastSyncEpochSeconds: null, nowEpochSeconds: 0),
        isTrue,
      );
    });

    test('clock skew and invalid times are not due', () {
      final onChange = item('onChange');
      expect(
        syncPluginItemDue(onChange,
            lastSyncEpochSeconds: 2000, nowEpochSeconds: 1000),
        isFalse,
      );
      expect(
        syncPluginItemDue(onChange,
            lastSyncEpochSeconds: -5, nowEpochSeconds: 1000),
        isFalse,
      );
      expect(
        syncPluginItemDue(onChange,
            lastSyncEpochSeconds: null, nowEpochSeconds: -1),
        isFalse,
      );
    });
  });
}
