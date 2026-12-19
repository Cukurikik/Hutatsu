import '../sync/sync_engine.dart';
import '../sync/sync_types.dart';
import 'account_data_service.dart';

/// [AccountSyncSink] over the existing C5 [SyncEngine]: tombstones
/// are ordinary delete mutations in the same queue/mirror, so a
/// deleted account's items can never resurrect from another device
/// (the mirror keeps the tombstone and its base_version).
class SyncAccountSink implements AccountSyncSink {
  SyncAccountSink(this._engine);

  final SyncEngine _engine;

  AccountSyncFlush _flushOf(SyncRunResult result) => (
    pending: result.pending,
    conflicts: result.conflicts,
    errorCode: result.errorCode,
  );

  @override
  Future<AccountSyncFlush> refresh() async =>
      _flushOf(await _engine.syncNow());

  @override
  Future<List<AccountSyncItem>> items() async {
    final out = <AccountSyncItem>[];
    for (final collection in kSyncCollections) {
      for (final item in await _engine.effectiveItems(collection)) {
        out.add(
          AccountSyncItem(
            collection: collection,
            itemId: item.itemId,
            deleted: item.deleted,
            payload: item.payload,
            version: item.version,
          ),
        );
      }
    }
    return out;
  }

  @override
  Future<void> enqueueTombstone(String collection, String itemId) {
    // Exclusive collections keep their C4 lease marking, exactly
    // like their normal writers (viewer profiles lease per
    // profile, the cloud backup under 'default').
    final leaseProfileId = switch (collection) {
      'viewer_profiles' => itemId,
      'backups' => 'default',
      _ => null,
    };
    return _engine.enqueueDelete(
      collection: collection,
      itemId: itemId,
      leaseProfileId: leaseProfileId,
      kickFlush: false,
    );
  }

  @override
  Future<void> resolveTombstoneConflicts() async {
    for (final conflict in await _engine.conflicts()) {
      if (conflict.localDeleted) {
        await _engine.resolveConflictKeepLocal(
          conflict.collection,
          conflict.itemId,
        );
      }
    }
  }

  @override
  Future<AccountSyncFlush> flush() async =>
      _flushOf(await _engine.syncNow());

  @override
  Future<void> clearLocal() => _engine.clearLoadedUser();
}
