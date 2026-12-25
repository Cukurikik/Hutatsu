/// Local activity ledger behind personal statistics (ronde 67).
///
/// Daily-aggregated rows per profile in their own Hive box: one row per
/// (profile, local day, kind, title, unit), credited from position deltas
/// inside `WatchHistory.save` / `ReadHistory.save`. Nothing here talks to
/// the network, syncs, or leaves the device; the only way out is a Wrapped
/// summary the user explicitly shares.
///
/// Credit rules (anti-seek, honest labels):
///  * Watch: a forward position delta for the same episode is credited as
///    recorded time only when `0 < delta <= [kWatchDeltaCapMs]`, and never
///    more than [kWatchMaxCreditRate]x the wall-clock time since the
///    previous save of that episode. On top of the per-episode bound, a
///    global wall-clock credit budget per profile (a token bucket refilled
///    at [kWatchMaxCreditRate]x real time, holding at most one delta cap)
///    bounds the aggregate: farming many episodes at once cannot credit
///    more than twice the real time in total for that profile, however
///    the saves are interleaved. The budget (tokens + last refill) is
///    persisted per profile and kind, so restarting the app cannot
///    reseed it from an old row's age again and again; only real time
///    passing refills it, exactly as if the process had stayed alive.
///    A seek jump, a backwards move, and pause (delta 0) credit nothing. This is content time, so playback
///    up to 2x credits content seconds in full and faster playback is
///    capped at twice the real time in total — stated in the UI caveat
///    rather than silently "corrected".
///  * Read: manga page deltas are credited as *estimated* time at a fixed
///    documented tariff ([kMangaPageEstimateMs] per page), bounded by
///    wall-clock time so flipping pages instantly earns nothing, and by
///    the same kind of global per-profile budget (at most one credited
///    page per [kMangaMinPageMs] of real time in total across chapters,
///    holding at most one page-delta cap). Novel scroll permille has no
///    honest page/minute conversion, so novel time stays unknown; only
///    completed chapters and streak activity count.
///  * A completed unit with no credited delta counts as an unknown-duration
///    unit, never as invented minutes.
///  * Incognito credits nothing. Saves made while incognito only reset
///    the in-memory baseline for that unit, so the segment watched/read
///    (or finished) in incognito cannot leak into the first delta or
///    completion after incognito ends; nothing about it is persisted.
///    Non-playback writes (cloud pull, backup restore, canonical merge)
///    never pass through the hook: pull and restore write the history
///    boxes directly, and the merge saves with `recordActivity: false`.
library;

import 'package:hive/hive.dart';

import '../hive/hive_key.dart';
import '../hive/safe_box.dart';
import '../privacy/incognito_mode.dart';
import '../identity/profile_scope.dart';
import '../time/clock.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import 'stats_aggregate.dart';

/// Largest forward position jump one save may credit. Players save about
/// every second; 20 s leaves room for slow save cadence and fast playback
/// while a seek across the episode credits nothing.
const int kWatchDeltaCapMs = 20000;

/// Largest manga page jump one save may credit (a chapter-end jump is a
/// seek, not reading).
const int kMangaPageDeltaCap = 50;

/// Watch credit may run at most this many times faster than wall-clock
/// time, per episode and in aggregate per profile (the fastest speed
/// the caveat promises in full).
const int kWatchMaxCreditRate = 2;

/// Fastest plausible manga page turn for credit purposes: a page flipped
/// sooner than this after the previous save earns no estimated time.
const int kMangaMinPageMs = 2000;

/// Documented estimate tariff for manga reading time.
const int kMangaPageEstimateMs = 20000;

/// Rows older than this are pruned (about two years of daily aggregates).
const int kLedgerRetentionDays = 730;

/// Pending credit is flushed to Hive once it reaches this much, on a
/// completed unit, or when a save flushes (pause/stop/close).
const int kLedgerFlushThresholdMs = 30000;

/// An incognito baseline older than this is stale: the first save after
/// it is treated as a fresh baseline (no credit, no completion) instead
/// of measuring a segment against a mark from a long-ended session.
const int kIncognitoBaselineMaxAgeMs = 60 * 60 * 1000;

/// Snapshot metadata the recording path may know (from My List): genres,
/// format, adult flag and cross-source identity keys at record time.
/// Null fields mean "not known", never guessed — in particular a null
/// [StatsMetadata.isAdult] must never be read as adult-safe.
typedef StatsMetadata = ({
  List<String> genres,
  String? format,
  bool? isAdult,
  List<String> externalKeys,
});

typedef StatsMetadataLookup =
    StatsMetadata? Function(String sourceId, String showId, String? showUrl);

/// Pure watch credit: recorded milliseconds for one save transition.
int watchCreditMs({
  required String? prevEpisodeId,
  required int? prevPositionMs,
  required String episodeId,
  required int positionMs,
}) {
  if (prevEpisodeId == null || prevEpisodeId != episodeId) return 0;
  final prev = prevPositionMs ?? 0;
  final delta = positionMs - prev;
  if (delta <= 0 || delta > kWatchDeltaCapMs) return 0;
  return delta;
}

/// Bounds a watch delta by wall-clock elapsed time between saves. A null
/// [elapsedMs] (previous row carries no timestamp and this process never
/// saw the unit) credits nothing: the save only resets the baseline.
int wallBoundedWatchCreditMs(int creditMs, int? elapsedMs) {
  if (creditMs <= 0 || elapsedMs == null || elapsedMs <= 0) return 0;
  final cap = elapsedMs * kWatchMaxCreditRate;
  return creditMs < cap ? creditMs : cap;
}

/// Bounds credited manga pages by wall-clock elapsed time between saves.
int wallBoundedPages(int pages, int? elapsedMs) {
  if (pages <= 0 || elapsedMs == null || elapsedMs <= 0) return 0;
  final cap = elapsedMs ~/ kMangaMinPageMs;
  return pages < cap ? pages : cap;
}

bool _watchFinished(int positionMs, int durationMs) =>
    durationMs > 0 && positionMs >= durationMs * 0.92;

bool _readFinished(int pos, int total) =>
    total > 0 && (total == 1000 ? pos >= 950 : pos >= total - 1);

/// Pure read credit: (estimatedMs, pagesRead) for one save transition.
(int, int) readCredit({
  required bool isManga,
  required String? prevChapterId,
  required int? prevPos,
  required String chapterId,
  required int pos,
}) {
  if (!isManga) return (0, 0);
  if (prevChapterId == null || prevChapterId != chapterId) return (0, 0);
  final delta = pos - (prevPos ?? 0);
  if (delta <= 0 || delta > kMangaPageDeltaCap) return (0, 0);
  return (delta * kMangaPageEstimateMs, delta);
}

class ActivityLedger {
  ActivityLedger({
    Clock clock = const SystemClock(),
    String? Function()? currentProfileId,
    StatsMetadataLookup? metadataLookup,
  }) : _clock = clock,
       _currentProfileId = currentProfileId,
       _metadataLookup = metadataLookup {
    _live.removeWhere((r) => r.target == null);
    _live.add(WeakReference(this));
  }

  /// Live instances, so a profile purge that deletes box rows directly
  /// (ViewerProfileStore) can also drop in-memory pending credit and bump
  /// the profile generation instead of letting an in-flight flush or
  /// credit resurrect the deleted profile.
  static final Set<WeakReference<ActivityLedger>> _live = {};

  static void dropPendingForProfile(ProfileId profileId) {
    revision++;
    _purgedProfiles.add(profileId.value);
    _live.removeWhere((r) => r.target == null);
    for (final ref in _live) {
      ref.target?._dropProfile(profileId);
    }
  }

  /// Profiles purged in this process. A stale save that only starts
  /// after its profile was deleted must not resurrect rows, meta, or
  /// the credit budget; profile ids are UUIDs and never reused, so
  /// the tombstone can live for the process. Cleared when the box is
  /// (re)opened by [init] in a fresh process.
  static final Set<String> _purgedProfiles = {};

  /// Serializes budget spends across ledger instances, so two
  /// instances cannot both spend the same persisted tokens.
  static Future<void> _budgetChain = Future<void>.value();

  static const String boxName = 'activity_ledger';

  /// Bumped on every ledger content change made through this class
  /// (credit, flush, purge, prune), so memoised consumers key on a
  /// revision of the CONTENT, never on the box length: overwriting a
  /// row in place (a title completing, its genres arriving) changes
  /// what the row means without changing how many rows there are.
  static int revision = 0;
  static const String _metaKey = 'meta:recordingStartedAt';

  final Clock _clock;
  final String? Function()? _currentProfileId;
  final StatsMetadataLookup? _metadataLookup;

  /// Unflushed credit, keyed by Hive row key. Merged into reads so the
  /// statistics screen never misses the current session, and flushed on
  /// pause/stop saves so it survives the process.
  final Map<String, LedgerEntry> _pending = {};

  /// Local date of the last retention sweep (all profiles, see
  /// [_pruneAllProfiles]); the sweep runs at most once per day per
  /// process, on ensure.
  String? _lastSweepDate;

  /// Last incognito position per unit, in memory only: the baseline the
  /// first post-incognito save is measured from.
  final Map<String, _UnitMark> _incognitoBaselines = {};

  /// Wall-clock time of the previous save per unit, for the credit bound.
  final Map<String, _UnitMark> _lastSave = {};

  /// Global wall-clock credit budget per (profile, kind): the aggregate
  /// bound that per-unit bounds alone cannot give.
  final Map<String, _CreditBudget> _budgets = {};

  /// Bumped whenever a profile is purged, so work that was already in
  /// flight (a flush loop, a credit awaiting ensure) can tell that its
  /// profile was deleted underneath it and must not write rows back.
  final Map<String, int> _profileGenerations = {};

  int _generationOf(ProfileId profileId) =>
      _profileGenerations[profileId.value] ?? 0;

  /// Length-prefixed join, so ids containing the separator can never
  /// collide into another unit's session key.
  String _sessionKey(List<String> parts) =>
      parts.map((p) => '${p.length}:$p').join('|');

  String _unitKey(
    ProfileId profileId,
    StatsKind kind,
    String sourceId,
    String showId,
    String unitId,
  ) => _sessionKey([profileId.value, kind.name, sourceId, showId, unitId]);

  bool _isPurged(ProfileId profileId) =>
      _purgedProfiles.contains(profileId.value);

  void _dropProfile(ProfileId profileId) {
    _purgedProfiles.add(profileId.value);
    _profileGenerations[profileId.value] = _generationOf(profileId) + 1;
    _pending.removeWhere((_, e) => e.profileId == profileId);
    _incognitoBaselines.removeWhere((_, m) => m.profileId == profileId);
    _lastSave.removeWhere((_, m) => m.profileId == profileId);
    _budgets.removeWhere((_, b) => b.profileId == profileId);
  }

  /// Spends from the global budget for ([profileId], [kind]) and returns
  /// how much of [requested] (watch milliseconds, or manga pages) may be
  /// credited. The bucket refills at [refillPerMs] tokens per real
  /// millisecond and holds at most [capacity] tokens; one requested unit
  /// costs [costPerUnit] tokens.
  ///
  /// The bucket is persisted in the ledger box (tokens + last refill,
  /// profile-scoped, so a profile purge deletes it with the rows) and
  /// the spend is awaited before any credit is recorded. Only a bucket
  /// with no persisted state at all (first ever save, or the first save
  /// after upgrading from a build without persisted budgets) seeds from
  /// the previous row's age [elapsedMs], capped; that seed is then
  /// persisted, so a restart loop cannot claim it again — after a
  /// restart the bucket refills only by the real time that passed,
  /// exactly as if the process had stayed alive. A corrupt persisted
  /// bucket seeds nothing. Tokens are only ever created by real time
  /// passing, so total credit for the profile stays within the rate
  /// times the real span, across restarts too.
  Future<int> _spendBudget({
    required ProfileId profileId,
    required StatsKind kind,
    required int requested,
    required int costPerUnit,
    required int refillPerMs,
    required int capacity,
    required int? elapsedMs,
  }) {
    final run = _budgetChain.then(
      (_) => _spendBudgetLocked(
        profileId: profileId,
        kind: kind,
        requested: requested,
        costPerUnit: costPerUnit,
        refillPerMs: refillPerMs,
        capacity: capacity,
        elapsedMs: elapsedMs,
      ),
    );
    _budgetChain = run.then<void>((_) {}, onError: (_) {});
    return run;
  }

  Future<int> _spendBudgetLocked({
    required ProfileId profileId,
    required StatsKind kind,
    required int requested,
    required int costPerUnit,
    required int refillPerMs,
    required int capacity,
    required int? elapsedMs,
  }) async {
    if (_isPurged(profileId)) return 0;
    final generation = _generationOf(profileId);
    final nowMs = _clock.now().millisecondsSinceEpoch;
    final key = _sessionKey([profileId.value, kind.name]);
    final budgetKey = profileScopedKey(profileId, 'meta:budget:${kind.name}');
    var budget = _budgets[key];
    if (_open) {
      final stored = _box.get(budgetKey);
      if (stored != null) {
        // Persisted state wins over any in-memory copy: it is what a
        // restart would see, and every spend persists before crediting.
        final tokens = stored['tokens'];
        final lastRefill = stored['lastRefillMs'];
        if (tokens is num && lastRefill is num) {
          final clampedTokens = tokens.toInt() < 0
              ? 0
              : (tokens.toInt() > capacity ? capacity : tokens.toInt());
          final clampedRefill = lastRefill.toInt() < 0
              ? 0
              : (lastRefill.toInt() > nowMs ? nowMs : lastRefill.toInt());
          budget = _CreditBudget(profileId, clampedTokens, clampedRefill);
        } else {
          // Corrupt budget row: seed nothing rather than trusting age.
          budget = _CreditBudget(profileId, 0, nowMs);
        }
        _budgets[key] = budget;
      }
    }
    if (budget == null) {
      final seed = elapsedMs == null || elapsedMs <= 0
          ? 0
          : elapsedMs * refillPerMs;
      budget = _CreditBudget(
        profileId,
        seed < capacity ? seed : capacity,
        nowMs,
      );
      _budgets[key] = budget;
    } else if (nowMs > budget.lastRefillMs) {
      final refilled =
          budget.tokens + (nowMs - budget.lastRefillMs) * refillPerMs;
      budget.tokens = refilled < capacity ? refilled : capacity;
      budget.lastRefillMs = nowMs;
    }
    var allowed = 0;
    if (requested > 0) {
      final affordable = budget.tokens ~/ costPerUnit;
      allowed = requested < affordable ? requested : affordable;
      budget.tokens -= allowed * costPerUnit;
    }
    if (_open) {
      final map = {
        'tokens': budget.tokens,
        'lastRefillMs': budget.lastRefillMs,
        'kind': kind.name,
        'schemaVersion': 1,
      };
      await _box.put(budgetKey, map);
      if (_generationOf(profileId) != generation) {
        // Purged while the budget write was in flight: remove the row
        // again and grant nothing, so the purge cannot be undone.
        final storedNow = _box.get(budgetKey);
        if (storedNow != null && _sameStoredMap(storedNow, map)) {
          await _box.delete(budgetKey);
        }
        return 0;
      }
    }
    return allowed;
  }

  /// Bounds session-map growth: previous-save marks older than the
  /// incognito baseline horizon are evicted once the map is large. This
  /// is safe because the stored row's timestamp is the fallback elapsed
  /// source. Incognito baselines are deliberately not evicted: dropping
  /// one would let the stored pre-incognito row become the baseline and
  /// leak the incognito segment into credit.
  void _evictStaleLastSave(int nowMs) {
    if (_lastSave.length <= 128) return;
    _lastSave.removeWhere(
      (_, m) => nowMs - m.atMs > kIncognitoBaselineMaxAgeMs,
    );
  }

  /// Records an incognito save as a baseline reset only. Nothing is
  /// persisted and no credit is earned; the first save after incognito
  /// ends is measured from here, so neither the incognito segment nor an
  /// incognito completion can leak into the ledger.
  void noteIncognitoWatch({
    required ProfileId profileId,
    required String sourceId,
    required String showId,
    required String episodeId,
    required int positionMs,
    required int durationMs,
  }) {
    if (_isPurged(profileId)) return;
    final key = _unitKey(profileId, StatsKind.watch, sourceId, showId,
        episodeId);
    final mark = _UnitMark(profileId, positionMs, durationMs,
        _clock.now().millisecondsSinceEpoch);
    _incognitoBaselines[key] = mark;
    _lastSave[key] = mark;
    _evictStaleLastSave(mark.atMs);
  }

  void noteIncognitoRead({
    required ProfileId profileId,
    required String sourceId,
    required String showId,
    required String chapterId,
    required int pos,
    required int total,
  }) {
    if (_isPurged(profileId)) return;
    final key =
        _unitKey(profileId, StatsKind.read, sourceId, showId, chapterId);
    final mark = _UnitMark(
        profileId, pos, total, _clock.now().millisecondsSinceEpoch);
    _incognitoBaselines[key] = mark;
    _lastSave[key] = mark;
    _evictStaleLastSave(mark.atMs);
  }

  /// Wall-clock milliseconds since the previous save of this unit, from
  /// this process's own observation when available, else from the stored
  /// row's timestamp. Null when neither is known.
  int? _elapsedMs(String key, int? prevUpdatedMs, bool sameUnit) {
    final nowMs = _clock.now().millisecondsSinceEpoch;
    final last = _lastSave[key];
    if (last != null) return nowMs - last.atMs;
    if (sameUnit && prevUpdatedMs != null && prevUpdatedMs > 0) {
      return nowMs - prevUpdatedMs;
    }
    return null;
  }

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      // Fresh process (or a reopened box): purge tombstones are
      // per-process, and a deleted profile has no live session left
      // that could still save against it.
      _purgedProfiles.clear();
      await openBoxSafely<Map>(boxName);
    }
  }

  /// True only when the ledger box is open AND readable as
  /// Box<Map>: a foreign-typed open box (legacy/hand-edited)
  /// makes Hive.box<Map> throw HiveError, so every _open-guarded
  /// path fails closed instead — reads empty, writes inert, the
  /// foreign box untouched and never reopened here.
  bool get _open {
    if (!Hive.isBoxOpen(boxName)) return false;
    try {
      Hive.box<Map>(boxName);
      return true;
    } on HiveError {
      return false;
    }
  }

  bool get hasPending => _pending.isNotEmpty;

  // Siklus129: box activity_ledger bisa sudah terbuka
  // Box<dynamic>/Box<Object?>/Box<Object> oleh jalur lain, atau
  // tipe asing (Box<String>/List/skalar) - Hive.box<Map> throw
  // HiveError dan abort ledger (pola siklus118-128). Baca/tulis
  // lewat tipe yang benar-benar terbuka, nilai bukan Map
  // dilewati; tipe asing/tutup fail-closed (get null, keys
  // kosong, put/delete no-op, box asing utuh).
  _LedgerBox get _box => _LedgerBox.open(boxName);

  ProfileId get _profileId =>
      ProfileId(_currentProfileId?.call() ?? kDefaultProfileId);

  String _rowKey(LedgerEntry e) => profileScopedKey(
    ProfileId(e.profileId),
    'day:${e.localDate}:${e.kind.name}:'
    '${hiveKey('${e.sourceId}::${e.showId}::${e.unitKey ?? ''}')}',
  );

  /// Persists `recordingStartedAt` for [profileId] exactly once. A
  /// quarantined (corrupt) box reopens empty, so the date honestly resets
  /// with it instead of claiming recording covered the lost period.
  Future<DateTime?> ensureRecordingStarted([ProfileId? profileId]) async {
    if (!_open || !_box.available) return null;
    final pid = profileId ?? _profileId;
    if (_isPurged(pid)) return null;
    final generation = _generationOf(pid);
    final key = profileScopedKey(pid, _metaKey);
    final existing = _box.get(key)?['recordingStartedAtMs'];
    if (existing is num) {
      // Sweep on every ensure (startup, first credit of a session), not
      // only when recording first starts; the daily guard in
      // _pruneAllProfiles keeps this cheap.
      await _pruneAllProfiles();
      return DateTime.fromMillisecondsSinceEpoch(existing.toInt());
    }
    final now = _clock.now();
    final meta = {
      'recordingStartedAtMs': now.millisecondsSinceEpoch,
      'schemaVersion': 1,
    };
    await _box.put(key, meta);
    if (_generationOf(pid) != generation) {
      // The profile was purged while the meta write was in flight; do
      // not leave its recording marker behind.
      final stored = _box.get(key);
      if (stored != null && _sameStoredMap(stored, meta)) {
        await _box.delete(key);
      }
      return null;
    }
    await _pruneAllProfiles();
    return now;
  }

  DateTime? recordingStartedAt([ProfileId? profileId]) {
    if (!_open) return null;
    final pid = profileId ?? _profileId;
    final raw = _box.get(profileScopedKey(pid, _metaKey));
    final ms = raw?['recordingStartedAtMs'];
    return ms is num
        ? DateTime.fromMillisecondsSinceEpoch(ms.toInt())
        : null;
  }

  /// Retention sweep over every profile's rows, not only the active
  /// one: a profile that is never opened again must not keep rows past
  /// the retention window forever. Runs on ensure (startup and first
  /// credit), at most once per local day per process. Meta markers carry
  /// no localDate and are never swept.
  Future<void> _pruneAllProfiles() async {
    final today = localDateOf(_clock.now());
    if (_lastSweepDate == today) return;
    _lastSweepDate = today;
    final cutoff = shiftLocalDate(today, -kLedgerRetentionDays);
    for (final key in _box.keys.toList()) {
      final value = _box.get(key);
      final date = value?['localDate'];
      if (date is String && date.compareTo(cutoff) < 0) {
        await _box.delete(key);
        revision++;
      }
    }
  }

  /// All stored + pending rows for [profileId], plus how many stored rows
  /// were unreadable (counted honestly, never crashed on).
  ({List<LedgerEntry> entries, int invalidEntries}) entriesFor(
    ProfileId profileId,
  ) {
    final byKey = <String, LedgerEntry>{};
    var invalid = 0;
    if (_open) {
      for (final key in _box.keys) {
        if (!profileOwnsKey(key, profileId)) continue;
        if (key is String && key.contains('meta:')) continue;
        final raw = _box.get(key);
        if (raw == null) continue;
        final entry = LedgerEntry.fromMap(raw);
        if (entry == null || entry.profileId != profileId) {
          invalid++;
          continue;
        }
        byKey[key.toString()] = entry;
      }
    }
    final cutoff = shiftLocalDate(
      localDateOf(_clock.now()),
      -kLedgerRetentionDays,
    );
    for (final pending in _pending.entries) {
      if (pending.value.profileId != profileId) continue;
      if (pending.value.localDate.compareTo(cutoff) < 0) continue;
      final stored = byKey[pending.key];
      byKey[pending.key] = stored == null
          ? pending.value
          : _mergeStored(stored, pending.value);
    }
    return (entries: byKey.values.toList(), invalidEntries: invalid);
  }

  LedgerEntry _mergeStored(LedgerEntry stored, LedgerEntry delta) =>
      stored.copyWith(
        title: delta.title.isNotEmpty ? delta.title : stored.title,
        genres: delta.genres.isNotEmpty ? delta.genres : stored.genres,
        format: delta.format != 'unknown' ? delta.format : stored.format,
        recordedMs: stored.recordedMs + delta.recordedMs,
        estimatedMs: stored.estimatedMs + delta.estimatedMs,
        unknownUnits: delta.unknownUnits > stored.unknownUnits
            ? delta.unknownUnits
            : stored.unknownUnits,
        pagesRead: stored.pagesRead + delta.pagesRead,
        completed: stored.completed || delta.completed,
        isAdult: mergeLedgerAdult(stored.isAdult, delta.isAdult),
        externalKeys: {...stored.externalKeys, ...delta.externalKeys}.toList()
          ..sort(),
      );

  /// Whether a stored Hive map still holds exactly [expected], so an
  /// in-flight write can undo itself after a purge without deleting a
  /// newer row written for a recreated profile.
  bool _sameStoredMap(Map stored, Map expected) {
    if (stored.length != expected.length) return false;
    for (final entry in expected.entries) {
      final value = stored[entry.key];
      final want = entry.value;
      if (want is List && value is List) {
        if (value.length != want.length) return false;
        for (var i = 0; i < want.length; i++) {
          if (value[i] != want[i]) return false;
        }
      } else if (value != want) {
        return false;
      }
    }
    return true;
  }

  Future<void> flush() async {
    if (!_open || _pending.isEmpty) return;
    // Pending credit older than the retention window dies here
    // instead of being flushed back after the prune sweep.
    final cutoff = shiftLocalDate(
      localDateOf(_clock.now()),
      -kLedgerRetentionDays,
    );
    _pending.removeWhere((_, e) => e.localDate.compareTo(cutoff) < 0);
    if (_pending.isEmpty) return;
    final pending = Map<String, LedgerEntry>.of(_pending);
    _pending.clear();
    // Generation snapshot per profile: if a profile is purged while
    // this flush is awaiting Hive writes, its remaining rows are
    // skipped and a row whose write was in flight is removed again, so
    // the purge cannot be undone by work that started before it.
    final generations = <String, int>{
      for (final entry in pending.values)
        entry.profileId: _generationOf(ProfileId(entry.profileId)),
    };
    for (final entry in pending.entries) {
      final profileId = ProfileId(entry.value.profileId);
      if (_generationOf(profileId) != generations[entry.value.profileId]) {
        continue;
      }
      final raw = _box.get(entry.key);
      final stored = raw == null ? null : LedgerEntry.fromMap(raw);
      final merged = stored == null
          ? entry.value
          : _mergeStored(stored, entry.value);
      final map = merged.toMap();
      await _box.put(entry.key, map);
      revision++;
      if (_generationOf(profileId) != generations[entry.value.profileId]) {
        final storedNow = _box.get(entry.key);
        if (storedNow != null && _sameStoredMap(storedNow, map)) {
          await _box.delete(entry.key);
        }
      }
    }
  }

  /// Deletes every ledger row (and pending credit) for one profile. The
  /// profile-delete purge also lists [boxName]; this covers callers that
  /// hold the ledger directly.
  Future<void> purgeProfile(ProfileId profileId) async {
    revision++;
    _dropProfile(profileId);
    if (!_open) return;
    for (final key in _box.keys.toList()) {
      if (profileOwnsKey(key, profileId)) await _box.delete(key);
    }
  }

  Future<void> _credit(LedgerEntry entry, {required bool flush}) async {
    if (!_open || IncognitoMode.on) return;
    if (entry.totalMs == 0 && !entry.completed && entry.pagesRead == 0) {
      if (flush) await this.flush();
      return;
    }
    final profileId = ProfileId(entry.profileId);
    if (_isPurged(profileId)) return;
    final generation = _generationOf(profileId);
    await ensureRecordingStarted(profileId);
    // Purged while ensure was in flight: this credit belongs to a
    // deleted profile and must not reappear as pending or flushed rows.
    if (_generationOf(profileId) != generation) return;
    final key = _rowKey(entry);
    final prev = _pending[key];
    _pending[key] = prev == null ? entry : _mergeStored(prev, entry);
    revision++;
    final pendingMs = _pending.values.fold<int>(
      0,
      (sum, e) => sum + e.totalMs,
    );
    if (flush || entry.completed || pendingMs >= kLedgerFlushThresholdMs) {
      await this.flush();
    }
  }

  StatsMetadata? _metadata(String sourceId, String showId, String? showUrl) {
    try {
      return _metadataLookup?.call(sourceId, showId, showUrl);
    } catch (_) {
      return null; // statistics metadata must never break playback
    }
  }

  /// Hook for `WatchHistory.save`: [prev] is the stored row being replaced
  /// (null when this title/episode is first saved).
  Future<void> recordWatch({
    required ProfileId profileId,
    required String sourceId,
    required String showId,
    String? showUrl,
    required String title,
    required String episodeId,
    required int positionMs,
    required int durationMs,
    String? prevEpisodeId,
    int? prevPositionMs,
    int? prevDurationMs,
    int? prevUpdatedAtMs,
    bool flush = false,
  }) async {
    if (_isPurged(profileId)) return;
    if (IncognitoMode.on) {
      noteIncognitoWatch(
        profileId: profileId,
        sourceId: sourceId,
        showId: showId,
        episodeId: episodeId,
        positionMs: positionMs,
        durationMs: durationMs,
      );
      return;
    }
    final key =
        _unitKey(profileId, StatsKind.watch, sourceId, showId, episodeId);
    final nowMs = _clock.now().millisecondsSinceEpoch;
    final baseline = _incognitoBaselines.remove(key);
    if (baseline != null &&
        nowMs - baseline.atMs <= kIncognitoBaselineMaxAgeMs) {
      prevEpisodeId = episodeId;
      prevPositionMs = baseline.pos;
      prevDurationMs = baseline.total;
    } else if (baseline != null) {
      // Stale baseline: this save is a fresh baseline. Falling back to
      // the stored pre-incognito row would leak the incognito segment.
      prevEpisodeId = episodeId;
      prevPositionMs = positionMs;
      prevDurationMs = durationMs;
    }
    final elapsed = _elapsedMs(key, prevUpdatedAtMs,
        baseline != null || prevEpisodeId == episodeId);
    _lastSave[key] = _UnitMark(profileId, positionMs, durationMs, nowMs);
    _evictStaleLastSave(nowMs);
    final perUnitCredit = wallBoundedWatchCreditMs(
      watchCreditMs(
        prevEpisodeId: prevEpisodeId,
        prevPositionMs: prevPositionMs,
        episodeId: episodeId,
        positionMs: positionMs,
      ),
      elapsed,
    );
    // Aggregate bound: however many episodes are farmed in parallel,
    // this profile credits at most 2x real time in total.
    final credit = await _spendBudget(
      profileId: profileId,
      kind: StatsKind.watch,
      requested: perUnitCredit,
      costPerUnit: 1,
      refillPerMs: kWatchMaxCreditRate,
      capacity: kWatchDeltaCapMs,
      elapsedMs: elapsed,
    );
    final finishedNow = _watchFinished(positionMs, durationMs);
    final finishedBefore =
        prevEpisodeId == episodeId &&
        _watchFinished(prevPositionMs ?? 0, prevDurationMs ?? 0);
    final completed = finishedNow && !finishedBefore;
    if (credit == 0 && !completed) {
      if (flush) await this.flush();
      return;
    }
    final meta = _metadata(sourceId, showId, showUrl);
    await _credit(
      LedgerEntry(
        profileId: profileId,
        localDate: localDateOf(_clock.now()),
        kind: StatsKind.watch,
        sourceId: sourceId,
        showId: showId,
        identityKey: statsIdentityKey(
          sourceId: sourceId,
          showId: showId,
          showUrl: showUrl,
        ),
        unitKey: episodeId.isEmpty ? null : episodeId,
        title: title,
        genres: meta?.genres ?? const [],
        format: meta?.format ?? 'unknown',
        isAdult: meta?.isAdult,
        externalKeys: meta?.externalKeys ?? const [],
        recordedMs: credit,
        unknownUnits: completed && credit == 0 ? 1 : 0,
        completed: completed,
      ),
      flush: flush,
    );
  }

  /// Hook for `ReadHistory.save`. [typeName] is manga/novel.
  Future<void> recordRead({
    required ProfileId profileId,
    required String sourceId,
    required String showId,
    String? showUrl,
    required String title,
    required String chapterId,
    required int pos,
    required int total,
    required String typeName,
    String? prevChapterId,
    int? prevPos,
    int? prevTotal,
    int? prevUpdatedMs,
    bool flush = false,
  }) async {
    if (_isPurged(profileId)) return;
    if (IncognitoMode.on) {
      noteIncognitoRead(
        profileId: profileId,
        sourceId: sourceId,
        showId: showId,
        chapterId: chapterId,
        pos: pos,
        total: total,
      );
      return;
    }
    final key =
        _unitKey(profileId, StatsKind.read, sourceId, showId, chapterId);
    final nowMs = _clock.now().millisecondsSinceEpoch;
    final baseline = _incognitoBaselines.remove(key);
    if (baseline != null &&
        nowMs - baseline.atMs <= kIncognitoBaselineMaxAgeMs) {
      prevChapterId = chapterId;
      prevPos = baseline.pos;
      prevTotal = baseline.total;
    } else if (baseline != null) {
      // Stale baseline: fresh baseline, never the pre-incognito row.
      prevChapterId = chapterId;
      prevPos = pos;
      prevTotal = total;
    }
    final elapsed = _elapsedMs(
        key, prevUpdatedMs, baseline != null || prevChapterId == chapterId);
    _lastSave[key] = _UnitMark(profileId, pos, total, nowMs);
    _evictStaleLastSave(nowMs);
    final (_, rawPages) = readCredit(
      isManga: typeName == 'manga',
      prevChapterId: prevChapterId,
      prevPos: prevPos,
      chapterId: chapterId,
      pos: pos,
    );
    final perUnitPages = wallBoundedPages(rawPages, elapsed);
    // Aggregate bound across chapters: at most one credited page per
    // kMangaMinPageMs of real time in total for this profile. Novel
    // reading earns no page credit and does not touch the budget.
    final pages = typeName == 'manga'
        ? await _spendBudget(
            profileId: profileId,
            kind: StatsKind.read,
            requested: perUnitPages,
            costPerUnit: kMangaMinPageMs,
            refillPerMs: 1,
            capacity: kMangaPageDeltaCap * kMangaMinPageMs,
            elapsedMs: elapsed,
          )
        : perUnitPages;
    final estimatedMs = pages * kMangaPageEstimateMs;
    final finishedNow = _readFinished(pos, total);
    final finishedBefore =
        prevChapterId == chapterId &&
        _readFinished(prevPos ?? 0, prevTotal ?? 0);
    final completed = finishedNow && !finishedBefore;
    if (estimatedMs == 0 && !completed) {
      if (flush) await this.flush();
      return;
    }
    final meta = _metadata(sourceId, showId, showUrl);
    await _credit(
      LedgerEntry(
        profileId: profileId,
        localDate: localDateOf(_clock.now()),
        kind: StatsKind.read,
        sourceId: sourceId,
        showId: showId,
        identityKey: statsIdentityKey(
          sourceId: sourceId,
          showId: showId,
          showUrl: showUrl,
          typeName: typeName,
        ),
        unitKey: chapterId.isEmpty ? null : chapterId,
        title: title,
        genres: meta?.genres ?? const [],
        format: meta?.format ?? typeName,
        isAdult: meta?.isAdult,
        externalKeys: meta?.externalKeys ?? const [],
        estimatedMs: estimatedMs,
        unknownUnits: completed && estimatedMs == 0 ? 1 : 0,
        pagesRead: pages,
        completed: completed,
      ),
      flush: flush,
    );
  }
}


/// In-memory mark for one unit: an incognito baseline or the previous
/// save's wall-clock time. Never persisted.
class _UnitMark {
  const _UnitMark(this.profileId, this.pos, this.total, this.atMs);
  final ProfileId profileId;
  final int pos;
  final int total;
  final int atMs;
}

/// Token bucket for the global per-(profile, kind) credit budget.
/// Persisted in the ledger box on every spend (see [_spendBudget]),
/// so the aggregate bound survives restarts without reseeding.
class _CreditBudget {
  _CreditBudget(this.profileId, this.tokens, this.lastRefillMs);
  final ProfileId profileId;
  int tokens;
  int lastRefillMs;
}


class _LedgerBox {
  const _LedgerBox.unavailable()
    : _get = null,
      _keys = null,
      _put = null,
      _delete = null;

  _LedgerBox.of(Box<dynamic> box)
    : _get = ((dynamic k) => box.get(k)),
      _keys = (() => box.keys),
      _put = ((dynamic k, Map v) => box.put(k, v)),
      _delete = ((dynamic k) => box.delete(k));

  static _LedgerBox open(String boxName) {
    if (!Hive.isBoxOpen(boxName)) {
      return const _LedgerBox.unavailable();
    }
    for (final open in <_LedgerBox Function()>[
      () => _LedgerBox.of(Hive.box<Map>(boxName)),
      () => _LedgerBox.of(Hive.box<dynamic>(boxName)),
      () => _LedgerBox.of(Hive.box<Object?>(boxName)),
      () => _LedgerBox.of(Hive.box<Object>(boxName)),
    ]) {
      try {
        return open();
      } on HiveError {
        continue;
      }
    }
    return const _LedgerBox.unavailable();
  }

  final dynamic Function(dynamic)? _get;
  final Iterable<dynamic> Function()? _keys;
  final Future<void> Function(dynamic, Map)? _put;
  final Future<void> Function(dynamic)? _delete;

  bool get available => _get != null;

  Map? get(dynamic key) {
    final v = _get?.call(key);
    return v is Map ? v : null;
  }

  Iterable<dynamic> get keys => _keys?.call() ?? const [];

  Future<void> put(dynamic key, Map value) async {
    await _put?.call(key, value);
  }

  Future<void> delete(dynamic key) async {
    await _delete?.call(key);
  }
}
