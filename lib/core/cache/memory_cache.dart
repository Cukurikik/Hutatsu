import 'dart:collection';

import '../time/clock.dart';

/// When a bounded [MemoryCache] drops its oldest entry.
///
/// The two timings are NOT interchangeable, and both existed in the
/// hand-rolled caches this type replaces:
///
/// * [beforeInsert] — the parental-guide / palette / watch-provider /
///   recommendation caches evicted one entry *before* inserting when
///   `length >= capacity`, even if the insert then turned out to be an
///   update of an existing key that would not have grown the cache.
/// * [afterInsert] — the extras / badges / translation / page-list /
///   Stremio / backdrop / seek-frame caches inserted first and then
///   evicted while `length > capacity`.
enum CacheEvictionTiming { beforeInsert, afterInsert }

/// The shared in-memory cache, replacing the hand-copied `Map` caches
/// (and their manual `remove(keys.first)` eviction) that used to be
/// re-implemented per service with slightly different policies.
///
/// Every policy knob exists because a real call site already behaved
/// that way; nothing here "fixes" a site's policy into a different one:
///
/// * **Order.** Entries iterate oldest-first. [touchOnGet] makes a hit
///   the most recently used entry (true LRU — the extras/badges/
///   translation/Stremio/backdrop/seek caches removed and re-inserted
///   on a hit); without it, eviction is plain FIFO by insertion (the
///   parental-guide/palette/watch-provider/recommendation caches never
///   re-inserted on a hit, so calling them LRU would have been a lie).
///   [touchOnPut] likewise mirrors whether the old code removed before
///   re-inserting an existing key (translation/page-list/Stremio) or
///   assigned in place, keeping the key's original position (seek
///   frames, backdrop failures, every FIFO cache).
/// * **Capacity.** Null means unbounded, exactly as the old map was.
///   A capacity never shrinks a cache that was unbounded before. A
///   non-positive capacity is invalid and stores nothing, as does a
///   negative TTL (zero TTL keeps the expired-but-retained entry).
/// * **TTL.** [ttl] is the default lifetime; [put] may override it per
///   entry (Stremio's manifest/meta/streams lifetimes). Time comes
///   only from the injected [Clock] (round 36), defaulting to
///   [SystemClock]. [ttlInclusive] preserves the boundary each site
///   already had: the page-list cache was stale only when
///   `age > ttl` (still fresh at exactly the TTL), while Stremio,
///   prefetch/resolved/search and the backdrop failure window all
///   expired at exactly the TTL (`age < ttl` to stay fresh).
/// * **Expired entries.** [evictExpiredOnAccess] mirrors Stremio,
///   whose lookup removed an expired entry; the other TTL caches left
///   the stale entry in place (it still counted toward capacity and
///   `remove` still reported it) until it was overwritten or evicted.
///
/// A cached null is a real value: [lookup] reports `hit` separately
/// from the value, so `MemoryCache<String, int?>` can distinguish
/// "known to be null" from "not cached". [get] is the convenience form
/// for non-nullable value types.
///
/// This is a plain synchronous structure for one isolate, like the
/// maps it replaces: it adds no locking, no future coalescing and no
/// stale-while-revalidate. Call sites that cached futures or kept an
/// in-flight map keep doing exactly that around it.
final class MemoryCache<K, V> {
  MemoryCache({
    int? capacity,
    Duration? ttl,
    this.ttlInclusive = false,
    this.evictExpiredOnAccess = false,
    this.touchOnGet = false,
    this.touchOnPut = false,
    this.evictionTiming = CacheEvictionTiming.afterInsert,
    Clock? clock,
  }) : _capacity = capacity == null || capacity > 0 ? capacity : 0,
       _ttl = ttl,
       _clock = clock ?? const SystemClock();

  final int? _capacity;
  final Duration? _ttl;
  final Clock _clock;

  /// Whether an entry whose age is exactly its TTL is still fresh.
  final bool ttlInclusive;

  /// Whether looking up an expired entry also removes it.
  final bool evictExpiredOnAccess;

  /// Whether a hit moves the entry to most-recently-used (LRU).
  final bool touchOnGet;

  /// Whether re-putting an existing key moves it to most-recent.
  final bool touchOnPut;

  /// Whether capacity eviction runs before or after an insert.
  final CacheEvictionTiming evictionTiming;

  final LinkedHashMap<K, _Entry<V>> _entries = LinkedHashMap();

  /// Number of stored entries, including expired ones that have not
  /// been removed — the old maps counted those too.
  int get length => _entries.length;

  bool get isEmpty => _entries.isEmpty;

  bool get isNotEmpty => _entries.isNotEmpty;

  /// Keys oldest-first, including expired-but-retained entries.
  Iterable<K> get keys => _entries.keys;

  /// Values in [keys] order, including expired-but-retained entries.
  Iterable<V> get values => _entries.values.map((entry) => entry.value);

  /// Entries oldest-first, including expired-but-retained ones.
  Iterable<MapEntry<K, V>> get entries =>
      _entries.entries.map((entry) => MapEntry(entry.key, entry.value.value));

  /// Whether [key] is stored at all, fresh or expired-but-retained.
  bool containsKey(K key) => _entries.containsKey(key);

  bool _isFresh(_Entry<V> entry) {
    final ttl = entry.ttl;
    if (ttl == null) return true;
    final age = _clock.now().difference(entry.storedAt!);
    return ttlInclusive ? age <= ttl : age < ttl;
  }

  /// Looks [key] up, applying expiry and [touchOnGet].
  ///
  /// `hit` is false for a missing key and for an expired entry; a
  /// cached null value reports `hit: true, value: null`.
  ({bool hit, V? value}) lookup(K key) {
    final entry = _entries[key];
    if (entry == null) return (hit: false, value: null);
    if (!_isFresh(entry)) {
      if (evictExpiredOnAccess) _entries.remove(key);
      return (hit: false, value: null);
    }
    if (touchOnGet) {
      _entries.remove(key);
      _entries[key] = entry;
    }
    return (hit: true, value: entry.value);
  }

  /// The fresh value for [key], or null on a miss/expiry (and for a
  /// cached null — use [lookup] when that distinction matters).
  V? get(K key) => lookup(key).value;

  /// Like [get] but never touches the entry's position and never
  /// removes an expired entry: a pure read, mirroring the old plain
  /// `map[key]` peeks (synchronous backdrop/palette/frame reads).
  V? peek(K key) {
    final entry = _entries[key];
    if (entry == null || !_isFresh(entry)) return null;
    return entry.value;
  }

  /// Stores [value] under [key], evicting per [evictionTiming].
  ///
  /// [ttl] overrides the cache's default lifetime for this entry only.
  /// The store instant is read from the [Clock] only when the entry
  /// actually has a lifetime, so TTL-free caches never read the clock.
  void put(K key, V value, {Duration? ttl}) {
    final capacity = _capacity;
    // Invalid bounds fail closed instead of retaining entries past
    // the cap: a non-positive capacity (a negative one was guarded
    // only by an assert release builds drop, and beforeInsert kept
    // one entry past a zero cap) stores nothing, and a negative TTL
    // stores nothing rather than an entry that can never be fresh.
    // Checked before eviction so an invalid put evicts nobody; a
    // negative-TTL replacement still drops the entry it replaced.
    if (capacity != null && capacity <= 0) {
      _entries.clear();
      return;
    }
    final effectiveTtl = ttl ?? _ttl;
    if (effectiveTtl != null && effectiveTtl.isNegative) {
      _entries.remove(key);
      return;
    }
    if (evictionTiming == CacheEvictionTiming.beforeInsert &&
        capacity != null &&
        _entries.length >= capacity &&
        _entries.isNotEmpty) {
      _entries.remove(_entries.keys.first);
    }
    if (touchOnPut) _entries.remove(key);
    _entries[key] = _Entry(
      value,
      effectiveTtl == null ? null : _clock.now(),
      effectiveTtl,
    );
    if (evictionTiming == CacheEvictionTiming.afterInsert &&
        capacity != null) {
      while (_entries.length > capacity) {
        _entries.remove(_entries.keys.first);
      }
    }
  }

  /// Removes [key] whether fresh or expired-but-retained, returning
  /// its value (null when absent, or when the cached value was null).
  V? remove(K key) => _entries.remove(key)?.value;

  /// Removes every entry [test] accepts, oldest-first.
  void removeWhere(bool Function(K key, V value) test) {
    _entries.removeWhere((key, entry) => test(key, entry.value));
  }

  /// Drops every entry.
  void clear() => _entries.clear();
}

final class _Entry<V> {
  const _Entry(this.value, this.storedAt, this.ttl);

  final V value;

  /// When the entry was stored; null exactly when [ttl] is null.
  final DateTime? storedAt;

  /// This entry's lifetime; null means it never expires.
  final Duration? ttl;
}
