// Batch download planning for one season (video) or one volume
// (manga/novel chapters): storage budget, unwatched-first priority and
// the Kids/NSFW gate. Pure logic, no Flutter, no services — the sheet
// and the download actions feed it plain values so every rule here is
// unit-testable without a device.
import '../../core/models/episode.dart';
import 'package:hutatsu/core/collections/dedupe.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Why a batch download must not start. Null from [batchDownloadGate]
/// means the batch may proceed.
enum BatchDownloadGateBlock {
  /// Kids profile + a title reported adult.
  kidsAdult,

  /// Kids profile + adult flag never reported. `isAdult == false` is
  /// only evidence when the provider actually sent the flag, so an
  /// unreported flag proves nothing and fails closed for Kids.
  kidsUnknownAdult,

  /// Adult title while the NSFW toggle is off.
  nsfwNotAllowed,

  /// Adult title before the viewer identity finished loading — the
  /// Kids check cannot be trusted yet, so fail closed.
  identityUnloaded,
}

/// Kids/NSFW gate for batch downloads, fail-closed.
///
/// A batch queues a whole season/volume at once, so it gets the strict
/// reading: adult titles need the NSFW toggle on, a loaded identity and
/// a non-Kids profile; a Kids profile may only batch a title explicitly
/// reported non-adult. Non-Kids profiles keep today's behaviour for
/// unreported flags (most sources never send one).
BatchDownloadGateBlock? batchDownloadGate({
  required bool isKids,
  required bool identityLoaded,
  required bool isAdult,
  required bool adultFlagReported,
  required bool nsfwAllowed,
}) {
  if (isAdult) {
    if (isKids) return BatchDownloadGateBlock.kidsAdult;
    if (!identityLoaded) return BatchDownloadGateBlock.identityUnloaded;
    if (!nsfwAllowed) return BatchDownloadGateBlock.nsfwNotAllowed;
    return null;
  }
  if (isKids && !adultFlagReported) {
    return BatchDownloadGateBlock.kidsUnknownAdult;
  }
  return null;
}

/// The result of planning one batch: which episodes to queue, in
/// priority order, and what was left out and why.
class BatchDownloadPlan {
  const BatchDownloadPlan({
    required this.episodes,
    required this.skippedUnavailable,
    required this.skippedFinished,
    required this.excludedByBudget,
    required this.estimatedBytes,
    required this.budgetEnforced,
  });

  /// Episodes to queue: in-progress first, then unwatched, then (only
  /// when the caller asked to include them) finished — each tier in
  /// episode-number order.
  final List<Episode> episodes;

  /// Already downloaded or already queued/in flight.
  final int skippedUnavailable;

  /// Finished episodes left out (0 when finished were included).
  final int skippedFinished;

  /// Priority episodes that did not fit the storage budget.
  final int excludedByBudget;

  /// Estimated total bytes for [episodes], or null when no per-episode
  /// estimate exists. Always wears a "~" in the UI.
  final int? estimatedBytes;

  /// True only when a budget was set AND a solid estimate let the plan
  /// actually trim to it. A budget with no solid estimate is reported
  /// honestly as unenforced instead of silently pretending.
  final bool budgetEnforced;
}

/// Plans a one-season batch download.
///
/// Priority is unwatched-first: the episode being watched (resume
/// target) leads, then unwatched episodes in number order; finished
/// episodes are skipped unless [includeFinished]. Downloaded/queued
/// episodes ([unavailableIds]) are always skipped — re-queueing them
/// is a no-op in the download manager anyway, and counting them would
/// inflate the size estimate.
///
/// [budgetBytes] trims the priority list to what fits, but only when
/// [perEpisodeBytes] is a solid estimate ([estimateSolid]); a guess
/// must never drop episodes the user asked for. Free-space warnings
/// stay with the caller (the sheet already warns and lets the user
/// download anyway) — the budget is the user's own cap, so it trims.
BatchDownloadPlan planBatchDownload({
  required List<Episode> episodes,
  Set<EntityId> finishedIds = const {},
  Set<EntityId> inProgressIds = const {},
  Set<EntityId> unavailableIds = const {},
  int? perEpisodeBytes,
  bool estimateSolid = false,
  int? budgetBytes,
  bool includeFinished = false,
}) {
  final unique = dedupeBy(episodes, (e) => e.url);
  var skippedUnavailable = 0;
  var skippedFinished = 0;
  final inProgress = <Episode>[];
  final unwatched = <Episode>[];
  final finished = <Episode>[];
  for (final ep in unique) {
    if (unavailableIds.contains(ep.id)) {
      skippedUnavailable++;
    } else if (finishedIds.contains(ep.id)) {
      if (includeFinished) {
        finished.add(ep);
      } else {
        skippedFinished++;
      }
    } else if (inProgressIds.contains(ep.id)) {
      inProgress.add(ep);
    } else {
      unwatched.add(ep);
    }
  }
  int byNumber(Episode a, Episode b) {
    final n = (a.number ?? 0).compareTo(b.number ?? 0);
    if (n != 0) return n;
    final t = a.title.toLowerCase().compareTo(b.title.toLowerCase());
    return t != 0 ? t : a.id.compareTo(b.id);
  }

  inProgress.sort(byNumber);
  unwatched.sort(byNumber);
  finished.sort(byNumber);
  final priority = [...inProgress, ...unwatched, ...finished];

  final perEp = (perEpisodeBytes != null && perEpisodeBytes > 0)
      ? perEpisodeBytes
      : null;
  final canEnforce =
      budgetBytes != null && budgetBytes > 0 && perEp != null && estimateSolid;
  if (!canEnforce) {
    return BatchDownloadPlan(
      episodes: priority,
      skippedUnavailable: skippedUnavailable,
      skippedFinished: skippedFinished,
      excludedByBudget: 0,
      estimatedBytes: perEp == null ? null : perEp * priority.length,
      budgetEnforced: false,
    );
  }
  final kept = <Episode>[];
  var total = 0;
  for (final ep in priority) {
    if (total + perEp > budgetBytes) break;
    kept.add(ep);
    total += perEp;
  }
  return BatchDownloadPlan(
    episodes: kept,
    skippedUnavailable: skippedUnavailable,
    skippedFinished: skippedFinished,
    excludedByBudget: priority.length - kept.length,
    estimatedBytes: total,
    budgetEnforced: true,
  );
}

/// Volume number stated in a chapter title ("Vol. 3", "Volume 12",
/// "vol 2"), or null when the title states none. Deliberately does
/// not guess a volume from the chapter number — sources that do not
/// state volumes get the existing next-N/range presets, not a
/// fabricated grouping.
int? chapterVolumeOf(Episode chapter) {
  final m = RegExp(
    r'\bvol(?:ume)?\.?\s*(\d+)',
    caseSensitive: false,
  ).firstMatch(chapter.title);
  if (m == null) return null;
  final v = int.tryParse(m.group(1)!);
  return (v != null && v > 0) ? v : null;
}

/// The rest of the volume the reader is about to enter: chapters from
/// [startIndex] forward that belong to the same stated volume as the
/// first available chapter at/after [startIndex], skipping downloaded/
/// queued chapters. Empty when that chapter states no volume (the
/// caller then hides the volume preset instead of inventing one).
/// Stops at the first chapter of a different stated volume; chapters
/// with no stated volume inside the run are kept (sources often label
/// only the volume's first chapter).
({int volume, List<Episode> chapters})? selectNextVolumeChapters({
  required List<Episode> chapters,
  required int startIndex,
  Set<WebUrl> unavailableUrls = const {},
}) {
  if (chapters.isEmpty || startIndex < 0 || startIndex >= chapters.length) {
    return null;
  }
  var first = startIndex;
  while (first < chapters.length &&
      unavailableUrls.contains(chapters[first].url)) {
    first++;
  }
  if (first >= chapters.length) return null;
  final volume = chapterVolumeOf(chapters[first]);
  if (volume == null) return null;
  final out = <Episode>[];
  for (var i = first; i < chapters.length; i++) {
    final v = chapterVolumeOf(chapters[i]);
    if (v != null && v != volume) break;
    if (!unavailableUrls.contains(chapters[i].url)) out.add(chapters[i]);
  }
  final unique = dedupeBy(out, (c) => c.url);
  if (unique.isEmpty) return null;
  return (volume: volume, chapters: unique);
}
