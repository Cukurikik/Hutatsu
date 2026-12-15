import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/collections/stable_sort.dart';

// Fixture: key may tie, id is always unique — a fixture whose id IS the
// title would hide exactly the ties this helper exists for.
typedef _Item = ({int key, String id});

List<String> _ids(List<_Item> xs) => [for (final x in xs) x.id];
int _byKey(_Item a, _Item b) => a.key.compareTo(b.key);
int _byKeyDesc(_Item a, _Item b) => b.key.compareTo(a.key);

/// Asserts [out] is sorted by key and that within each key the ids are
/// a subsequence of [input] in the same relative order (stability as a
/// property, for the large-n cases where a literal list is unreadable).
void _expectStableByKey(List<_Item> input, List<_Item> out,
    {bool descending = false}) {
  expect(out.length, input.length);
  expect(_ids(out).toSet(), _ids(input).toSet(), reason: 'not a permutation');
  for (var i = 1; i < out.length; i++) {
    final c = out[i - 1].key.compareTo(out[i].key);
    expect(descending ? c >= 0 : c <= 0, isTrue,
        reason: 'keys out of order at $i');
  }
  final position = {for (var i = 0; i < input.length; i++) input[i].id: i};
  final lastSeen = <int, int>{};
  for (final x in out) {
    final at = position[x.id]!;
    final prev = lastSeen[x.key];
    if (prev != null) {
      expect(at, greaterThan(prev),
          reason: 'tie order for key ${x.key} was not preserved');
    }
    lastSeen[x.key] = at;
  }
}

void main() {
  group('stability: ties keep the original order', () {
    test('small tied input keeps tie order', () {
      final src = [(key: 1, id: 'a'), (key: 0, id: 'b'), (key: 1, id: 'c'),
        (key: 0, id: 'd')];
      expect(_ids(stableSorted(src, _byKey)), ['b', 'd', 'a', 'c']);
    });

    test('n=1000 all tied: output is exactly the input order', () {
      // Dart List.sort is insertion-sort (accidentally stable) for small
      // n, so only a large n proves anything — this is the test a plain
      // List.sort implementation must fail (mutation M1).
      final src = [for (var i = 0; i < 1000; i++) (key: 0, id: 'i$i')];
      expect(_ids(stableSorted(src, _byKey)), _ids(src));
    });

    test('n=999 interleaved ties keep per-key original order', () {
      final src = [for (var i = 0; i < 999; i++) (key: i % 7, id: 'i$i')];
      _expectStableByKey(src, stableSorted(src, _byKey));
    });

    test('already sorted, fully reversed, and one dominant key', () {
      final sorted = [for (var i = 0; i < 50; i++) (key: i, id: 'i$i')];
      expect(_ids(stableSorted(sorted, _byKey)), _ids(sorted));
      final reversed = sorted.reversed.toList();
      expect(_ids(stableSorted(reversed, _byKey)), _ids(sorted));
      final dominant = [
        for (var i = 0; i < 500; i++) (key: 5, id: 'i$i'),
        (key: 0, id: 'first'),
      ];
      final out = stableSorted(dominant, _byKey);
      expect(out.first.id, 'first');
      expect(_ids(out.sublist(1)), _ids(dominant.sublist(0, 500)));
    });

    test('idempotent: re-sorting a sorted list changes nothing', () {
      final src = [for (var i = 0; i < 300; i++) (key: i % 5, id: 'i$i')];
      final once = stableSorted(src, _byKey);
      expect(_ids(stableSorted(once, _byKey)), _ids(once));
    });

    test('natural order when no comparator is given', () {
      expect(stableSorted([3, 1, 2, 1]), [1, 1, 2, 3]);
      expect(stableSorted(['b', 'a', 'b']), ['a', 'b', 'b']);
    });
  });

  group('explicit tie-break beats the original order', () {
    test('thenBy total order overrides a reversed tie order', () {
      final src = [(key: 1, id: 'c'), (key: 1, id: 'a'), (key: 0, id: 'z'),
        (key: 1, id: 'b')];
      final cmp = _byKey.thenBy((x) => x.id);
      expect(_ids(stableSorted(src, cmp)), ['z', 'a', 'b', 'c']);
    });

    test('two-level chain: first tie-break, then the second', () {
      final src = [
        (key: 1, id: 'b2'), (key: 1, id: 'a2'), (key: 1, id: 'b1'),
        (key: 0, id: 'z9'), (key: 1, id: 'a1'),
      ];
      // Primary key, then first letter of id, then whole id.
      final cmp = _byKey
          .thenBy((x) => x.id[0])
          .thenBy((x) => x.id);
      expect(_ids(stableSorted(src, cmp)),
          ['z9', 'a1', 'a2', 'b1', 'b2']);
    });

    test('thenByDescending sorts ties down, full ties stay put', () {
      final src = [
        (key: 1, id: 'a'), (key: 1, id: 'c'), (key: 1, id: 'b'),
        (key: 1, id: 'c2'),
      ];
      // Descending by first letter; 'c' vs 'c2' share it, so their
      // original relative order must survive (not reversed).
      final cmp = _byKey.thenByDescending((x) => x.id[0]);
      expect(_ids(stableSorted(src, cmp)), ['c', 'c2', 'b', 'a']);
    });

    test('secondary key is not evaluated when the primary decides', () {
      var calls = 0;
      final cmp = _byKey.thenBy((x) {
        calls++;
        return x.id;
      });
      final src = [for (var i = 0; i < 100; i++) (key: 99 - i, id: 'i$i')];
      stableSorted(src, cmp);
      expect(calls, 0);
    });

    test('non-total tie-break falls back to the original index', () {
      final src = [(key: 1, id: 'x2'), (key: 1, id: 'x1'), (key: 1, id: 'y1')];
      final cmp = _byKey.thenBy((x) => x.id[0]);
      // x-group keeps input order (x2 before x1): the chain tied.
      expect(_ids(stableSorted(src, cmp)), ['x2', 'x1', 'y1']);
    });

    test('thenCompare chains a comparator with null handling', () {
      final src = [(key: 1, id: 'b'), (key: 1, id: 'a'), (key: 0, id: 'z')];
      final cmp = _byKey.thenCompare((a, b) => b.id.compareTo(a.id));
      expect(_ids(stableSorted(src, cmp)), ['z', 'b', 'a']);
    });
  });

  group('determinism under input permutation', () {
    final base = [
      for (var i = 0; i < 60; i++)
        (key: i % 4, id: 'id${i.toString().padLeft(2, '0')}'),
    ];

    test('total-order chain: every permutation gives the same output', () {
      final cmp = _byKey.thenBy((x) => x.id);
      final expected = _ids(stableSorted(base, cmp));
      final permutations = <List<_Item>>[
        base.reversed.toList(),
        [...base.sublist(17), ...base.sublist(0, 17)],
        List.of(base)..shuffle(Random(42)),
        List.of(base)..shuffle(Random(7)),
        List.of(base)..shuffle(Random(2026)),
      ];
      for (final p in permutations) {
        expect(_ids(stableSorted(p, cmp)), expected);
      }
    });

    test('no tie-break: each permutation keeps its own tie order', () {
      // Stability is not a hidden total order: different input tie
      // orders must produce different output tie orders, or arrival
      // order sites would silently change meaning.
      final forward = [(key: 0, id: 'a'), (key: 0, id: 'b'), (key: 0, id: 'c')];
      final backward = forward.reversed.toList();
      expect(_ids(stableSorted(forward, _byKey)), ['a', 'b', 'c']);
      expect(_ids(stableSorted(backward, _byKey)), ['c', 'b', 'a']);
      final shuffled = List.of(base)..shuffle(Random(42));
      _expectStableByKey(shuffled, stableSorted(shuffled, _byKey));
    });

    test('repeated calls on the same input agree', () {
      final a = _ids(stableSorted(base, _byKey));
      final b = _ids(stableSorted(base, _byKey));
      expect(a, b);
    });
  });

  group('descending comparator', () {
    test('direction flips the key, never the ties', () {
      // The old pattern (ascending + .reversed) would give
      // ['d', 'b', 'c', 'a'] here; ties must stay in input order.
      final src = [(key: 1, id: 'a'), (key: 2, id: 'b'), (key: 1, id: 'c'),
        (key: 2, id: 'd')];
      expect(_ids(stableSorted(src, _byKey)), ['a', 'c', 'b', 'd']);
      expect(_ids(stableSorted(src, _byKeyDesc)), ['b', 'd', 'a', 'c']);
    });

    test('descending n=999 interleaved ties keep per-key order', () {
      final src = [for (var i = 0; i < 999; i++) (key: i % 7, id: 'i$i')];
      _expectStableByKey(src, stableSorted(src, _byKeyDesc),
          descending: true);
    });
  });

  group('edges and copy semantics', () {
    test('empty, single, two tied, two reversed', () {
      final empty = <_Item>[];
      final outEmpty = stableSorted(empty, _byKey);
      expect(outEmpty, isEmpty);
      expect(outEmpty, isNot(same(empty)));
      final one = [(key: 1, id: 'a')];
      expect(_ids(stableSorted(one, _byKey)), ['a']);
      expect(stableSorted(one, _byKey), isNot(same(one)));
      final tied = [(key: 1, id: 'a'), (key: 1, id: 'b')];
      expect(_ids(stableSorted(tied, _byKey)), ['a', 'b']);
      final rev = [(key: 2, id: 'a'), (key: 1, id: 'b')];
      expect(_ids(stableSorted(rev, _byKey)), ['b', 'a']);
    });

    test('input is not mutated and the result is independent', () {
      final src = [(key: 2, id: 'a'), (key: 1, id: 'b'), (key: 2, id: 'c')];
      final before = _ids(src);
      final out = stableSorted(src, _byKey);
      expect(_ids(src), before);
      out.clear();
      expect(_ids(src), before);
    });

    test('unmodifiable and const inputs do not throw', () {
      final src = List<_Item>.unmodifiable(
          [(key: 2, id: 'a'), (key: 1, id: 'b')]);
      expect(_ids(stableSorted(src, _byKey)), ['b', 'a']);
      expect(stableSorted(const [2, 1]), [1, 2]);
    });

    test('elements are identical objects, duplicates kept', () {
      final a = Object(), b = Object();
      final src = [b, a, b];
      final out = stableSorted(src, (x, y) => 0);
      expect(out.length, 3);
      expect(identical(out[0], b), isTrue);
      expect(identical(out[1], a), isTrue);
      expect(identical(out[2], b), isTrue);
    });
  });

  group('cost stays reasonable', () {
    test('comparator calls stay within 2 * n * log2(n)', () {
      var calls = 0;
      int counting(_Item a, _Item b) {
        calls++;
        return a.key.compareTo(b.key);
      }

      final rng = Random(1234);
      final src = [for (var i = 0; i < 1024; i++) (key: rng.nextInt(100000), id: 'i$i')];
      stableSorted(src, counting);
      // No wall-clock asserts (flaky on a 2 vCPU box); the call bound
      // is the deterministic proxy and still catches an O(n^2) sort.
      expect(calls, lessThan(1024 * 11 * 2));
      expect(calls, greaterThan(0));
    });

    test('n=10000 interleaved ties sort correctly', () {
      final src = [for (var i = 0; i < 10000; i++) (key: i % 13, id: 'i$i')];
      _expectStableByKey(src, stableSorted(src, _byKey));
    });
  });
}
