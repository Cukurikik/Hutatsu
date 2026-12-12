import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/cache/memory_cache.dart';
import 'package:hutatsu/core/time/clock.dart';

/// Round 37: one generic [MemoryCache] replaces the hand-copied Map
/// caches and their manual `remove(keys.first)` eviction. The migrated
/// sites did NOT share one policy — true LRU vs plain FIFO, evict
/// before vs after insert, TTL fresh-at-the-boundary vs expired-at-
/// the-boundary, expired entry removed vs retained — so these tests
/// pin each variant exactly as the old code behaved, driven by a
/// [FakeClock] instead of the wall clock.
void main() {
  group('TTL boundaries', () {
    test('exclusive TTL: hit before, miss at exactly the TTL, '
        'expired entry retained', () {
      final clock = FakeClock(DateTime(2026, 1, 1, 12));
      final cache = MemoryCache<String, int>(
        ttl: const Duration(minutes: 10),
        clock: clock,
      );
      cache.put('a', 1);
      clock.advance(const Duration(minutes: 9, seconds: 59));
      expect(cache.get('a'), 1);
      clock.advance(const Duration(seconds: 1));
      expect(cache.lookup('a').hit, isFalse);
      expect(cache.get('a'), isNull);
      // Retained like the old stale entries: still counted, still
      // removable, still reported by remove.
      expect(cache.length, 1);
      expect(cache.containsKey('a'), isTrue);
      expect(cache.remove('a'), 1);
      expect(cache.length, 0);
    });

    test('inclusive TTL: still fresh at exactly the TTL '
        '(page-list cache semantics)', () {
      final clock = FakeClock(DateTime(2026, 1, 1, 12));
      final cache = MemoryCache<String, int>(
        ttl: const Duration(minutes: 10),
        ttlInclusive: true,
        clock: clock,
      );
      cache.put('a', 1);
      clock.advance(const Duration(minutes: 10));
      expect(cache.get('a'), 1);
      clock.advance(const Duration(milliseconds: 1));
      expect(cache.get('a'), isNull);
    });

    test('evictExpiredOnAccess removes the expired entry on lookup '
        '(Stremio semantics)', () {
      final clock = FakeClock(DateTime(2026, 1, 1, 12));
      final cache = MemoryCache<String, int>(
        ttl: const Duration(minutes: 5),
        evictExpiredOnAccess: true,
        clock: clock,
      );
      cache.put('a', 1);
      clock.advance(const Duration(minutes: 5));
      expect(cache.lookup('a').hit, isFalse);
      expect(cache.length, 0);
      expect(cache.containsKey('a'), isFalse);
    });

    test('per-entry TTL overrides the default (Stremio lifetimes)', () {
      final clock = FakeClock(DateTime(2026, 1, 1, 12));
      final cache = MemoryCache<String, int>(
        ttl: const Duration(minutes: 15),
        clock: clock,
      );
      cache.put('manifest', 1);
      cache.put('streams', 2, ttl: const Duration(seconds: 30));
      clock.advance(const Duration(seconds: 30));
      expect(cache.get('streams'), isNull);
      expect(cache.get('manifest'), 1);
      clock.advance(const Duration(minutes: 14, seconds: 30));
      expect(cache.get('manifest'), isNull);
    });

    test('re-putting restarts the TTL from the new store instant', () {
      final clock = FakeClock(DateTime(2026, 1, 1, 12));
      final cache = MemoryCache<String, int>(
        ttl: const Duration(minutes: 10),
        clock: clock,
      );
      cache.put('a', 1);
      clock.advance(const Duration(minutes: 9));
      cache.put('a', 2);
      clock.advance(const Duration(minutes: 9));
      expect(cache.get('a'), 2);
      clock.advance(const Duration(minutes: 1));
      expect(cache.get('a'), isNull);
    });

    test('no TTL never expires', () {
      final clock = FakeClock(DateTime(2026, 1, 1, 12));
      final cache = MemoryCache<String, int>(clock: clock);
      cache.put('a', 1);
      clock.advance(const Duration(days: 3650));
      expect(cache.get('a'), 1);
    });
  });

  group('capacity and eviction order', () {
    test('FIFO: a hit does not protect the oldest entry', () {
      final cache = MemoryCache<String, int>(capacity: 3);
      cache.put('a', 1);
      cache.put('b', 2);
      cache.put('c', 3);
      expect(cache.get('a'), 1);
      cache.put('d', 4);
      expect(cache.keys.toList(), ['b', 'c', 'd']);
    });

    test('LRU: a hit makes the entry most recently used', () {
      final cache = MemoryCache<String, int>(capacity: 3, touchOnGet: true);
      cache.put('a', 1);
      cache.put('b', 2);
      cache.put('c', 3);
      expect(cache.get('a'), 1);
      cache.put('d', 4);
      expect(cache.keys.toList(), ['c', 'a', 'd']);
    });

    test('peek never touches, even on an LRU cache', () {
      final cache = MemoryCache<String, int>(capacity: 3, touchOnGet: true);
      cache.put('a', 1);
      cache.put('b', 2);
      cache.put('c', 3);
      expect(cache.peek('a'), 1);
      cache.put('d', 4);
      expect(cache.keys.toList(), ['b', 'c', 'd']);
    });

    test('touchOnPut moves a re-put key to most recent; without it '
        'the key keeps its original position', () {
      final touching = MemoryCache<String, int>(
        capacity: 3,
        touchOnPut: true,
      );
      touching.put('a', 1);
      touching.put('b', 2);
      touching.put('c', 3);
      touching.put('a', 10);
      touching.put('d', 4);
      expect(touching.keys.toList(), ['c', 'a', 'd']);
      expect(touching.get('a'), 10);

      final inPlace = MemoryCache<String, int>(capacity: 3);
      inPlace.put('a', 1);
      inPlace.put('b', 2);
      inPlace.put('c', 3);
      inPlace.put('a', 10);
      inPlace.put('d', 4);
      expect(inPlace.keys.toList(), ['b', 'c', 'd']);
    });

    test('beforeInsert evicts even when the insert is an update of '
        'an existing key (palette/recommendation semantics)', () {
      final cache = MemoryCache<String, int>(
        capacity: 3,
        evictionTiming: CacheEvictionTiming.beforeInsert,
      );
      cache.put('a', 1);
      cache.put('b', 2);
      cache.put('c', 3);
      // Updating 'b' would not grow the cache, but the old code
      // evicted the oldest entry before assigning anyway.
      cache.put('b', 20);
      expect(cache.keys.toList(), ['b', 'c']);
      expect(cache.get('b'), 20);
      cache.put('d', 4);
      expect(cache.keys.toList(), ['b', 'c', 'd']);
    });

    test('afterInsert update of an existing key evicts nothing', () {
      final cache = MemoryCache<String, int>(capacity: 3);
      cache.put('a', 1);
      cache.put('b', 2);
      cache.put('c', 3);
      cache.put('b', 20);
      expect(cache.keys.toList(), ['a', 'b', 'c']);
      expect(cache.get('b'), 20);
    });

    test('capacity is a hard bound across many inserts', () {
      final cache = MemoryCache<int, int>(capacity: 2, touchOnGet: true);
      for (var i = 0; i < 10; i++) {
        cache.put(i, i * 10);
      }
      expect(cache.length, 2);
      expect(cache.keys.toList(), [8, 9]);
    });

    test('unbounded cache keeps everything', () {
      final cache = MemoryCache<int, int>();
      for (var i = 0; i < 500; i++) {
        cache.put(i, i);
      }
      expect(cache.length, 500);
      expect(cache.get(0), 0);
      expect(cache.get(499), 499);
    });
  });

  group('values and invalidation', () {
    test('a cached null is a hit, distinct from a miss', () {
      final cache = MemoryCache<String, int?>(capacity: 2);
      cache.put('known-null', null);
      final hit = cache.lookup('known-null');
      expect(hit.hit, isTrue);
      expect(hit.value, isNull);
      expect(cache.lookup('absent').hit, isFalse);
      expect(cache.containsKey('known-null'), isTrue);
    });

    test('remove and clear invalidate immediately', () {
      final cache = MemoryCache<String, int>();
      cache.put('a', 1);
      cache.put('b', 2);
      expect(cache.remove('a'), 1);
      expect(cache.get('a'), isNull);
      expect(cache.remove('a'), isNull);
      cache.clear();
      expect(cache.isEmpty, isTrue);
      expect(cache.get('b'), isNull);
    });

    test('removeWhere drops only matching entries, oldest-first', () {
      final cache = MemoryCache<String, int>();
      cache.put('m|1|0', 1);
      cache.put('m|2|0', 2);
      cache.put('meta|1', 3);
      cache.removeWhere((key, _) => key.split('|')[1] == '1');
      expect(cache.keys.toList(), ['m|2|0']);
    });

    test('entries and values iterate oldest-first', () {
      final cache = MemoryCache<String, int>(touchOnGet: true);
      cache.put('a', 1);
      cache.put('b', 2);
      cache.get('a');
      expect(cache.entries.map((e) => '${e.key}=${e.value}').toList(), [
        'b=2',
        'a=1',
      ]);
      expect(cache.values.toList(), [2, 1]);
    });
  });
}
