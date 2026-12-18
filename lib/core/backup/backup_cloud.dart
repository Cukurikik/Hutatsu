import 'dart:convert';

import '../sync/sync_engine.dart';
import '../sync/sync_rows.dart';
import '../sync/sync_types.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Transport seam over the `backups` sync collection (Cloudflare
/// C5), injectable so [BackupCloud] is unit-testable without a
/// live backend.
///
/// The C3 mutation cap binds backups too: a payload over 32 KB is
/// rejected explicitly at enqueue ([SyncException]
/// `payload_too_large`) and never truncated or split silently.
/// Chunked backup transport is a separate owner decision. Upload
/// is an exclusive operation, so its mutation carries the C4 lease
/// for the default profile scope.
class BackupRemote {
  BackupRemote({SyncEngine? engine}) : _engine = engine;

  final SyncEngine? _engine;
  SyncEngine get _sync => requireSyncEngine(_engine);

  static const String _itemId = 'backup';

  /// Queues the backup and waits for the sync run, throwing when
  /// it did not reach the server (offline, gate, lease, conflict,
  /// oversized) so the caller can report honestly instead of
  /// claiming a backup that only exists in the local queue.
  Future<void> upsertRow(Map<String, dynamic> row) async {
    final engine = _sync;
    await engine.enqueueUpsert(
      collection: 'backups',
      itemId: _itemId,
      payload: row,
      leaseProfileId: 'default',
      kickFlush: false,
    );
    final result = await engine.syncNow();
    if (result.errorCode != null) {
      throw SyncException(result.errorCode!, block: result.block);
    }
    if (result.pending > 0) {
      throw const SyncException('online_required');
    }
    final conflicts = await engine.conflicts();
    if (conflicts.any((c) => c.collection == 'backups')) {
      throw const SyncException('base_version_conflict');
    }
  }

  Future<Map<String, dynamic>?> getRow(String userKey) async {
    final engine = _sync;
    await syncOrThrow(engine);
    for (final item in await engine.effectiveItems('backups')) {
      if (item.itemId == _itemId && !item.deleted) return item.payload;
    }
    return null;
  }
}

/// Cloud transport for full-app backups.
///
/// Each signed-in account gets exactly one sync item in the
/// `backups` collection. [upload] is explicit and user-initiated,
/// so failures are not swallowed.
class BackupCloud {
  BackupCloud({BackupRemote? remote}) : _remote = remote ?? BackupRemote();

  final BackupRemote _remote;

  /// Upload [payload] as the account's cloud backup. Throws on
  /// failure — including an explicit `payload_too_large` when the
  /// serialized backup exceeds the 32 KB sync mutation cap.
  Future<void> upload(UserId userId, Map<String, dynamic> payload) async {
    await _remote.upsertRow({
      'user_key': userId,
      'payload': jsonEncode(payload),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  /// Download the backup payload from the cloud, or null when the
  /// account has none.
  Future<Map<String, dynamic>?> download(UserId userId) async {
    final row = await _remote.getRow(userId);
    if (row == null) return null;
    return jsonDecode(row['payload'] as String) as Map<String, dynamic>;
  }

  /// UTC timestamp of the last cloud backup, or null.
  Future<DateTime?> lastBackupAt(UserId userId) async {
    final row = await _remote.getRow(userId);
    if (row == null) return null;
    return DateTime.tryParse(row['updated_at'] as String? ?? '');
  }
}
