import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/collections/reconcile_order.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Fixture: key, element identity and rank vary independently — a
// fixture deriving one from another would hide exactly the policy
// bugs (saved vs arrival order, duplicate value vs position, rank
// vs arrival) this helper exists to pin down.
typedef _Item = ({String? key, String id, int rank});

_Item _i(String? key, String id, [int rank = 0]) =>
    (key: key, id: id, rank: rank);
List<String> _ids(List<_Item> xs) => [for (final x in xs) x.id];
List<_Item> _items(List<String> keys) => [
  for (final k in keys) _i(k, k),
];

/// Review-probe fixture: `==` is coarser than identity — 'x-1' and
/// 'x-2' are equal but distinct items with distinct keys and ranks.
/// A rank table keyed by `==` collapses them; identity must not.
class _Eq {
  const _Eq(this.key, this.id, this.rank);

  final String key;
  final String id;
  final int rank;

  String get _family => id.split('-').first;

  @override
  bool operator ==(Object other) =>
      other is _Eq && other._family == _family;

  @override
  int get hashCode => _family.hashCode;

  @override
  String toString() => id;
}

void main() {
  group('P1 saved order wins exactly', () {
    test('saved subsequence is saved order, new items append', () {
      final out = reconcileOrder(
        _items(['a', 'b', 'c', 'd']),
        ['d', 'b'],
        (x) => x.key,
      );
      expect(_ids(out), ['d', 'b', 'a', 'c']);
    });

    test('permuting arrival of saved items changes nothing saved', () {
      for (final arrival in [
        ['a', 'b', 'c', 'd'],
        ['d', 'c', 'b', 'a'],
        ['c', 'a', 'd', 'b'],
      ]) {
        final out = reconcileOrder(_items(arrival), ['b', 'd'], (x) => x.key);
        expect(_ids(out).where(['b', 'd'].contains), ['b', 'd']);
        // New items keep arrival relative order in the tail.
        expect(
          _ids(out).skip(2),
          arrival.where((k) => k != 'b' && k != 'd'),
        );
      }
    });

    test('saved order is never re-sorted, even byRank', () {
      final items = [_i('a', 'a', 0), _i('b', 'b', 1), _i('c', 'c', 2)];
      final out = reconcileOrder(
        items,
        ['c', 'a'],
        (x) => x.key,
        newItems: NewItemPlacement.byRank,
        rankOf: (x) => x.rank,
      );
      // b (rank 1) slots after a (rank 0), the last lower-ranked
      // present item — saved c,a relative order untouched.
      expect(_ids(out), ['c', 'a', 'b']);
    });
  });

  group('P2 stale dropped, nothing else lost', () {
    test('stale saved keys vanish and shift nothing', () {
      final out = reconcileOrder(
        _items(['a', 'b', 'c']),
        ['gone', 'c', 'also-gone', 'a'],
        (x) => x.key,
      );
      expect(_ids(out), ['c', 'a', 'b']);
    });

    test('all-stale saved = deduped arrival; empty items = empty', () {
      expect(
        _ids(reconcileOrder(_items(['a', 'b', 'a']), ['x'], (x) => x.key)),
        ['a', 'b'],
      );
      for (final placement in NewItemPlacement.values) {
        expect(
          reconcileOrder<_Item, String>(
            const [],
            ['a'],
            (x) => x.key,
            newItems: placement,
            rankOf: placement == NewItemPlacement.byRank
                ? (x) => x.rank
                : null,
          ),
          isEmpty,
        );
      }
    });

    test('empty saved: append/prepend = arrival, byRank = rank order, '
        'omit = empty', () {
      final items = [_i('b', 'b', 2), _i('a', 'a', 0), _i('c', 'c', 1)];
      expect(_ids(reconcileOrder(items, [], (x) => x.key)), ['b', 'a', 'c']);
      expect(
        _ids(reconcileOrder(
          items,
          [],
          (x) => x.key,
          newItems: NewItemPlacement.prepend,
        )),
        ['b', 'a', 'c'],
      );
      expect(
        _ids(reconcileOrder(
          items,
          [],
          (x) => x.key,
          newItems: NewItemPlacement.byRank,
          rankOf: (x) => x.rank,
        )),
        ['a', 'c', 'b'],
      );
      expect(
        reconcileOrder(
          items,
          [],
          (x) => x.key,
          newItems: NewItemPlacement.omit,
        ),
        isEmpty,
      );
    });
  });

  group('P3 new-item placement is explicit per surface', () {
    test('append keeps arrival order after the saved block', () {
      final out = reconcileOrder(
        _items(['x', 'a', 'y', 'b']),
        ['b', 'a'],
        (x) => x.key,
      );
      expect(_ids(out), ['b', 'a', 'x', 'y']);
    });

    test('prepend keeps arrival order before the saved block '
        '(not reversed)', () {
      final out = reconcileOrder(
        _items(['x', 'a', 'y', 'b']),
        ['b', 'a'],
        (x) => x.key,
        newItems: NewItemPlacement.prepend,
      );
      expect(_ids(out), ['x', 'y', 'b', 'a']);
    });

    test('omit drops new items, keeps saved order (subset surface)', () {
      final out = reconcileOrder(
        _items(['x', 'a', 'y', 'b']),
        ['b', 'gone', 'a'],
        (x) => x.key,
        newItems: NewItemPlacement.omit,
      );
      expect(_ids(out), ['b', 'a']);
    });

    test('byRank: home-rows shape — structural slots by rank, '
        'reversed saved sections stay reversed', () {
      // available = [continue, tracker, secA, secB]; user reversed
      // the sections; continue+tracker are new.
      final items = [
        _i('continue', 'continue', 0),
        _i('tracker', 'tracker', 1),
        _i('secA', 'secA', 2),
        _i('secB', 'secB', 3),
      ];
      final out = reconcileOrder(
        items,
        ['secB', 'secA'],
        (x) => x.key,
        newItems: NewItemPlacement.byRank,
        rankOf: (x) => x.rank,
      );
      expect(_ids(out), ['continue', 'tracker', 'secB', 'secA']);
    });

    test('byRank: largest rank appends, no predecessor goes front, '
        'rank ties keep arrival order', () {
      final items = [
        _i('new-big', 'new-big', 9),
        _i('a', 'a', 5),
        _i('tie1', 'tie1', 7),
        _i('tie2', 'tie2', 7),
        _i('new-small', 'new-small', 1),
      ];
      final out = reconcileOrder(
        items,
        ['a'],
        (x) => x.key,
        newItems: NewItemPlacement.byRank,
        rankOf: (x) => x.rank,
      );
      expect(_ids(out), ['new-small', 'a', 'tie1', 'tie2', 'new-big']);
    });

    test('placementOf mixes policies per item (home rows)', () {
      final items = [
        _i('continue', 'continue', 0),
        _i('section:new', 'section:new', 1),
        _i('secA', 'secA', 2),
      ];
      final out = reconcileOrder(
        items,
        ['secA'],
        (x) => x.key,
        rankOf: (x) => x.rank,
        placementOf: (x) => x.key!.startsWith('section:')
            ? NewItemPlacement.append
            : NewItemPlacement.byRank,
      );
      // Structural before secA by rank; the new section appends even
      // though its rank is lower than secA's.
      expect(_ids(out), ['continue', 'secA', 'section:new']);
    });

    test('placementOf omit/prepend leave the saved block intact', () {
      final items = _items(['pre', 'a', 'hide', 'b', 'tail']);
      final out = reconcileOrder(
        items,
        ['b', 'a'],
        (x) => x.key,
        placementOf: (x) => switch (x.key) {
          'pre' => NewItemPlacement.prepend,
          'hide' => NewItemPlacement.omit,
          _ => NewItemPlacement.append,
        },
      );
      expect(_ids(out), ['pre', 'b', 'a', 'tail']);
    });
  });

  group('P4 duplicates collapse first-wins, null never collapses', () {
    test('duplicate items: first value at saved position', () {
      final out = reconcileOrder(
        [_i('a', 'a1'), _i('b', 'b1'), _i('a', 'a2')],
        ['b', 'a'],
        (x) => x.key,
      );
      expect(_ids(out), ['b1', 'a1']);
    });

    test('duplicate items with empty saved: first wins too', () {
      final out = reconcileOrder(
        [_i('a', 'a1'), _i('a', 'a2'), _i('b', 'b1')],
        [],
        (x) => x.key,
      );
      expect(_ids(out), ['a1', 'b1']);
    });

    test('duplicate saved keys: first position wins', () {
      final out = reconcileOrder(
        _items(['a', 'b', 'c']),
        ['b', 'a', 'b', 'c', 'a'],
        (x) => x.key,
      );
      expect(_ids(out), ['b', 'a', 'c']);
    });

    test('null keys: never saved, never collapsed, treated as new', () {
      final items = [_i(null, 'n1'), _i('a', 'a'), _i(null, 'n2')];
      expect(
        _ids(reconcileOrder(items, ['a'], (x) => x.key)),
        ['a', 'n1', 'n2'],
      );
      expect(
        _ids(reconcileOrder(
          items,
          ['a'],
          (x) => x.key,
          newItems: NewItemPlacement.prepend,
        )),
        ['n1', 'n2', 'a'],
      );
      expect(
        _ids(reconcileOrder(
          items,
          ['a'],
          (x) => x.key,
          newItems: NewItemPlacement.omit,
        )),
        ['a'],
      );
    });

    test('canonical MediaItem identityKey collapses true duplicates only',
        () {
      MediaItem item({
        String id = '21',
        String url = 'https://x.test/21',
        String sourceId = 'ani:1',
        String title = 'Show',
        ProviderType type = ProviderType.anime,
      }) => MediaItem(
        id: EntityId(id),
        title: title,
        url: WebUrl(url),
        type: type,
        sourceId: SourceId(sourceId),
      );
      final a = item();
      final sameOtherUrl = item(url: 'https://x.test/other', title: 'Renamed');
      final otherSource = item(sourceId: 'ani:2');
      final zmMovie = item(
        id: 'tmdb:9',
        url: 'zm://movie/tmdb:9',
        sourceId: 'zm',
        type: ProviderType.movie,
      );
      final zmTv = item(
        id: 'tmdb:9',
        url: 'zm://tv/tmdb:9',
        sourceId: 'zm',
        type: ProviderType.movie,
      );
      final noIdA = item(id: '', url: 'https://x.test/a');
      final noIdSameUrl = item(id: '', url: 'https://x.test/a');
      final noIdOtherUrl = item(id: '', url: 'https://x.test/b');
      final anonymous1 = item(id: '', url: '', title: 'Anon 1');
      final anonymous2 = item(id: '', url: '', title: 'Anon 2');
      // Separator forgery: record keys cannot collide via '|' in ids.
      final pipeA = item(id: 'b|c', sourceId: 'a');
      final pipeB = item(id: 'c', sourceId: 'a|b');

      final out = reconcileOrder(
        [
          a, sameOtherUrl, otherSource, zmMovie, zmTv, noIdA,
          noIdSameUrl, noIdOtherUrl, anonymous1, anonymous2, pipeA, pipeB,
        ],
        [zmTv.identityKey!, a.identityKey!],
        (m) => m.identityKey,
      );
      expect(out.first, same(zmTv));
      expect(out[1], same(a));
      expect(out, hasLength(10));
      expect(out.where((m) => m.title.startsWith('Anon')), hasLength(2));
      expect(out, containsAll([otherSource, zmMovie, pipeA, pipeB]));
      expect(out, isNot(contains(sameOtherUrl)));
    });
  });

  group('P5 idempotent (sticky across save/load)', () {
    final items = [
      _i('x', 'x', 3),
      _i('a', 'a', 0),
      _i('b', 'b', 2),
      _i('a', 'a-dup', 0),
    ];
    for (final placement in NewItemPlacement.values) {
      test('$placement: same saved keys, and own keys, both stable', () {
        List<_Item> run(List<_Item> xs, List<String> saved) =>
            reconcileOrder(
              xs,
              saved,
              (x) => x.key,
              newItems: placement,
              rankOf: placement == NewItemPlacement.byRank
                  ? (x) => x.rank
                  : null,
            );
        final once = run(items, ['b', 'gone', 'a']);
        expect(_ids(run(once, ['b', 'gone', 'a'])), _ids(once));
        final ownKeys = [
          for (final x in once)
            if (x.key != null) x.key!,
        ];
        expect(_ids(run(once, ownKeys)), _ids(once));
      });
    }
  });

    test('null-key slot is not sticky across save/load, by definition',
        () {
      final items = [_i(null, 'n'), _i('x', 'x'), _i('a', 'a')];
      final once = reconcileOrder(items, ['a'], (x) => x.key);
      expect(_ids(once), ['a', 'n', 'x']);
      // Saving the result can only name a,x; n is new again and
      // appends after them. Same-saved idempotence above still holds.
      final reloaded = reconcileOrder(once, ['a', 'x'], (x) => x.key);
      expect(_ids(reloaded), ['a', 'x', 'n']);
      expect(
        _ids(reconcileOrder(once, ['a'], (x) => x.key)),
        _ids(once),
      );
    });

  group('P6 inputs never mutated', () {
    test('items/saved unchanged, result new list of identical elements', () {
      final a = _i('a', 'a');
      final b = _i('b', 'b');
      final items = [a, b];
      final saved = ['b', 'a'];
      final out = reconcileOrder(items, saved, (x) => x.key);
      expect(_ids(items), ['a', 'b']);
      expect(saved, ['b', 'a']);
      expect(identical(out, items), isFalse);
      expect(identical(out[0], b), isTrue);
      expect(identical(out[1], a), isTrue);
      out.clear();
      expect(items, hasLength(2));
    });

    test('const/unmodifiable inputs do not throw', () {
      final out = reconcileOrder(
        List<_Item>.unmodifiable(_items(['a', 'b'])),
        List<String>.unmodifiable(['b']),
        (x) => x.key,
      );
      expect(_ids(out), ['b', 'a']);
    });
  });

  group('P7 deterministic ties, keyOf exactly once', () {
    test('2000 rank-tied new items keep arrival order', () {
      final items = [
        _i('saved', 'saved', 0),
        for (var i = 0; i < 2000; i++) _i('k$i', 'k$i', 1),
      ];
      final out = reconcileOrder(
        items,
        ['saved'],
        (x) => x.key,
        newItems: NewItemPlacement.byRank,
        rankOf: (x) => x.rank,
      );
      expect(_ids(out), _ids(items));
    });

    test('keyOf once per item including duplicates; '
        'placementOf once per new item; rankOf once per survivor', () {
      var keyCalls = 0;
      var placementCalls = 0;
      var rankCalls = 0;
      final items = [
        _i('a', 'a', 0),
        _i('a', 'a-dup', 0),
        _i('b', 'b', 1),
        _i(null, 'n', 2),
      ];
      reconcileOrder(
        items,
        ['a'],
        (x) {
          keyCalls++;
          return x.key;
        },
        rankOf: (x) {
          rankCalls++;
          return x.rank;
        },
        placementOf: (x) {
          placementCalls++;
          return NewItemPlacement.byRank;
        },
      );
      expect(keyCalls, items.length);
      expect(placementCalls, 2); // b and the null-key item
      expect(rankCalls, 3); // survivors a, b, n — not the duplicate
    });

    test('repeated calls return identical order', () {
      final items = _items(['c', 'a', 'b', 'a']);
      final first = _ids(reconcileOrder(items, ['b'], (x) => x.key));
      for (var i = 0; i < 20; i++) {
        expect(_ids(reconcileOrder(items, ['b'], (x) => x.key)), first);
      }
    });
  });

  group('P8 misuse is loud', () {
    test('byRank without rankOf throws', () {
      expect(
        () => reconcileOrder(
          _items(['a']),
          [],
          (x) => x.key,
          newItems: NewItemPlacement.byRank,
        ),
        throwsArgumentError,
      );
    });

    test('rankOf for append/prepend/omit without placementOf throws', () {
      for (final placement in [
        NewItemPlacement.append,
        NewItemPlacement.prepend,
        NewItemPlacement.omit,
      ]) {
        expect(
          () => reconcileOrder(
            _items(['a']),
            [],
            (x) => x.key,
            newItems: placement,
            rankOf: (x) => x.rank,
          ),
          throwsArgumentError,
        );
      }
    });

    test('placementOf resolving to byRank without rankOf throws', () {
      expect(
        () => reconcileOrder(
          _items(['a', 'b']),
          ['a'],
          (x) => x.key,
          placementOf: (_) => NewItemPlacement.byRank,
        ),
        throwsArgumentError,
      );
    });
  });

  group('R65 review repair regressions', () {
    test('byRank: ==-equal items, distinct identity, keep own ranks',
        () {
      final saved = _Eq('s', 'x-1', 0);
      final big = _Eq('a', 'x-2', 10);
      final small = _Eq('b', 'y-1', 1);
      // Fixture sanity: equal by ==, distinct by identity/key/rank.
      expect(saved == big, isTrue);
      expect(identical(saved, big), isFalse);
      final out = reconcileOrder(
        [saved, big, small],
        ['s'],
        (x) => x.key,
        newItems: NewItemPlacement.byRank,
        rankOf: (x) => x.rank,
      );
      expect([for (final x in out) x.id], ['x-1', 'y-1', 'x-2']);
      expect(identical(out[0], saved), isTrue);
      expect(identical(out[1], small), isTrue);
      expect(identical(out[2], big), isTrue);
    });

    test('saved item that is itself null (nullable T) is not dropped',
        () {
      final out = reconcileOrder<String?, String>(
        [null, 'b'],
        ['a', 'b'],
        (x) => x ?? 'a',
      );
      expect(out, [null, 'b']);
      expect(out, hasLength(2));
      // Position follows saved order, not arrival: reversed saved
      // keys put the null item last.
      expect(
        reconcileOrder<String?, String>(
          [null, 'b'],
          ['b', 'a'],
          (x) => x ?? 'a',
        ),
        ['b', null],
      );
    });

    test('byRank insertion never enters the prepend block', () {
      List<String> run(List<_Item> items) => _ids(reconcileOrder(
            items,
            ['s'],
            (x) => x.key,
            rankOf: (x) => x.rank,
            placementOf: (x) => x.key!.startsWith('pre')
                ? NewItemPlacement.prepend
                : NewItemPlacement.byRank,
          ));
      // No predecessor in the saved block: the new item lands on the
      // prepend/saved boundary, not at the front, even though the
      // prepend item outranks it.
      expect(
        run([_i('pre', 'pre', 100), _i('s', 's', 10), _i('n', 'n', 5)]),
        ['pre', 'n', 's'],
      );
      // A lower-ranked prepend item is not a predecessor either: the
      // whole prepend block stays intact ahead of the insertion.
      expect(
        run([
          _i('pre-low', 'pre-low', 0),
          _i('pre-high', 'pre-high', 100),
          _i('s', 's', 10),
          _i('n', 'n', 5),
        ]),
        ['pre-low', 'pre-high', 'n', 's'],
      );
    });
  });

  group('property: random universes, all placements', () {
    for (final seed in [42, 7, 2026]) {
      test('seed $seed invariants hold', () {
        final random = Random(seed);
        for (var trial = 0; trial < 60; trial++) {
          // Small universe: collisions, stale keys, duplicates and
          // null keys are frequent, not edge cases.
          final items = [
            for (var i = 0; i < 30; i++)
              _i(
                random.nextInt(6) == 0
                    ? null
                    : 'k${random.nextInt(12)}',
                'item$i',
                random.nextInt(5),
              ),
          ];
          final saved = [
            for (var i = 0; i < 15; i++) 'k${random.nextInt(14)}',
          ];
          // Spec oracle for the saved block: saved keys, first
          // occurrence, that still have an item.
          final itemKeys = {for (final x in items) x.key};
          final seenSaved = <String>{};
          final expectedSaved = [
            for (final k in saved)
              if (seenSaved.add(k) && itemKeys.contains(k)) k,
          ];
          final uniqueItemKeys = {
            for (final x in items)
              if (x.key != null) x.key!,
          };
          final nullCount = items.where((x) => x.key == null).length;

          for (final placement in NewItemPlacement.values) {
            List<_Item> run(List<_Item> xs, List<String> keys) =>
                reconcileOrder(
                  xs,
                  keys,
                  (x) => x.key,
                  newItems: placement,
                  rankOf: placement == NewItemPlacement.byRank
                      ? (x) => x.rank
                      : null,
                );
            final out = run(items, saved);
            final reason = 'seed $seed trial $trial $placement';
            // P1: saved subsequence exact.
            expect(
              [for (final x in out) if (expectedSaved.contains(x.key)) x.key],
              expectedSaved,
              reason: reason,
            );
            // P2: membership exact.
            if (placement == NewItemPlacement.omit) {
              expect(
                [for (final x in out) x.key],
                expectedSaved,
                reason: reason,
              );
            } else {
              expect(
                {for (final x in out) if (x.key != null) x.key!},
                uniqueItemKeys,
                reason: reason,
              );
              expect(
                out.where((x) => x.key == null).length,
                nullCount,
                reason: reason,
              );
              // No duplicate non-null key survives.
              final outKeys = [
                for (final x in out)
                  if (x.key != null) x.key!,
              ];
              expect(outKeys.toSet().length, outKeys.length, reason: reason);
            }
            // P3: append/prepend new items keep arrival order and
            // sit wholly after/before the saved block.
            if (placement == NewItemPlacement.append ||
                placement == NewItemPlacement.prepend) {
              final savedIds = {
                for (final x in out)
                  if (expectedSaved.contains(x.key)) x.id,
              };
              final newOut = [
                for (final x in out)
                  if (!savedIds.contains(x.id)) x.id,
              ];
              // Arrival order of first occurrences that are new.
              final seenArrival = <String>{};
              final newArrival = <String>[];
              for (final x in items) {
                if (x.key != null && !seenArrival.add(x.key!)) continue;
                if (x.key != null && expectedSaved.contains(x.key)) {
                  continue;
                }
                newArrival.add(x.id);
              }
              expect(newOut, newArrival, reason: reason);
              final savedPositions = [
                for (var i = 0; i < out.length; i++)
                  if (savedIds.contains(out[i].id)) i,
              ];
              final newPositions = [
                for (var i = 0; i < out.length; i++)
                  if (!savedIds.contains(out[i].id)) i,
              ];
              if (savedPositions.isNotEmpty && newPositions.isNotEmpty) {
                if (placement == NewItemPlacement.append) {
                  expect(
                    newPositions.first,
                    greaterThan(savedPositions.last),
                    reason: reason,
                  );
                } else {
                  expect(
                    newPositions.last,
                    lessThan(savedPositions.first),
                    reason: reason,
                  );
                }
              }
            }
            // P5: same saved keys always; own keys when every key
            // is non-null (a null key cannot be saved).
            expect(_ids(run(out, saved)), _ids(out), reason: reason);
            if (nullCount == 0) {
              expect(
                _ids(run(out, [
                  for (final x in out)
                    if (x.key != null) x.key!,
                ])),
                _ids(out),
                reason: reason,
              );
            }
          }
        }
      });
    }
  });
}
