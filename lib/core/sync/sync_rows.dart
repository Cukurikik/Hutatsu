import 'sync_engine.dart';
import 'sync_types.dart';

/// Shared adapter helpers for the 8 sync remotes. Each remote keeps
/// its pre-C5 row interface for its store; underneath, rows are
/// sync items in the C3 collections, profile scope rides in the
/// payload (`profile_id` absent = default profile, exactly as the
/// old table rows spelled it), and reads answer from the engine's
/// effective view after a push+pull run.

/// The engine a remote talks to: the injected one, else the
/// production shared instance, else an explicit fail-closed error
/// (never a guessed backend).
SyncEngine requireSyncEngine(SyncEngine? engine) {
  final resolved = engine ?? SyncEngine.shared;
  if (resolved == null) {
    throw const SyncException('sync_unavailable');
  }
  return resolved;
}

/// True when [payload] belongs to [profileId] scope (null = the
/// default profile, whose rows carry no `profile_id`).
bool syncRowInProfile(Map<String, dynamic> payload, String? profileId) {
  final rowProfile = payload['profile_id'];
  if (profileId == null) return rowProfile == null;
  return rowProfile == profileId;
}

/// Row view of an effective item, with the change-feed fields the
/// my-list store reads (`sync_id` / `sync_version` are the item's
/// `server_seq` under the C3 contract).
Map<String, dynamic> syncRowOf(SyncEffectiveItem item) => {
  ...?item.payload,
  'sync_id': item.serverSeq,
  'sync_version': item.serverSeq,
};

/// Runs a sync (push + pull) and throws the run's error when the
/// caller needs fresh server truth rather than a stale mirror.
/// Gate blocks and sign-in failures always throw; transient
/// network failures throw too, so stores keep their local copy and
/// their pending markers instead of merging a stale snapshot as if
/// it were current. A lease held by another device does not block
/// reads.
Future<void> syncOrThrow(SyncEngine engine) async {
  final result = await engine.syncNow();
  final error = result.errorCode;
  if (error != null && error != 'lease_held') {
    throw SyncException(error, block: result.block);
  }
}
