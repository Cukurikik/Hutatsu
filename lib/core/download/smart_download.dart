import '../mode/content_mode.dart';
import '../models/episode.dart';

/// Smart downloads (ronde 68, pilihan 7): "download the next N
/// episodes/chapters, Wi-Fi only, a GB cap, delete after finishing" on top of
/// the existing download engines.
///
/// This file is the PURE planner: values in, a plan out, no IO. The executor
/// (`smart_download_service.dart`) applies the plan through the existing
/// `enqueueEpisodes` / `enqueueMany` / `delete` / `remove` paths and
/// revalidates every action immediately before running it, because a plan can
/// go stale between planning and execution (the user pins, watches, deletes,
/// or switches profile in between).
///
/// Honesty rules baked into the planner:
/// * Opt-in, default OFF. Nothing here runs while disabled — no enqueue, no
///   eviction, no stamping.
/// * The GB cap counts ONLY the active profile's smart pool (origin=smart,
///   status done). Manual downloads are never counted and never evicted, so
///   the UI shows the smart pool separately from the total.
/// * A done smart item whose size is unknown (SAF `content://` files cannot
///   be stat'ed, so `bytesTotal` stays 0) is NOT counted as 0 bytes: while
///   such an item exists and a cap is set, no new smart download starts.
/// * "Finished" per episode is INFERRED from the one history row per show:
///   number below the history number, or equal and history finished. No
///   history / unknown number = not finished = never an eviction candidate.
/// * Eviction only ever touches origin=smart + active profile + done +
///   inferred-finished + unpinned + non-torrent items, oldest-finished
///   first, and stops as soon as the pool is at or under the cap. If the
///   pool stays over the cap, smart enqueueing stops with a label — nothing
///   is force-deleted and manual downloads stay allowed.
/// * The download budget (v2) is a TOTAL-storage gate on top of the
///   smart-pool cap: every done/active download counts toward it —
///   manual, smart, any profile — and so do the partial bytes a
///   failed/canceled download left on disk (`.part` pages, a partial
///   MP4), because they all occupy the same disk. A failed/canceled
///   partial that cannot be measured is unknown, never 0. It only
///   ever HOLDS new smart downloads; it never blocks a
///   manual download the user asked for, and it never deletes
///   anything by itself (eviction stays governed solely by the
///   opt-in cap / delete-after-finished rules above). Unknown sizes
///   fail safe: while any done/active item's final size is unknown,
///   or one unknown-estimate item was already reserved this cycle,
///   further smart downloads hold with an explicit reason instead of
///   pretending the projection fits. At most one unknown-estimate
///   item starts per cycle, and only while known usage is provably
///   under the budget, so an unknown size can never stack up. The
///   one exception is a single DUE smart retry per cycle: an
///   unmeasured partial (its own, or a manual failed/canceled one)
///   must not lock that retry — and with it all smart downloads —
///   forever, so one due retry may start through the unknown hold
///   while known usage is provably under the limit; every other
///   smart item still holds. Without a due retry the hold is
///   fail-safe as before. A retry's budget projection is
///   max(partial already counted, estimate), never their sum.
/// * The Wi-Fi gate is a START gate: a download already running is not
///   killed when the network turns metered (the three engines have no
///   uniform pause). Unknown network = held, fail-safe.

/// Where a download came from. Records saved before ronde 68 have no origin
/// field and read back as [manual] — they can never be auto-evicted.
enum DownloadOrigin {
  manual,
  smart;

  static DownloadOrigin fromName(String? name) =>
      name == 'smart' ? DownloadOrigin.smart : DownloadOrigin.manual;
}

/// What the network gate could prove about the current connection.
/// [wifi] means "proven unmetered" (Wi-Fi or ethernet on Android).
/// [unknown] is the fail-safe state: no signal on this platform, a channel
/// error, or no active network — treated like metered when Wi-Fi-only is on.
enum NetworkGateState { wifi, metered, none, unknown }

/// Injectable seam for the Wi-Fi-only gate.
abstract interface class NetworkGate {
  Future<NetworkGateState> state();
}

/// The user's smart-download rules for ONE profile. Stored per profile in
/// `DownloadPrefs`; this is the immutable snapshot the planner reads.
class SmartDownloadPrefs {
  const SmartDownloadPrefs({
    this.enabled = false,
    this.count = 3,
    this.wifiOnly = true,
    this.capBytes = 0,
    this.budgetBytes = 0,
    this.deleteFinished = false,
    this.capCorrupt = false,
    this.budgetCorrupt = false,
  });

  /// Opt-in. Default OFF — smart downloads never start unasked.
  final bool enabled;

  /// How many next episodes/chapters per followed show. Clamped 0..10 by
  /// the planner; 0 means "enqueue nothing" (eviction rules still apply).
  final int count;

  /// Only START smart downloads on a proven-unmetered network.
  final bool wifiOnly;

  /// Cap for the active profile's smart pool, in bytes. 0 = no cap.
  /// This is NOT a disk cap and does not count manual downloads.
  final int capBytes;

  /// Total download-storage budget in bytes. 0 = no budget (default).
  /// Unlike [capBytes] this counts ALL downloads (manual + smart,
  /// every profile, done + active); exceeding it only holds new
  /// smart downloads — manual downloads are never blocked and no
  /// file is ever deleted to satisfy the budget.
  final int budgetBytes;

  /// Delete a smart item once it is inferred finished, without waiting
  /// for the cap. Separate toggle, default OFF. Pin/manual/other-profile
  /// protections still apply.
  final bool deleteFinished;

  /// The stored cap/budget value was present but unreadable (wrong
  /// type or negative — a bad write or hand-edited backup). The byte
  /// value reads 0, but that must NOT silently mean "no limit":
  /// while corrupt, smart starts hold explicitly (unknown-size)
  /// until the user sets a real value or turns the limit off in
  /// settings, which rewrites the stored value. Fail-safe toward
  /// holding, never fail-open toward unlimited.
  final bool capCorrupt;
  final bool budgetCorrupt;

  static const int countMin = 1;
  static const int countMax = 10;
  static const int bytesPerGb = 1 << 30;

  int get clampedCount => count.clamp(0, countMax);
  int get clampedCapBytes => capBytes < 0 ? 0 : capBytes;
  int get clampedBudgetBytes => budgetBytes < 0 ? 0 : budgetBytes;

  SmartDownloadPrefs copyWith({
    bool? enabled,
    int? count,
    bool? wifiOnly,
    int? capBytes,
    int? budgetBytes,
    bool? deleteFinished,
    bool? capCorrupt,
    bool? budgetCorrupt,
  }) => SmartDownloadPrefs(
    enabled: enabled ?? this.enabled,
    count: count ?? this.count,
    wifiOnly: wifiOnly ?? this.wifiOnly,
    capBytes: capBytes ?? this.capBytes,
    budgetBytes: budgetBytes ?? this.budgetBytes,
    deleteFinished: deleteFinished ?? this.deleteFinished,
    capCorrupt: capCorrupt ?? this.capCorrupt,
    budgetCorrupt: budgetCorrupt ?? this.budgetCorrupt,
  );
}

/// Why a show's next items (or one item) were held back this cycle.
enum SmartHoldReason {
  optInOff,
  waitingWifi,
  storageFull,
  unknownSize,
  anchorMissing,
  noHistory,
  retryBackoff,
  retryExhausted,
  unsupported,
  manualFirst,

  /// Known total download usage already reaches the user's budget,
  /// or this item's solid estimate would push the projection past
  /// it. Manual downloads still work; nothing is auto-deleted.
  budgetExceeded,

  /// The budget projection cannot be proven: a done/active item's
  /// final size is unknown, or an unknown-estimate item was already
  /// reserved this cycle. Fail-safe hold, never counted as 0 bytes.
  budgetUnknownSize,
}

/// Broad lifecycle bucket the planner reasons about. `finalizing` and
/// `paused` are deliberately in [active]: `DownloadRecord.isActive` omits
/// finalizing, and treating a finalizing file as evictable (or re-queueable)
/// would corrupt it.
enum SmartItemStatus { done, active, failed, unsupported, canceled }

/// Unified read-only view of one video record or chapter download, so the
/// pool/eviction rules are written (and tested) once for both engines.
class SmartItem {
  const SmartItem({
    required this.id,
    required this.isChapter,
    required this.origin,
    required this.profileId,
    required this.pinned,
    required this.status,
    required this.bytes,
    required this.createdAt,
    required this.sourceId,
    required this.showId,
    this.showUrl,
    this.number,
    this.isTorrent = false,
    this.mode,
    this.finishedObservedAtMs,
    this.smartAttempts = 0,
    this.nextRetryAtMs,
    this.error,
  });

  final String id;
  final bool isChapter;
  final DownloadOrigin origin;

  /// Owning profile for smart items; null for manual/legacy records.
  final String? profileId;
  final bool pinned;
  final SmartItemStatus status;

  /// Recorded size; 0 on a done item means UNKNOWN (SAF), never "free".
  /// On a failed/canceled item this is the partial bytes left on disk
  /// (chapter `.part` pages, a partial MP4 measured from progress);
  /// 0 there means the partial could not be measured — also unknown,
  /// never "free". The host converts a video record's expected total
  /// into this partial figure for failed/canceled records.
  final int bytes;
  final int createdAt;
  final String sourceId;
  final String showId;
  final String? showUrl;
  final double? number;
  final bool isTorrent;

  /// Exact content mode when the engine knows it (video = anime, chapter =
  /// manga/novel). Null only for legacy/test items, where [isChapter]
  /// still separates video from chapter. An anchor from another mode
  /// must never prove this item finished: an aggregator can reuse the
  /// same source+show id across modes (review R68 HIGH 1).
  final ContentMode? mode;

  /// When the planner first observed this item inferred-finished. Eviction
  /// order is oldest-observed first; an unstamped item is stamped this
  /// cycle and only becomes evictable next cycle (one honest grace cycle).
  final int? finishedObservedAtMs;
  final int smartAttempts;
  final int? nextRetryAtMs;

  /// Chapter failure message; null on a failed chapter means
  /// INTERRUPTED (kill / background-window pause), not a real
  /// failure — it must not consume a smart retry attempt
  /// (fix2 F2). Null for video items.
  final String? error;

  bool get sizeUnknown => status == SmartItemStatus.done && bytes <= 0;
}

/// The progress anchor for one show: the single history row (watch or read)
/// of the ACTIVE profile. Without an anchor there is no "next" — the planner
/// never guesses a starting point for a subscribed-but-unwatched show.
class SmartAnchor {
  const SmartAnchor({
    required this.sourceId,
    required this.showId,
    this.showUrl,
    required this.episodeId,
    required this.episodeUrl,
    this.number,
    required this.finished,
    required this.updatedAt,
    this.mode = ContentMode.anime,
    this.category = 'sub',
  });

  final String sourceId;
  final String showId;
  final String? showUrl;
  final String episodeId;
  final String episodeUrl;
  final double? number;
  final bool finished;
  final int updatedAt;
  final ContentMode mode;
  final String category;

  String get showKey => '$sourceId|$showId|${mode.name}';
}

/// One followed show offered to the planner: its anchor (null = subscribed
/// but never watched/read), the fresh provider episode/chapter list, and
/// which of those already have a download record.
class SmartShowInput {
  const SmartShowInput({
    required this.sourceId,
    required this.showId,
    required this.showTitle,
    this.showUrl,
    this.cover,
    this.coverHeaders,
    this.mode = ContentMode.anime,
    this.category = 'sub',
    this.quality = 'best',
    this.malId,
    this.anchor,
    required this.episodes,
    this.existingByEpisodeId = const {},
    this.existingByUrl = const {},
    this.estimatedBytesByEpisodeId = const {},
  });

  final String sourceId;
  final String showId;
  final String showTitle;
  final String? showUrl;
  final String? cover;
  final Map<String, String>? coverHeaders;
  final ContentMode mode;
  final String category;
  final String quality;
  final int? malId;
  final SmartAnchor? anchor;
  final List<Episode> episodes;

  /// Existing download state keyed by episode id / episode url, so the
  /// window can count done/active items without shifting (the N window is
  /// a storage window, not "N more on top of what exists").
  final Map<String, SmartItem> existingByEpisodeId;
  final Map<String, SmartItem> existingByUrl;

  /// Solid size estimates only (bytes). Absent = unknown; unknown is
  /// allowed to enqueue and reconciled after it lands — estimates are
  /// never treated as exact promises.
  final Map<String, int> estimatedBytesByEpisodeId;

  String get showKey => '$sourceId|$showId|${mode.name}';
  bool get isChapter => mode != ContentMode.anime;
}

/// One episode/chapter the executor should enqueue through the existing
/// engine for its show.
class SmartEnqueue {
  const SmartEnqueue({required this.show, required this.episode});

  final SmartShowInput show;
  final Episode episode;
}

/// The planner's output for one cycle.
class SmartPlan {
  const SmartPlan({
    this.enqueue = const [],
    this.evict = const [],
    this.stampFinishedIds = const [],
    this.holds = const {},
    this.poolBytes = 0,
    this.poolUnknownCount = 0,
    this.budgetUsageBytes = 0,
    this.budgetUnknownCount = 0,
    this.budgetExceeded = false,
    this.storageFull = false,
    this.waitingWifi = false,
    this.capCorrupt = false,
    this.budgetCorrupt = false,
  });

  /// Ordered: most-recently-progressed show first, episode order within.
  final List<SmartEnqueue> enqueue;

  /// Ordered oldest-finished first; stops as soon as the pool fits.
  final List<SmartItem> evict;

  /// Items first observed finished this cycle; stamp, don't evict yet.
  final List<String> stampFinishedIds;

  /// Per-show hold reason (showKey → reason) for honest UI labels.
  final Map<String, SmartHoldReason> holds;

  /// Known bytes in the active profile's smart done pool.
  final int poolBytes;

  /// Done smart items whose size is unknown (SAF). Never counted as 0.
  final int poolUnknownCount;

  /// Known bytes of ALL downloads that occupy disk (manual + smart,
  /// every profile; done/active plus failed/canceled partials) after
  /// the evictions this plan may credit (see `creditedEvictIds` in
  /// [planSmartDownloads]). This is the budget projection base;
  /// unknown sizes are in [budgetUnknownCount], never folded in as 0.
  final int budgetUsageBytes;

  /// Items whose size is unknown for the budget gate (see
  /// [smartBudgetSizeUnknown]).
  final int budgetUnknownCount;

  /// A budget is set and known usage already reaches it, so no new
  /// smart download can provably fit.
  final bool budgetExceeded;

  /// Pool still over the cap after every legal eviction.
  final bool storageFull;

  /// Enqueueing held by the Wi-Fi gate this cycle.
  final bool waitingWifi;

  /// Stored cap/budget unreadable: starts hold explicitly instead
  /// of reading as "no limit" (see [SmartDownloadPrefs.capCorrupt]).
  final bool capCorrupt;
  final bool budgetCorrupt;

  bool get isEmpty =>
      enqueue.isEmpty && evict.isEmpty && stampFinishedIds.isEmpty;
}

/// Bounded smart retry: at most [smartMaxAttempts] automatic attempts with
/// exponential backoff. Holds (Wi-Fi/storage) never consume an attempt;
/// `unsupported` (e.g. DASH-only) is terminal for smart downloads.
const int smartMaxAttempts = 3;

/// Longest legitimate retry backoff. A `nextRetryAtMs` further out than
/// this cannot have been written by the retry scheduler — the device
/// clock moved backwards after the failure was recorded — so it is
/// treated as due instead of holding the retry for the whole skew
/// (attempts stay bounded either way).
const int smartMaxRetryDelayMs = 6 * 60 * 60 * 1000;

int smartRetryDelayMs(int attemptsSoFar) {
  // 15m, 30m, 1h, … capped at 6h. attemptsSoFar is 1-based after a failure.
  final shift = (attemptsSoFar - 1).clamp(0, 5);
  final ms = 15 * 60 * 1000 * (1 << shift);
  return ms > smartMaxRetryDelayMs ? smartMaxRetryDelayMs : ms;
}

/// Does [anchor]'s mode match [item]'s kind? Video items only ever
/// finish against a watch (anime) anchor; chapter items only against a
/// read (manga/novel) anchor, and manga never against novel when the
/// exact mode is known.
bool smartAnchorMatchesItem(SmartItem item, SmartAnchor anchor) {
  final mode = item.mode;
  if (mode != null) return mode == anchor.mode;
  return item.isChapter == (anchor.mode != ContentMode.anime);
}

/// The one existing-record verdict, shared by the planner and the
/// executor's dispatch revalidation so a record that changed between
/// planning and dispatch (unsupported, exhausted, backoff, another
/// profile's smart record) is held by exactly the same rules.
/// `blocked` with a null reason is a silent skip (already covered,
/// manual, or another profile's record — never hijacked/overwritten).
({bool blocked, SmartHoldReason? reason}) smartExistingVerdict({
  required SmartItem? existing,
  required String activeProfileId,
  required int nowMs,
}) {
  if (existing == null) return (blocked: false, reason: null);
  if (existing.status == SmartItemStatus.done ||
      existing.status == SmartItemStatus.active) {
    return (blocked: true, reason: null); // counts toward the window
  }
  if (existing.origin == DownloadOrigin.manual) {
    return (blocked: true, reason: null); // never hijack a manual record
  }
  if (existing.profileId != activeProfileId) {
    // Another profile's smart record (or one with no owner): re-queueing
    // it here would transfer ownership to the active profile, which
    // could then evict what the other profile downloaded.
    return (blocked: true, reason: null);
  }
  if (existing.status == SmartItemStatus.unsupported) {
    return (blocked: true, reason: SmartHoldReason.unsupported);
  }
  if (existing.status == SmartItemStatus.failed) {
    if (existing.smartAttempts >= smartMaxAttempts) {
      return (blocked: true, reason: SmartHoldReason.retryExhausted);
    }
    final retryAt = existing.nextRetryAtMs;
    if (retryAt != null &&
        retryAt > nowMs &&
        retryAt - nowMs <= smartMaxRetryDelayMs) {
      return (blocked: true, reason: SmartHoldReason.retryBackoff);
    }
    // retryAt further out than any real backoff = clock skew; due now.
  }
  // Failed-and-due or canceled smart record of this profile: re-enqueue.
  return (blocked: false, reason: null);
}

/// Is [item] a smart retry that is due right now for
/// [activeProfileId]? The one item class allowed through an
/// unknown-size hold (one per cycle): a failed/canceled smart
/// record of this profile whose bounded retry is due. Shared by
/// the planner, the executor's pre-fetch gate (which must not
/// return before fetching when a due retry could use the slot),
/// and dispatch revalidation.
bool smartIsDueRetry(
  SmartItem item, {
  required String activeProfileId,
  required int nowMs,
}) {
  if (item.status != SmartItemStatus.failed &&
      item.status != SmartItemStatus.canceled) {
    return false;
  }
  return !smartExistingVerdict(
    existing: item,
    activeProfileId: activeProfileId,
    nowMs: nowMs,
  ).blocked;
}

/// Is [item] inferred finished for [anchor]? Same source and show (id or
/// url), both numbers known, and the item sits before the anchor — or at
/// the anchor with the anchor itself finished. Anything unprovable is
/// NOT finished.
bool smartItemInferredFinished(SmartItem item, SmartAnchor? anchor) {
  if (anchor == null) return false;
  if (!smartAnchorMatchesItem(item, anchor)) return false;
  if (item.sourceId != anchor.sourceId) return false;
  final sameShow =
      item.showId == anchor.showId ||
      (item.showUrl != null &&
          anchor.showUrl != null &&
          item.showUrl == anchor.showUrl);
  if (!sameShow) return false;
  final n = item.number;
  final a = anchor.number;
  if (n == null || a == null) return false;
  if (n < a) return true;
  if (n == a) return anchor.finished;
  return false;
}

/// The one eviction-candidate predicate, shared by planner and executor
/// revalidation. Every "never delete" rule lives here.
bool smartIsEvictionCandidate({
  required SmartItem item,
  required String activeProfileId,
  required SmartAnchor? anchor,
}) {
  if (item.origin != DownloadOrigin.smart) return false; // manual/legacy
  if (item.profileId != activeProfileId) return false; // other profile
  if (item.pinned) return false;
  if (item.isTorrent) return false; // torrent consent/seeding regime
  if (item.status != SmartItemStatus.done) return false; // active/failed/…
  return smartItemInferredFinished(item, anchor);
}

/// Total order for eviction: oldest finished-observed first (clamped to
/// [nowMs] so a device clock jump can't make an item immortal), then
/// oldest created, then smallest number, then id. Deterministic across
/// runs, including ties.
int smartEvictionCompare(SmartItem a, SmartItem b, int nowMs) {
  int stamp(SmartItem i) {
    final s = i.finishedObservedAtMs ?? nowMs;
    return s > nowMs ? nowMs : s;
  }

  var c = stamp(a).compareTo(stamp(b));
  if (c != 0) return c;
  c = a.createdAt.compareTo(b.createdAt);
  if (c != 0) return c;
  c = (a.number ?? double.infinity).compareTo(b.number ?? double.infinity);
  if (c != 0) return c;
  return a.id.compareTo(b.id);
}

/// Selects the N-window starting at [startIndex] in provider order.
/// Done/active items inside the window COUNT toward N (it is a storage
/// window); duplicate numbers (release groups) count once, first wins;
/// gaps and decimals follow list order — no number arithmetic invents
/// episodes that the source does not list.
List<Episode> smartWindow(List<Episode> episodes, int startIndex, int count) {
  if (count <= 0 || startIndex < 0 || startIndex >= episodes.length) {
    return const [];
  }
  final out = <Episode>[];
  final seenNumbers = <double>{};
  final seenUrls = <String>{};
  for (var i = startIndex; i < episodes.length && out.length < count; i++) {
    final ep = episodes[i];
    if (!seenUrls.add(ep.url)) continue;
    final n = ep.number;
    if (n != null && !seenNumbers.add(n)) continue;
    out.add(ep);
  }
  return out;
}

/// Largest int64 value; byte sums saturate here instead of wrapping
/// negative, which would read as "plenty of room" to every gate.
const int smartMaxBytes = 9223372036854775807;

/// `a + b` for byte counts, clamped to [smartMaxBytes]. Negative
/// inputs (corrupt records) count as 0.
int smartSaturatingAdd(int a, int b) {
  final x = a < 0 ? 0 : a;
  final y = b < 0 ? 0 : b;
  if (x > smartMaxBytes - y) return smartMaxBytes;
  return x + y;
}

/// Would reserving [estimateBytes] on top of [reservedBytes] pass
/// [limitBytes]? Exactly-at-limit fits. Computed by subtraction so
/// near-int64 values cannot wrap past the gate.
bool smartProjectionExceeds({
  required int reservedBytes,
  required int estimateBytes,
  required int limitBytes,
}) {
  if (estimateBytes <= 0) return reservedBytes > limitBytes;
  if (reservedBytes >= limitBytes) return true;
  return estimateBytes > limitBytes - reservedBytes;
}

/// Is [item]'s size unprovable for the budget gate? A done item with
/// no recorded size (SAF), an active item with no expected size, an
/// active chapter (its recorded bytes are only the pages fetched so
/// far, so the final size is still unknown), and a failed/canceled
/// item whose partial bytes could not be measured (0 recorded) —
/// a `.part` folder / partial MP4 is real disk usage, never free.
/// Unsupported items never started downloading and occupy no budget.
bool smartBudgetSizeUnknown(SmartItem item) => switch (item.status) {
  SmartItemStatus.done ||
  SmartItemStatus.active => item.bytes <= 0 ||
      (item.isChapter && item.status == SmartItemStatus.active),
  SmartItemStatus.failed || SmartItemStatus.canceled => item.bytes <= 0,
  SmartItemStatus.unsupported => false,
};

/// Does [item] occupy disk for the budget gate? Done/active items
/// plus failed/canceled partials; unsupported never landed bytes.
bool smartBudgetCounts(SmartItem item) =>
    item.status != SmartItemStatus.unsupported;

/// Total known download usage for the budget gate: every counted
/// item regardless of origin or profile (one shared disk), plus how
/// many of them have an unknown size. Recorded bytes of an active
/// chapter count as usage-so-far AND as unknown-final; recorded
/// bytes of a failed/canceled item are its measured partial.
/// The sum saturates at [smartMaxBytes] instead of wrapping.
({int bytes, int unknownCount}) smartBudgetUsage(List<SmartItem> items) {
  var bytes = 0;
  var unknown = 0;
  for (final i in items) {
    if (!smartBudgetCounts(i)) continue;
    if (i.bytes > 0) bytes = smartSaturatingAdd(bytes, i.bytes);
    if (smartBudgetSizeUnknown(i)) unknown++;
  }
  return (bytes: bytes, unknownCount: unknown);
}

/// Plans one smart-download cycle. Pure: same inputs, same plan.
SmartPlan planSmartDownloads({
  required SmartDownloadPrefs prefs,
  required String activeProfileId,
  required List<SmartItem> items,
  required List<SmartShowInput> shows,
  required NetworkGateState network,
  required int nowMs,

  /// History anchors for eviction inference, independent of [shows] so
  /// the executor can stamp/evict from local history alone, before (and
  /// without) fetching any provider episode list. Show anchors win on
  /// conflict; both describe the same history row.
  List<SmartAnchor> anchors = const [],

  /// Which of this plan's evictions the budget/cap projections may
  /// credit as freed space. Null (the pure-plan default) credits
  /// every planned eviction, because the plan is executed whole:
  /// evict first, then enqueue. An executor that splits the plan —
  /// stamp/evict in one pass, enqueue from a replan whose evict list
  /// it deliberately does NOT execute (grace cycle, failed delete) —
  /// must pass only the ids it actually evicted this cycle, so a
  /// phantom credit can never push the real total past the budget.
  Set<String>? creditedEvictIds,
}) {
  if (!prefs.enabled) {
    return const SmartPlan();
  }
  final cap = prefs.clampedCapBytes;
  final anchorsByShow = <String, SmartAnchor>{
    for (final a in anchors) a.showKey: a,
  };
  for (final s in shows) {
    final a = s.anchor;
    if (a != null) anchorsByShow[s.showKey] = a;
  }
  SmartAnchor? anchorFor(SmartItem item) {
    // Match by source+show AND mode: a video item's anchor is the watch
    // row, a chapter's is the read row. The same source+show id can
    // exist in both modes on an aggregator, and reading progress must
    // never prove a video finished (or the reverse).
    for (final a in anchorsByShow.values) {
      if (smartAnchorMatchesItem(item, a) &&
          a.sourceId == item.sourceId &&
          (a.showId == item.showId ||
              (item.showUrl != null && a.showUrl == item.showUrl))) {
        return a;
      }
    }
    return null;
  }

  // ── Pool accounting (active profile smart done only) ──────────────────
  final pool = items
      .where(
        (i) =>
            i.origin == DownloadOrigin.smart &&
            i.profileId == activeProfileId &&
            i.status == SmartItemStatus.done,
      )
      .toList();
  var poolBytes = 0;
  var poolUnknown = 0;
  for (final i in pool) {
    if (i.sizeUnknown) {
      poolUnknown++;
    } else {
      poolBytes = smartSaturatingAdd(poolBytes, i.bytes);
    }
  }

  // ── Stamp newly-finished, collect eviction candidates ─────────────────
  final stampIds = <String>[];
  final candidates = <SmartItem>[];
  for (final item in pool) {
    if (!smartIsEvictionCandidate(
      item: item,
      activeProfileId: activeProfileId,
      anchor: anchorFor(item),
    )) {
      continue;
    }
    if (item.finishedObservedAtMs == null) {
      stampIds.add(item.id);
    } else {
      candidates.add(item);
    }
  }
  candidates.sort((a, b) => smartEvictionCompare(a, b, nowMs));

  // ── Eviction selection ────────────────────────────────────────────────
  final evict = <SmartItem>[];
  int poolBytesExcluding(Set<String> ids) {
    var sum = 0;
    for (final i in pool) {
      if (ids.contains(i.id) || i.sizeUnknown) continue;
      sum = smartSaturatingAdd(sum, i.bytes);
    }
    return sum;
  }

  if (prefs.deleteFinished) {
    evict.addAll(candidates);
  } else if (cap > 0 && poolBytes > cap) {
    // Measured candidates first, oldest-finished order, stopping as
    // soon as the measured pool fits. An unknown-size candidate is
    // only evicted when measured evictions cannot reach the cap —
    // deleting it when measured ones already suffice is over-deletion
    // against the proven need (its real size may be tiny). Remaining
    // pool bytes are re-summed (saturating) rather than subtracted,
    // so near-int64 pools cannot wrap or understate what is left.
    final selected = <String>{};
    for (final i in candidates.where((c) => !c.sizeUnknown)) {
      if (poolBytesExcluding(selected) <= cap) break;
      evict.add(i);
      selected.add(i.id);
    }
    if (poolBytesExcluding(selected) > cap) {
      evict.addAll(candidates.where((c) => c.sizeUnknown));
    }
  }
  // Projections credit only evictions the caller may credit (see
  // [creditedEvictIds]): an eviction planned here but not executed
  // this cycle frees nothing yet, for the cap or the budget.
  final creditedIds = creditedEvictIds == null
      ? {for (final i in evict) i.id}
      : {for (final i in evict) if (creditedEvictIds.contains(i.id)) i.id};
  final remainingBytes = poolBytesExcluding(creditedIds);
  final storageFull = cap > 0 && remainingBytes > cap;

  // ── Budget accounting (ALL downloads, after credited evictions) ─────
  // The budget itself never adds evictions: only the opt-in cap /
  // delete-after-finished selection above may free space, and the
  // projection credits exactly the evictions that will (or did)
  // actually run — never a grace-cycle or failed-delete phantom.
  // Usage is re-summed without the credited items (saturating)
  // instead of subtracting from a possibly saturated total.
  final budget = prefs.clampedBudgetBytes;
  final usage = smartBudgetUsage([
    for (final i in items)
      if (!creditedIds.contains(i.id)) i,
  ]);
  final budgetUsageBytes = usage.bytes;
  final budgetUnknownCount = usage.unknownCount;
  final budgetExceeded = budget > 0 && budgetUsageBytes >= budget;

  // ── Enqueue selection ─────────────────────────────────────────────────
  final holds = <String, SmartHoldReason>{};
  final enqueue = <SmartEnqueue>[];
  final wifiHeld = prefs.wifiOnly && network != NetworkGateState.wifi;
  final count = prefs.clampedCount;

  // Most recently progressed show first; showKey breaks ties so the order
  // is total and stable across cycles.
  final orderedShows = [...shows]..sort((a, b) {
    final au = a.anchor?.updatedAt ?? -1;
    final bu = b.anchor?.updatedAt ?? -1;
    final c = bu.compareTo(au);
    return c != 0 ? c : a.showKey.compareTo(b.showKey);
  });

  var reservedBytes = remainingBytes;
  var budgetReservedBytes = budgetUsageBytes;
  var budgetReservedUnknown = false;
  // The single unknown-hold slot for a due smart retry this cycle
  // (see the header): consumed by the first due retry that starts
  // through an unknown hold; everything else still holds.
  var unknownRetrySlotUsed = false;
  for (final show in orderedShows) {
    final anchor = show.anchor;
    if (anchor == null) {
      holds[show.showKey] = SmartHoldReason.noHistory;
      continue;
    }
    if (count <= 0) continue;
    final idx = show.episodes.indexWhere(
      (e) => e.id == anchor.episodeId || e.url == anchor.episodeUrl,
    );
    if (idx < 0) {
      // The source list changed under us. Hold; never guess from numbers.
      holds[show.showKey] = SmartHoldReason.anchorMissing;
      continue;
    }
    final start = anchor.finished ? idx + 1 : idx;
    final window = smartWindow(show.episodes, start, count);
    for (final ep in window) {
      final existing =
          show.existingByEpisodeId[ep.id] ?? show.existingByUrl[ep.url];
      final verdict = smartExistingVerdict(
        existing: existing,
        activeProfileId: activeProfileId,
        nowMs: nowMs,
      );
      if (verdict.blocked) {
        final reason = verdict.reason;
        if (reason != null) holds[show.showKey] = reason;
        continue;
      }
      if (wifiHeld) {
        holds[show.showKey] = SmartHoldReason.waitingWifi;
        continue;
      }
      // A corrupt stored limit holds explicitly; it never reads
      // as "no limit" (fail-safe toward holding).
      if (prefs.capCorrupt) {
        holds[show.showKey] = SmartHoldReason.unknownSize;
        continue;
      }
      if (prefs.budgetCorrupt) {
        holds[show.showKey] = SmartHoldReason.budgetUnknownSize;
        continue;
      }
      final estimate = show.estimatedBytesByEpisodeId[ep.id];
      final isRetry =
          existing != null &&
          smartIsDueRetry(
            existing,
            activeProfileId: activeProfileId,
            nowMs: nowMs,
          );
      // A retry's measured partial is ALREADY in budgetUsageBytes,
      // so the budget projection adds only the growth past it:
      // max(partial, estimate), never partial + estimate. The cap
      // pool counts done items only, so there the full estimate
      // is the projection.
      final partialBytes = isRetry && existing.bytes > 0
          ? existing.bytes
          : 0;
      final budgetAdditional = estimate != null && estimate > 0
          ? (estimate > partialBytes ? estimate - partialBytes : 0)
          : null;
      final capUnknownBlocked = cap > 0 && poolUnknown > 0;
      final budgetUnknownBlocked =
          budget > 0 && (budgetUnknownCount > 0 || budgetReservedUnknown);
      var useUnknownSlot = false;
      if (capUnknownBlocked || budgetUnknownBlocked) {
        // One due smart retry may start through the unknown hold
        // while known usage is provably under the limit (or the
        // retry provably does not grow usage); an unmeasured
        // partial — its own or a manual one — must not lock smart
        // downloads forever. Every other item still holds, and
        // without a due retry the hold stays fail-safe.
        final canUseSlot =
            isRetry &&
            !unknownRetrySlotUsed &&
            !budgetReservedUnknown &&
            (budget <= 0 ||
                budgetReservedBytes < budget ||
                budgetAdditional == 0) &&
            (cap <= 0 || reservedBytes <= cap);
        if (!canUseSlot) {
          holds[show.showKey] = capUnknownBlocked
              ? SmartHoldReason.unknownSize
              : SmartHoldReason.budgetUnknownSize;
          continue;
        }
        useUnknownSlot = true;
      }
      if (storageFull) {
        holds[show.showKey] = SmartHoldReason.storageFull;
        continue;
      }
      if (cap > 0 &&
          estimate != null &&
          smartProjectionExceeds(
            reservedBytes: reservedBytes,
            estimateBytes: estimate,
            limitBytes: cap,
          )) {
        // This item doesn't fit even after legal evictions; a smaller
        // item from another show still gets evaluated (no head-of-line
        // blocking). Exactly-at-cap fits.
        holds[show.showKey] = SmartHoldReason.storageFull;
        continue;
      }
      if (budget > 0) {
        if (budgetAdditional == null) {
          if (budgetReservedBytes >= budget) {
            holds[show.showKey] = SmartHoldReason.budgetExceeded;
            continue;
          }
        } else if (budgetAdditional > 0 &&
            smartProjectionExceeds(
              reservedBytes: budgetReservedBytes,
              estimateBytes: budgetAdditional,
              limitBytes: budget,
            )) {
          // Projection would pass the budget; a smaller item from
          // another show still gets evaluated. Exactly-at-budget
          // fits, and a retry that does not grow usage
          // (budgetAdditional == 0) always fits.
          holds[show.showKey] = SmartHoldReason.budgetExceeded;
          continue;
        }
      }
      if (estimate != null && estimate > 0) {
        reservedBytes = smartSaturatingAdd(reservedBytes, estimate);
      }
      if (budgetAdditional != null && budgetAdditional > 0) {
        budgetReservedBytes = smartSaturatingAdd(
          budgetReservedBytes,
          budgetAdditional,
        );
      }
      if (useUnknownSlot) {
        unknownRetrySlotUsed = true;
        // Nothing else starts this cycle behind the slot: the
        // unknown that was bypassed is still unknown.
        if (budget > 0) budgetReservedUnknown = true;
      } else if (budget > 0 &&
          (estimate == null || estimate <= 0)) {
        // One unknown-estimate item may start while known usage is
        // provably under the budget; everything after it this cycle
        // holds as budgetUnknownSize until its size is known.
        budgetReservedUnknown = true;
      }
      enqueue.add(SmartEnqueue(show: show, episode: ep));
    }
  }

  return SmartPlan(
    enqueue: enqueue,
    evict: evict,
    stampFinishedIds: stampIds,
    holds: holds,
    poolBytes: poolBytes,
    poolUnknownCount: poolUnknown,
    budgetUsageBytes: budgetUsageBytes,
    budgetUnknownCount: budgetUnknownCount,
    budgetExceeded: budgetExceeded,
    storageFull: storageFull,
    waitingWifi: wifiHeld && holds.values.contains(SmartHoldReason.waitingWifi),
    capCorrupt: prefs.capCorrupt,
    budgetCorrupt: prefs.budgetCorrupt,
  );
}
