import 'dart:convert';

import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';

import 'tracker.dart';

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
  // S95 jarum95 + S96 jarum96: args NaN/Infinity
  // (termasuk nested Map/List) membunuh jsonEncode
  // dedupe/toMap — SATU sanitasi rekursif: nilai
  // non-finite jadi penanda string stabil, kunci
  // bukan-String jadi string, dedupe tetap beda
  // NaN vs Infinity.
  // S97 jarum97: kunci nested bukan-String tabrakan
  // stringify ({1:'a','1':'b'} hilang satu di dedupe/
  // toMap) — kunci bertipe penanda, String berawalan '#'
  // di-escape agar tidak tabrakan penanda. Nilai non-JSON
  // (Object/Set/DateTime) jadi penanda stabil, bukan
  // throw yang membunuh enqueue/dedupe.
  static String _jsonKey(Object? k) => switch (k) {
        String s => s.startsWith('#') ? '#s:$s' : s,
        _ => '#${k.runtimeType}:$k',
      };

  // S99 jarum99: string sah 'unsupported:Object'/
  // 'nonfinite:NaN' tabrakan penanda dedupe — string
  // berawalan penanda di-escape '#s:', fromMap men-decode
  // penanda nested agar roundtrip dedupe stabil.
  static bool _isMarkerString(String s) =>
      s.startsWith('#s:') ||
      s.startsWith('unsupported:') ||
      s.startsWith('nonfinite:');

  static Object? _jsonSafe(Object? v) => switch (v) {
        num n when !n.isFinite => 'nonfinite:$n',
        Map m => {
            for (final e in m.entries) _jsonKey(e.key): _jsonSafe(e.value),
          },
        List l => [for (final e in l) _jsonSafe(e)],
        String s => _isMarkerString(s) ? '#s:$s' : s,
        _UnsupportedMarker m => 'unsupported:${m.type}',
        num _ || bool _ || null => v,
        _ => 'unsupported:${v.runtimeType}',
      };

  static Object? _decodeKey(Object? k) {
    if (k is! String) return k;
    if (k.startsWith('#s:')) return k.substring(3);
    if (k.startsWith('#int:')) return int.tryParse(k.substring(5)) ?? k;
    if (k.startsWith('#double:')) {
      return double.tryParse(k.substring(8)) ?? k;
    }
    if (k == '#bool:true') return true;
    if (k == '#bool:false') return false;
    return k;
  }

  static Object? _decodeValue(Object? v) => switch (v) {
        String s when s.startsWith('#s:') => s.substring(3),
        String s when s.startsWith('nonfinite:') =>
          switch (s.substring(10)) {
            'NaN' => double.nan,
            'Infinity' => double.infinity,
            '-Infinity' => double.negativeInfinity,
            _ => s,
          },
        String s when s.startsWith('unsupported:') =>
          _UnsupportedMarker(s.substring(12)),
        Map m => {
            for (final e in m.entries)
              _decodeKey(e.key): _decodeValue(e.value),
          },
        List l => [for (final e in l) _decodeValue(e)],
        _ => v,
      };

  static Map<String, Object?> _decodeArgs(Map args) {
    final out = <String, Object?>{};
    for (final e in args.entries) {
      final k = _decodeKey(e.key);
      if (k is String) out[k] = _decodeValue(e.value);
    }
    return out;
  }

  String get dedupeKey => '$trackerName|$op|${jsonEncode(_jsonSafe(args))}';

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
        'args': _jsonSafe(args),
        'auto': auto,
        'attempts': attempts,
        'enqueuedAtMs': enqueuedAtMs,
        'nextAttemptAtMs': nextAttemptAtMs,
        'lastError': ?lastError,
      };

  // Pin S95 utuh: hitungan string rusak jadi 0
  // (tipe simpan int), bukan diterima kanonik S93.
  // S121 jarum121: batas atas per-field - nextAttempt
  // raksasa/1e30 saturasi int64max membuat flush
  // non-force melewati entri selamanya, attempts
  // int64max+1 overflow; rusak jadi 0 pola S95.
  // attempts sah <= maxAttempts (flush membuang di
  // batas itu), stempel sah tidak jauh di masa depan
  // (backoff maks 6 jam; kelonggaran jam 7 hari).
  static int _countOrZero(Object? v, int max) =>
      (v is int && v >= 0 && v <= max)
          ? v
          : (v is double &&
                  v.isFinite &&
                  v >= 0 &&
                  v <= max &&
                  v == v.truncate())
              ? v.toInt()
              : 0;

  static TrackerQueuedWrite? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final trackerName = raw['trackerName'];
    final op = raw['op'];
    final args = raw['args'];
    if (trackerName is! String || op is! String || args is! Map) return null;
    // S101 jarum101: nama/op spasi tidak pernah cocok
    // tracker, auto 1/'true' hilang — kanonik S97/S100.
    final stampMax = DateTime.now().millisecondsSinceEpoch +
        const Duration(days: 7).inMilliseconds;
    final name = trackerEntryTitleText(trackerName);
    final operation = trackerEntryTitleText(op);
    if (name == null || operation == null) return null;
    return TrackerQueuedWrite(
      trackerName: name,
      op: operation,
      args: _decodeArgs(args),
      auto: trackerBoolText(raw['auto']) == true,
      // S95 jarum95: cast String/num membunuh load()
      // SELURUH antrean; negatif/pecahan jadi 0.
      attempts: _countOrZero(raw['attempts'], TrackerRetryQueue.maxAttempts),
      enqueuedAtMs: _countOrZero(raw['enqueuedAtMs'], stampMax),
      nextAttemptAtMs: _countOrZero(raw['nextAttemptAtMs'], stampMax),
      lastError: trackerEntryTitleText(raw['lastError']),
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

  /// jarum143: the box may already be open as a typed box.
  /// A plain Hive.box call then throws HiveError, aborting
  /// load (pending count / flush / enqueue) instead of the
  /// documented closed/non-List degradation to an empty
  /// queue. Only the untyped / Object spellings can hold
  /// our entry list; any other open type reads as empty
  /// and refuses writes.
  Box<dynamic>? get _boxOrNull {
    if (!Hive.isBoxOpen(boxName)) return null;
    try {
      return Hive.box<dynamic>(boxName);
    } on HiveError {
      // Fall through to the Object spellings.
    }
    try {
      return Hive.box<Object?>(boxName);
    } on HiveError {
      // Fall through.
    }
    try {
      return Hive.box<Object>(boxName);
    } on HiveError {
      return null;
    }
  }

  @override
  Future<List<TrackerQueuedWrite>> load() async {
    final box = _boxOrNull;
    if (box == null) return const [];
    final raw = box.get(_key);
    if (raw is! List) return const [];
    return [
      for (final e in raw) ?TrackerQueuedWrite.fromMap(e),
    ];
  }

  @override
  Future<void> save(List<TrackerQueuedWrite> entries) async {
    if (!Hive.isBoxOpen(boxName)) await init();
    final box = _boxOrNull;
    if (box == null) {
      // jarum143: never write into a foreign-typed box, and
      // never let a queued write look persisted when it was not.
      throw StateError('tracker_retry_queue unavailable');
    }
    await box.put(_key, [for (final e in entries) e.toMap()]);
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

/// S99 jarum99: penanda nilai non-JSON hasil decode
/// fromMap — _jsonSafe menulisnya kembali persis sebagai
/// 'unsupported:TYPE' agar dedupe roundtrip stabil.
class _UnsupportedMarker {
  const _UnsupportedMarker(this.type);
  final String type;
}
