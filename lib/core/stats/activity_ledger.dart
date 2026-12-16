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
///    recorded time only when `0 < delta <= [kWatchDeltaCapMs]`. A seek
///    jump, a backwards move, and pause (delta 0) credit nothing. This is
///    content time, so 2x playback credits content seconds — stated in the
///    UI caveat rather than silently "corrected".
///  * Read: manga page deltas are credited as *estimated* time at a fixed
///    documented tariff ([kMangaPageEstimateMs] per page). Novel scroll
///    permille has no honest page/minute conversion, so novel time stays
///    unknown; only completed chapters and streak activity are counted.
///  * A completed unit with no credited delta counts as an unknown-duration
///    unit, never as invented minutes.
///  * Incognito credits nothing, and non-playback writes (cloud pull,
///    backup restore, canonical merge) never pass through the hook: pull
///    and restore write the history boxes directly, and the merge saves
///    with `recordActivity: false`.
library;

import 'package:hive/hive.dart';

import '../hive/hive_key.dart';
import '../hive/safe_box.dart';
import '../privacy/incognito_mode.dart';
import '../profiles/profile_scope.dart';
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

/// Documented estimate tariff for manga reading time.
const int kMangaPageEstimateMs = 20000;

/// Rows older than this are pruned (about two years of daily aggregates).
const int kLedgerRetentionDays = 730;

/// Pending credit is flushed to Hive once it reaches this much, on a
/// completed unit, or when a save flushes (pause/stop/close).
const int kLedgerFlushThresholdMs = 30000;

/// Snapshot metadata the recording path may know (from My List): genres
/// and format at record time. Null fields mean "not known", never guessed.
typedef StatsMetadata = ({List<String> genres, String? format});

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
       _metadataLookup = metadataLookup;

  static const String boxName = 'activity_ledger';
  static const String _metaKey = 'meta:recordingStartedAt';

  final Clock _clock;
  final String? Function()? _currentProfileId;
  final StatsMetadataLookup? _metadataLookup;

  /// Unflushed credit, keyed by Hive row key. Merged into reads so the
  /// statistics screen never misses the current session, and flushed on
  /// pause/stop saves so it survives the process.
  final Map<String, LedgerEntry> _pending = {};
  String? _lastPruneDate;

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely<Map>(boxName);
    }
  }

  bool get _open => Hive.isBoxOpen(boxName);

  bool get hasPending => _pending.isNotEmpty;
  Box<Map> get _box => Hive.box<Map>(boxName);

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
    if (!_open) return null;
    final pid = profileId ?? _profileId;
    final key = profileScopedKey(pid, _metaKey);
    final existing = _box.get(key)?['recordingStartedAtMs'];
    if (existing is num) {
      return DateTime.fromMillisecondsSinceEpoch(existing.toInt());
    }
    final now = _clock.now();
    await _box.put(key, {
      'recordingStartedAtMs': now.millisecondsSinceEpoch,
      'schemaVersion': 1,
    });
    await _prune(pid);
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

  Future<void> _prune(ProfileId pid) async {
    final today = localDateOf(_clock.now());
    if (_lastPruneDate == today) return;
    _lastPruneDate = today;
    final cutoff = shiftLocalDate(today, -kLedgerRetentionDays);
    for (final key in _box.keys.toList()) {
      if (!profileOwnsKey(key, pid)) continue;
      final value = _box.get(key);
      final date = value?['localDate'];
      if (date is String && date.compareTo(cutoff) < 0) {
        await _box.delete(key);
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
    for (final pending in _pending.entries) {
      if (pending.value.profileId != profileId) continue;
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
      );

  Future<void> flush() async {
    if (!_open || _pending.isEmpty) return;
    final pending = Map<String, LedgerEntry>.of(_pending);
    _pending.clear();
    for (final entry in pending.entries) {
      final raw = _box.get(entry.key);
      final stored = raw == null ? null : LedgerEntry.fromMap(raw);
      final merged = stored == null
          ? entry.value
          : _mergeStored(stored, entry.value);
      await _box.put(entry.key, merged.toMap());
    }
  }

  /// Deletes every ledger row (and pending credit) for one profile. The
  /// profile-delete purge also lists [boxName]; this covers callers that
  /// hold the ledger directly.
  Future<void> purgeProfile(ProfileId profileId) async {
    _pending.removeWhere((_, e) => e.profileId == profileId);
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
    await ensureRecordingStarted(ProfileId(entry.profileId));
    final key = _rowKey(entry);
    final prev = _pending[key];
    _pending[key] = prev == null ? entry : _mergeStored(prev, entry);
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
    bool flush = false,
  }) async {
    final credit = watchCreditMs(
      prevEpisodeId: prevEpisodeId,
      prevPositionMs: prevPositionMs,
      episodeId: episodeId,
      positionMs: positionMs,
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
    bool flush = false,
  }) async {
    final (estimatedMs, pages) = readCredit(
      isManga: typeName == 'manga',
      prevChapterId: prevChapterId,
      prevPos: prevPos,
      chapterId: chapterId,
      pos: pos,
    );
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
        estimatedMs: estimatedMs,
        unknownUnits: completed && estimatedMs == 0 ? 1 : 0,
        pagesRead: pages,
        completed: completed,
      ),
      flush: flush,
    );
  }
}
