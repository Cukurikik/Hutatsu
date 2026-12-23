import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/sync/hutatsu_sync_plugin.dart';

Map<String, Object?> entry() => {
      'pluginId': 'sync.example',
      'kind': 'sync',
      'hook': 'sync',
      'runtime': 'declarative',
      'priority': 10,
      'requiresEncryption': true,
      'collections': [
        {
          'collection': 'myList',
          'direction': 'bidirectional',
          'conflict': 'manual',
          'cadence': 'onChange',
          'maxBatch': 100,
          'tombstoneRetentionDays': 90,
        },
      ],
    };

SyncPluginPlan plan(
  SyncPluginGateContext gate, {
  SyncPluginConsent consent = const SyncPluginConsent(
    capabilityApproved: true,
    approvedCollections: {SyncPluginCollection.myList},
  ),
}) =>
    planSyncPlugins(entries: [entry()], gate: gate, consent: consent);

void main() {
  test('siklus116 seam sync plugin tanpa gate Kids', () {
    const open = SyncPluginGateContext(
      identityLoaded: true,
      incognito: false,
      accountSignedIn: true,
    );
    // Seam tanpa gate Kids: konteks terbuka lolos plan.
    final result = plan(open);
    expect(result.blockReason, isNull);
    expect(result.items, hasLength(1));
    // Identity/incognito/signed-in/capability/grants fail-closed utuh.
    expect(
      plan(const SyncPluginGateContext(
        identityLoaded: false,
        incognito: false,
        accountSignedIn: true,
      )).blockReason,
      SyncPluginBlockReason.identityNotLoaded,
    );
    expect(
      plan(const SyncPluginGateContext(
        identityLoaded: true,
        incognito: true,
        accountSignedIn: true,
      )).blockReason,
      SyncPluginBlockReason.incognito,
    );
    expect(
      plan(const SyncPluginGateContext(
        identityLoaded: true,
        incognito: false,
        accountSignedIn: false,
      )).blockReason,
      SyncPluginBlockReason.notSignedIn,
    );
    expect(
      plan(
        open,
        consent: const SyncPluginConsent(
          capabilityApproved: false,
          approvedCollections: {SyncPluginCollection.myList},
        ),
      ).blockReason,
      SyncPluginBlockReason.capabilityNotApproved,
    );
    final ungranted = plan(
      open,
      consent: const SyncPluginConsent(
        capabilityApproved: true,
        approvedCollections: {},
      ),
    );
    expect(ungranted.items, isEmpty);
    expect(
      ungranted.unapprovedCollections,
      [SyncPluginCollection.myList],
    );
    final source =
        File('lib/core/sync/hutatsu_sync_plugin.dart').readAsStringSync();
    expect(source.contains('isKids'), isFalse);
    expect(source.contains('kidsProfile'), isFalse);
  });
}
