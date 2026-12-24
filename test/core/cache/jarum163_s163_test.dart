import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/cache/memory_cache.dart';
import 'package:hutatsu/core/time/clock.dart';

/// Jarum163: invalid MemoryCache bounds fail closed. A non-positive
/// capacity stores nothing under either eviction timing (beforeInsert
/// used to retain one entry past a zero/negative cap, and a negative
/// capacity was guarded only by an assert that release builds drop),
/// and a negative TTL stores nothing instead of retaining an entry
/// that can never be fresh. Valid bounds keep their exact semantics.
void main() {
  test('capacity zero stores nothing under both eviction timings', () {
    for (final timing in CacheEvictionTiming.values) {
      final cache = MemoryCache<String, int>(
        capacity: 0,
        evictionTiming: timing,
      );
      cache.put('a', 1);
      cache.put('b', 2);
      expect(cache.length, 0);
      expect(cache.get('a'), isNull);
      expect(cache.lookup('b').hit, isFalse);
    }
  });

  test('negative capacity stores nothing and does not throw', () {
    for (final timing in CacheEvictionTiming.values) {
      final cache = MemoryCache<String, int>(
        capacity: -2,
        evictionTiming: timing,
      );
      cache.put('a', 1);
      cache.put('b', 2);
      expect(cache.length, 0);
      expect(cache.get('b'), isNull);
    }
  });

  test('negative TTL stores nothing and evicts nobody', () {
    final clock = FakeClock(DateTime(2026, 1, 1, 12));
    final byDefault = MemoryCache<String, int>(
      ttl: const Duration(seconds: -1),
      clock: clock,
    );
    byDefault.put('a', 1);
    expect(byDefault.length, 0);
    expect(byDefault.lookup('a').hit, isFalse);

    final cache = MemoryCache<String, int>(
      capacity: 2,
      evictionTiming: CacheEvictionTiming.beforeInsert,
      clock: clock,
    );
    cache.put('a', 1);
    cache.put('b', 2);
    // Replacing a fresh entry with a negative TTL drops that entry;
    // a new key with a negative TTL must not evict the oldest either.
    cache.put('a', 9, ttl: const Duration(seconds: -5));
    expect(cache.lookup('a').hit, isFalse);
    expect(cache.get('b'), 2);
    cache.put('c', 3, ttl: const Duration(seconds: -5));
    expect(cache.length, 1);
    expect(cache.get('b'), 2);
  });

  test('valid bounds keep exact semantics', () {
    final before = MemoryCache<String, int>(
      capacity: 2,
      evictionTiming: CacheEvictionTiming.beforeInsert,
    );
    before.put('a', 1);
    before.put('b', 2);
    // Documented beforeInsert quirk: updating an existing key at full
    // capacity still evicts the oldest entry first.
    before.put('b', 22);
    expect(before.length, 1);
    expect(before.get('b'), 22);
    expect(before.get('a'), isNull);

    final after = MemoryCache<String, int>(capacity: 1);
    after.put('a', 1);
    after.put('b', 2);
    expect(after.length, 1);
    expect(after.get('b'), 2);

    final unbounded = MemoryCache<String, int>();
    unbounded.put('a', 1);
    unbounded.put('b', 2);
    expect(unbounded.length, 2);

    // Zero TTL stays the documented expired-but-retained entry.
    final clock = FakeClock(DateTime(2026, 1, 1, 12));
    final zeroTtl = MemoryCache<String, int>(
      ttl: Duration.zero,
      clock: clock,
    );
    zeroTtl.put('a', 1);
    expect(zeroTtl.lookup('a').hit, isFalse);
    expect(zeroTtl.length, 1);
    expect(zeroTtl.remove('a'), 1);
  });
}
