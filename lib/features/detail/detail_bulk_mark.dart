// Bulk mark watched/read for the detail episode/chapter list, with undo.
//
// Marking a whole season (or chapter run) in one tap is exactly the kind of
// action that goes wrong by one tap, so the flow is: the caller confirms
// first (count + scope, Cancel focused), then [applyBulkMark] snapshots
// every record it is about to touch and only then writes. The returned
// [BulkMarkSession] can put every snapshot back exactly — a half-watched
// episode keeps its position, a part-read chapter keeps its page — which
// unmarking one by one could not promise (unmark deletes/zeroes the row).
//
// Explicit marks follow the existing manual-mark pattern: they run in
// incognito (a deliberate request to record, not passive history), they are
// keyed to the active profile's bucket by the stores themselves, and the
// caller scrobbles the highest finished episode of the whole scope to
// connected trackers (never just the highest that changed: marking 1-40
// when 41-50 were already read must scrobble 50, not rewind the tracker
// to 40). Undo is local only — tracker progress is a high-water mark with no "unwatch" to
// send, and the confirmation copy says so before anything is written.
import '../../core/di/injector.dart';
import '../../core/models/episode.dart';
import '../../core/playback/resume_store.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/reading/read_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Who the bulk mark belongs to: owner + data profile, captured BEFORE
/// the snapshots and the first write. The stores key by whoever is
/// active at CALL time, so a profile/account switch mid-apply or
/// mid-undo would write one person's marks/snapshots into another
/// person's bucket. The identity is re-checked before every single
/// write; a mismatch aborts fail-closed, never redirected.
String? bulkMarkIdentity() {
  if (!sl.isRegistered<ViewerProfileStore>()) return null;
  final store = sl<ViewerProfileStore>();
  return '${store.ownerKey}:${store.dataProfileId}';
}

/// One applied bulk mark, undoable until the caller drops it.
class BulkMarkSession {
  BulkMarkSession._({
    required this.episodes,
    required this.isReading,
    required this.sourceId,
    required this.showId,
    required this.identity,
    required this.aborted,
    required this.scrobbleTarget,
    required Map<String, Object?> snapshots,
  }) : _snapshots = snapshots;

  /// The episodes/chapters that actually changed (already-finished and
  /// unavailable rows are never in here).
  final List<Episode> episodes;
  final bool isReading;

  /// The store key's source: for reading this is the source that owns the
  /// chapters (not the `zm` pseudo-source), for video the item's source —
  /// the same pairing the rows and the long-press menu already use.
  final SourceId sourceId;
  final ShowId showId;
  final String? identity;

  /// True when the owner/profile changed mid-apply and the remaining
  /// writes were aborted fail-closed. [episodes] then holds only what
  /// was actually written (still undoable once the original identity is
  /// active again) and [scrobbleTarget] is null: the tracker account
  /// may no longer be the one that marked.
  final bool aborted;

  /// The one tracker scrobble a bulk mark sends: the highest-numbered
  /// episode/chapter of the WHOLE scope that is finished after the mark,
  /// including rows finished before it. Progress is a high-water mark,
  /// so scrobbling only the highest CHANGED row would rewind a tracker
  /// that already sits higher. Null when [aborted] or no finished scope
  /// row carries a whole number a tracker could accept.
  final Episode? scrobbleTarget;
  final Map<String, Object?> _snapshots;

  int get count => episodes.length;

  /// Whether undo is still safe: same owner/profile as when applied.
  bool get canUndo => bulkMarkIdentity() == identity;

  /// Restore every snapshot. The identity is re-checked before EACH
  /// restore (not once up front): a profile/account switch mid-undo
  /// aborts the remaining restores fail-closed and returns false.
  /// Restores already done landed in the right bucket, and retrying
  /// after switching back re-restores every snapshot idempotently.
  Future<bool> undo() async {
    if (isReading) {
      final store = sl<ReadStore>();
      for (final e in episodes) {
        if (!canUndo) return false;
        await store.restoreSnapshot(
          sourceId,
          showId,
          ChapterId(e.id),
          _snapshots[e.id]! as ReadMarkSnapshot,
        );
      }
    } else {
      final store = sl<ResumeStore>();
      for (final e in episodes) {
        if (!canUndo) return false;
        await store.restoreMark(
          sourceId,
          showId,
          EpisodeId(e.id),
          _snapshots[e.id] as ResumeMark?,
        );
      }
    }
    // A switch during the last restore still reports failure, so the
    // caller keeps the session instead of claiming a clean undo.
    return canUndo;
  }
}

/// Which of [episodes] a bulk mark would actually change: available rows
/// not already finished LOCALLY. A tracker-only watched episode still
/// counts (the local mark is new information); an unavailable one never
/// does (marking an unaired episode watched would be inventing history).
List<Episode> bulkMarkTargets(
  List<Episode> episodes, {
  required bool isReading,
  required SourceId sourceId,
  required ShowId showId,
}) {
  bool locallyFinished(Episode e) => isReading
      ? sl<ReadStore>().finished(sourceId, showId, ChapterId(e.id))
      : (sl<ResumeStore>()
                .get(sourceId, showId, EpisodeId(e.id))
                ?.finished ??
            false);
  // One record per id: a source listing the same episode twice must not
  // inflate the confirmation count or snapshot the same row twice.
  final seen = <String>{};
  return [
    for (final e in episodes)
      if (e.available && !locallyFinished(e) && seen.add(e.id)) e,
  ];
}

/// Snapshot then mark every target watched/read. Call only after the user
/// confirmed; [targets] comes from [bulkMarkTargets]. [scope] is the
/// whole season/run the mark covers (targets plus already-finished and
/// unavailable rows); it decides [BulkMarkSession.scrobbleTarget] and
/// defaults to [targets] when the caller has no wider scope.
///
/// The owner/profile identity is captured before the snapshots and
/// re-checked before every write: a switch mid-apply aborts the
/// remaining writes fail-closed ([BulkMarkSession.aborted]) instead of
/// marking into the new profile's bucket.
Future<BulkMarkSession> applyBulkMark(
  List<Episode> targets, {
  required bool isReading,
  required SourceId sourceId,
  required ShowId showId,
  List<Episode>? scope,
}) async {
  final identity = bulkMarkIdentity();
  bool identityIntact() => bulkMarkIdentity() == identity;
  final snapshots = <String, Object?>{};
  final applied = <Episode>[];
  var aborted = false;
  if (isReading) {
    final store = sl<ReadStore>();
    for (final e in targets) {
      snapshots[e.id] = store.snapshot(sourceId, showId, ChapterId(e.id));
    }
    for (final e in targets) {
      if (!identityIntact()) {
        aborted = true;
        break;
      }
      await store.setRead(sourceId, showId, ChapterId(e.id), read: true);
      applied.add(e);
    }
  } else {
    final store = sl<ResumeStore>();
    for (final e in targets) {
      snapshots[e.id] = store.get(sourceId, showId, EpisodeId(e.id));
    }
    for (final e in targets) {
      if (!identityIntact()) {
        aborted = true;
        break;
      }
      await store.setWatched(sourceId, showId, EpisodeId(e.id), watched: true);
      applied.add(e);
    }
  }
  // A switch during the final write still aborts the scrobble: the
  // marks landed in the right bucket, but the tracker account that
  // would receive the scrobble may now be someone else's.
  if (!identityIntact()) aborted = true;

  Episode? scrobbleTarget;
  if (!aborted) {
    bool finished(Episode e) => isReading
        ? sl<ReadStore>().finished(sourceId, showId, ChapterId(e.id))
        : (sl<ResumeStore>().get(sourceId, showId, EpisodeId(e.id))?.finished ??
              false);
    for (final e in scope ?? targets) {
      final n = e.number;
      if (n == null || n <= 0 || n != n.truncateToDouble()) continue;
      if (!finished(e)) continue;
      if (scrobbleTarget == null || n > scrobbleTarget.number!) {
        scrobbleTarget = e;
      }
    }
  }
  return BulkMarkSession._(
    episodes: List.unmodifiable(applied),
    isReading: isReading,
    sourceId: sourceId,
    showId: showId,
    identity: identity,
    aborted: aborted,
    scrobbleTarget: scrobbleTarget,
    snapshots: snapshots,
  );
}
