import '../sync/sync_engine.dart';
import '../sync/sync_rows.dart';
import '../sync/sync_types.dart';
import 'account_data_service.dart';

/// [AccountSyncSink] over the existing C5 [SyncEngine]: tombstones
/// are ordinary delete mutations in the same queue/mirror, so a
/// deleted account's items can never resurrect from another device
/// (the mirror keeps the tombstone and its base_version).
class SyncAccountSink implements AccountSyncSink {
  SyncAccountSink(this._engine);

  final SyncEngine _engine;

  /// Jarum review58 #2: sink memegang instance awal hasil
  /// injeksi — resolve engine hidup tiap pakai agar ikut
  /// revive sesudah dispose + re-register DI, bukan
  /// fail-closed/StateError selamanya pada instance mati.
  SyncEngine get _live => requireSyncEngine(_engine);

  /// Jarum review59 #2: dispose di antara resolve dan op
  /// (TOCTOU) tidak membocorkan StateError ke pemanggil —
  /// op yang ditolak engine ter-dispose belum terantre
  /// (penolakan di pintu serialisasi), jadi aman diulang
  /// sekali pada shared revive; tanpa revive hasil
  /// SyncException sync_unavailable bernama, fail-closed.
  Future<T> _withLive<T>(
    Future<T> Function(SyncEngine engine) op,
  ) async {
    // Jarum review61 #2: revive dua kali — revive
    // pertama mati tengah retry dan revive kedua hidup
    // terpasang, op wajib mendarat di revive kedua.
    // Batas tiga percobaan (awal + dua revive); tiap
    // penolakan StateError terjadi di pintu serialisasi
    // sebelum antre, jadi pengulangan tidak mendobel.
    // Tanpa revive hidup hasil SyncException
    // sync_unavailable bernama, fail-closed.
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        return await op(_live);
      } on StateError {
        if (liveSyncEngineOrNull(_engine) == null) {
          throw const SyncException('sync_unavailable');
        }
      }
    }
    throw const SyncException('sync_unavailable');
  }

  AccountSyncFlush _flushOf(SyncRunResult result) => (
    pending: result.pending,
    conflicts: result.conflicts,
    errorCode: result.errorCode,
  );

  @override
  Future<AccountSyncFlush> refresh() async {
    final live = liveSyncEngineOrNull(_engine);
    if (live == null) {
      return (pending: 0, conflicts: 0, errorCode: 'sync_unavailable');
    }
    return _flushOf(await live.syncNow());
  }

  @override
  Future<List<AccountSyncItem>> items() => _withLive((engine) async {
        final out = <AccountSyncItem>[];
        for (final collection in kSyncCollections) {
          for (final item in await engine.effectiveItems(collection)) {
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
      });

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
    return _withLive(
      (engine) => engine.enqueueDelete(
        collection: collection,
        itemId: itemId,
        leaseProfileId: leaseProfileId,
        kickFlush: false,
      ),
    );
  }

  @override
  Future<void> resolveTombstoneConflicts() =>
      _withLive((engine) async {
        for (final conflict in await engine.conflicts()) {
          if (conflict.localDeleted) {
            await engine.resolveConflictKeepLocal(
              conflict.collection,
              conflict.itemId,
            );
          }
        }
      });

  @override
  Future<AccountSyncFlush> flush() async {
    final live = liveSyncEngineOrNull(_engine);
    if (live == null) {
      return (pending: 0, conflicts: 0, errorCode: 'sync_unavailable');
    }
    return _flushOf(await live.syncNow());
  }

  @override
  Future<void> clearLocal() =>
      _withLive((engine) => engine.clearLoadedUser());
}
