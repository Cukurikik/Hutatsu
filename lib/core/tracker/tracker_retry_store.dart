import 'dart:convert';

import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';

/// One tracker write that failed transiently (offline, timeout, 429, 5xx)
/// and is waiting to be replayed. Persisted so a write the user made —
/// or an auto-scrobble — is not silently lost when the app closes before
/// connectivity returns (audit R11: `_fan` used to swallow every error and
/// Apply always looked successful).
class TrackerQueuedWrite {
  const TrackerQueuedWrite({
    required this.trackerName,
    required this.op,
    required this.args,
    required this.auto,
    required this.attempts,
    required this.enqueuedAtMs,
    required this.nextAttemptAtMs,
    this.lastError,
  });

  /// `Tracker.displayName` of the tracker this write targets.
  final String trackerName;

  /// Write operation: markWatching | scrobble | setStatus | removeFromList |
  /// updateEntry.
  final String op;

  /// JSON-able arguments for [op] (ids, title, status name, progress, ...).
  /// Null fields are omitted.
  final Map<String, Object?> args;

  /// True for passive auto-tracking writes. Replaying one must respect
  /// incognito at replay time, exactly as the original write did.
  final bool auto;

  /// Replay attempts already made (the original failed write is not counted).
  final int attempts;

  final int enqueuedAtMs;
  final int nextAttemptAtMs;
  final String? lastError;

  /// Identity for dedupe: a newer identical write replaces the queued one,
  /// so flipping a status twice offline replays only the final state.
  String get dedupeKey => '$trackerName|$op|${jsonEncode(args)}';

  TrackerQueuedWrite copyWith({int? attempts, int? nextAttemptAtMs, String? lastError}) =>
      TrackerQueuedWrite(
        trackerName: trackerName,
        op: op,
        args: args,
        auto: auto,
        attempts: attempts ?? this.attempts,
        enqueuedAtMs: enqueuedAtMs,
        nextAttemptAtMs: nextAttemptAtMs ?? this.nextAttemptAtMs,
        lastError: lastError ?? this.lastError,
      );

  Map<String, Object?> toMap() => {
        'trackerName': trackerName,
        'op': op,
        'args': args,
        'auto': auto,
        'attempts': attempts,
        'enqueuedAtMs': enqueuedAtMs,
        'nextAttemptAtMs': nextAttemptAtMs,
        'lastError': ?lastError,
      };

  static TrackerQueuedWrite? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final trackerName = raw['trackerName'];
    final op = raw['op'];
    final args = raw['args'];
    if (trackerName is! String || op is! String || args is! Map) return null;
    return TrackerQueuedWrite(
      trackerName: trackerName,
      op: op,
      args: {
        for (final e in args.entries)
          if (e.key is String) e.key as String: e.value,
      },
      auto: raw['auto'] == true,
      attempts: (raw['attempts'] as num?)?.toInt() ?? 0,
      enqueuedAtMs: (raw['enqueuedAtMs'] as num?)?.toInt() ?? 0,
      nextAttemptAtMs: (raw['nextAttemptAtMs'] as num?)?.toInt() ?? 0,
      lastError: raw['lastError'] as String?,
    );
  }
}

/// Storage seam for [TrackerRetryQueue] so tests can use memory and the app
/// uses Hive.
abstract interface class TrackerRetryStore {
  Future<List<TrackerQueuedWrite>> load();
  Future<void> save(List<TrackerQueuedWrite> entries);
}

class MemoryTrackerRetryStore implements TrackerRetryStore {
  MemoryTrackerRetryStore([List<TrackerQueuedWrite>? seed])
      : _entries = [...?seed];

  List<TrackerQueuedWrite> _entries;

  @override
  Future<List<TrackerQueuedWrite>> load() async => [..._entries];

  @override
  Future<void> save(List<TrackerQueuedWrite> entries) async {
    _entries = [...entries];
  }
}

/// Hive-backed store. The whole queue is one list under one key — it is
/// small (bounded by [TrackerRetryQueue.maxEntries]) and rewritten whole.
class HiveTrackerRetryStore implements TrackerRetryStore {
  static const String boxName = 'tracker_retry_queue';
  static const String _key = 'entries';

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
  }

  Box get _box => Hive.box(boxName);

  @override
  Future<List<TrackerQueuedWrite>> load() async {
    if (!Hive.isBoxOpen(boxName)) return const [];
    final raw = _box.get(_key);
    if (raw is! List) return const [];
    return [
      for (final e in raw) ?TrackerQueuedWrite.fromMap(e),
    ];
  }

  @override
  Future<void> save(List<TrackerQueuedWrite> entries) async {
    if (!Hive.isBoxOpen(boxName)) await init();
    await _box.put(_key, [for (final e in entries) e.toMap()]);
  }
}

/// Persistent retry queue for transient tracker write failures.
class TrackerRetryQueue {
  TrackerRetryQueue(this._store);

  final TrackerRetryStore _store;
  List<TrackerQueuedWrite> _entries = const [];
  bool _loaded = false;

  /// Hard bound so a permanently broken tracker cannot grow the box forever;
  /// oldest entries are dropped first.
  static const int maxEntries = 200;

  /// Replay attempts before an entry is dropped as undeliverable.
  static const int maxAttempts = 8;

  Future<void> load() async {
    if (_loaded) return;
    _entries = await _store.load();
    _loaded = true;
  }

  List<TrackerQueuedWrite> get entries => List.unmodifiable(_entries);
  int get length => _entries.length;
  bool get isEmpty => _entries.isEmpty;

  Future<void> enqueue(TrackerQueuedWrite entry) async {
    await load();
    _entries = [
      for (final e in _entries)
        if (e.dedupeKey != entry.dedupeKey) e,
      entry,
    ];
    if (_entries.length > maxEntries) {
      _entries = _entries.sublist(_entries.length - maxEntries);
    }
    await _store.save(_entries);
  }

  Future<void> remove(TrackerQueuedWrite entry) async {
    await load();
    _entries = [
      for (final e in _entries)
        if (e.dedupeKey != entry.dedupeKey) e,
    ];
    await _store.save(_entries);
  }

  Future<void> replace(TrackerQueuedWrite entry) async {
    await load();
    _entries = [
      for (final e in _entries)
        if (e.dedupeKey == entry.dedupeKey) entry else e,
    ];
    await _store.save(_entries);
  }

  /// Backoff before the next replay: 1, 2, 4, ... minutes, capped at 6 h.
  static Duration backoffFor(int attempts) {
    final minutes = 1 << attempts.clamp(0, 9);
    return Duration(minutes: minutes > 360 ? 360 : minutes);
  }
}
