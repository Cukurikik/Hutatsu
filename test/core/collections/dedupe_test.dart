import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/collections/dedupe.dart';

// Fixture: key, element identity and score vary independently — a
// fixture deriving one from another would hide exactly the policy
// bugs (position vs value, keep first/last/best) this helper exists
// to pin down.
typedef _Item = ({String? key, String id, int score});
typedef _Row = ({String? key, String id, String? cover, int? score});

_Item _i(String? key, String id, [int score = 0]) =>
    (key: key, id: id, score: score);
List<String> _ids(List<_Item> xs) => [for (final x in xs) x.id];

void main() {
  group('dedupeBy keep first (default)', () {
    test('interleaved duplicates keep first value and position', () {
      final out = dedupeBy(
        [_i('a', 'a1'), _i('b', 'b1'), _i('a', 'a2'), _i('c', 'c1'), _i('b', 'b2')],
        (x) => x.key,
      );
      expect(_ids(out), ['a1', 'b1', 'c1']);
    });

    test('no duplicates and all-same-key are exact', () {
      expect(_ids(dedupeBy([_i('a', 'a1'), _i('b', 'b1')], (x) => x.key)),
          ['a1', 'b1']);
      expect(
          _ids(dedupeBy([_i('a', 'a1'), _i('a', 'a2'), _i('a', 'a3')],
              (x) => x.key)),
          ['a1']);
    });

    test('empty and single return a new list', () {
      final empty = <_Item>[];
      final outEmpty = dedupeBy(empty, (x) => x.key);
      expect(outEmpty, isEmpty);
      expect(identical(outEmpty, empty), isFalse);
      final single = [_i('a', 'a1')];
      final outSingle = dedupeBy(single, (x) => x.key);
      expect(_ids(outSingle), ['a1']);
      expect(identical(outSingle, single), isFalse);
    });

    test('large n keeps first-occurrence key order', () {
      final input = [
        for (var i = 0; i < 1000; i++) _i('k${i % 37}', 'id$i'),
      ];
      final out = dedupeBy(input, (x) => x.key);
      expect(out.length, 37);
      // Oracle: first occurrence of each key, in encounter order.
      final seen = <String>{};
      final expected = <String>[];
      for (final x in input) {
        if (seen.add(x.key!)) expected.add(x.id);
      }
      expect(_ids(out), expected);
    });

    test('idempotent', () {
      final input = [
        for (var i = 0; i < 1000; i++) _i('k${i % 37}', 'id$i'),
      ];
      final once = dedupeBy(input, (x) => x.key);
      expect(_ids(dedupeBy(once, (x) => x.key)), _ids(once));
    });

    test('structural keys dedupe, case differs is a different key', () {
      final records = dedupeBy(
        [_i('a', 'a1'), _i('a', 'a2')],
        (x) => (x.key, 1),
      );
      expect(_ids(records), ['a1']);
      final cased = dedupeBy([_i('A', 'a1'), _i('a', 'a2')], (x) => x.key);
      expect(_ids(cased), ['a1', 'a2'],
          reason: 'normalisation is the caller decision, in keyOf');
    });
  });

  group('dedupeBy keep last / best: value moves, position does not', () {
    // a's winner is never at a's last position for best, and b's last
    // scores lower than b's first: best != first and best != last.
    final input = [
      _i('a', 'a1', 1),
      _i('b', 'b1', 7),
      _i('a', 'a2', 9),
      _i('c', 'c1', 0),
      _i('a', 'a3', 5),
      _i('b', 'b2', 3),
    ];

    test('keep last takes last value at first position', () {
      final out = dedupeBy(input, (x) => x.key, keep: DedupeKeep.last);
      expect(_ids(out), ['a3', 'b2', 'c1']);
    });

    test('keep best takes highest score at first position', () {
      final out = dedupeBy(input, (x) => x.key,
          keep: DedupeKeep.best, scoreOf: (x) => x.score);
      expect(_ids(out), ['a2', 'b1', 'c1']);
    });

    test('best tie goes to the earliest maximum', () {
      final out = dedupeBy(
        [_i('a', 'a1', 9), _i('a', 'a2', 1), _i('a', 'a3', 9)],
        (x) => x.key,
        keep: DedupeKeep.best,
        scoreOf: (x) => x.score,
      );
      expect(_ids(out), ['a1']);
    });

    test('negative and zero scores order normally', () {
      final out = dedupeBy(
        [_i('a', 'a1', -5), _i('a', 'a2', -1), _i('b', 'b1', -1), _i('b', 'b2', 0)],
        (x) => x.key,
        keep: DedupeKeep.best,
        scoreOf: (x) => x.score,
      );
      expect(_ids(out), ['a2', 'b2']);
    });

    test('best without scoreOf and scoreOf without best throw', () {
      expect(() => dedupeBy(input, (x) => x.key, keep: DedupeKeep.best),
          throwsArgumentError);
      expect(() => dedupeBy(input, (x) => x.key, scoreOf: (x) => x.score),
          throwsArgumentError);
      expect(
          () => dedupeBy(input, (x) => x.key,
              keep: DedupeKeep.last, scoreOf: (x) => x.score),
          throwsArgumentError);
    });

    test('keyOf and scoreOf run exactly once per element', () {
      var keys = 0;
      var scores = 0;
      dedupeBy(input, (x) {
        keys++;
        return x.key;
      }, keep: DedupeKeep.best, scoreOf: (x) {
        scores++;
        return x.score;
      });
      expect(keys, input.length);
      expect(scores, input.length);
    });
  });

  group('null keys are never deduped', () {
    final input = [_i(null, 'n1'), _i('a', 'a1'), _i(null, 'n2'), _i('a', 'a2')];

    test('both nulls survive at their positions for every keep', () {
      expect(_ids(dedupeBy(input, (x) => x.key)), ['n1', 'a1', 'n2']);
      expect(_ids(dedupeBy(input, (x) => x.key, keep: DedupeKeep.last)),
          ['n1', 'a2', 'n2']);
      expect(
          _ids(dedupeBy(input, (x) => x.key,
              keep: DedupeKeep.best, scoreOf: (x) => x.score)),
          ['n1', 'a1', 'n2']);
    });

    test('all null keys pass through untouched', () {
      final all = [_i(null, 'n1'), _i(null, 'n2'), _i(null, 'n3')];
      expect(_ids(dedupeBy(all, (x) => x.key)), ['n1', 'n2', 'n3']);
      expect(
          _ids(dedupeBy(all, (x) => x.key,
              keep: DedupeKeep.best, scoreOf: (x) => x.score)),
          ['n1', 'n2', 'n3']);
    });

    test('empty-string key collapses, unlike null', () {
      final out = dedupeBy(
        [_i('', 'e1'), _i(null, 'n1'), _i('', 'e2')],
        (x) => x.key,
      );
      expect(_ids(out), ['e1', 'n1']);
    });
  });

  group('copy semantics and cost', () {
    test('input is not mutated and elements are identical', () {
      final input = [_i('a', 'a1'), _i('b', 'b1'), _i('a', 'a2')];
      final out = dedupeBy(input, (x) => x.key, keep: DedupeKeep.last);
      expect(_ids(input), ['a1', 'b1', 'a2']);
      expect(identical(out[0], input[2]), isTrue);
      expect(identical(out[1], input[1]), isTrue);
      out.clear();
      expect(input.length, 3);
    });

    test('unmodifiable input is safe', () {
      final input = List<_Item>.unmodifiable([_i('a', 'a1'), _i('a', 'a2')]);
      expect(_ids(dedupeBy(input, (x) => x.key)), ['a1']);
      expect(
          _ids(mergeBy(input, (x) => x.key, (e, i) => i)), ['a2']);
    });

    test('keyOf throwing propagates and leaves input intact', () {
      final input = [_i('a', 'a1'), _i('b', 'b1')];
      expect(
        () => dedupeBy(input, (x) => throw StateError('boom')),
        throwsStateError,
      );
      expect(_ids(input), ['a1', 'b1']);
    });

    test('large n is correct with keyOf exactly n times', () {
      var keys = 0;
      final input = [
        for (var i = 0; i < 10000; i++) _i('k${i % 101}', 'id$i'),
      ];
      final out = dedupeBy(input, (x) {
        keys++;
        return x.key;
      });
      expect(out.length, 101);
      expect(keys, 10000);
    });
  });

  group('mergeBy folds duplicates in encounter order', () {
    test('field-filling combine loses no field', () {
      final rows = <_Row>[
        (key: 'a', id: 'a1', cover: 'c1', score: null),
        (key: 'b', id: 'b1', cover: null, score: 10),
        (key: 'a', id: 'a2', cover: null, score: 80),
      ];
      final out = mergeBy(rows, (r) => r.key, (e, i) => (
            key: e.key,
            id: e.id,
            cover: e.cover ?? i.cover,
            score: e.score ?? i.score,
          ));
      expect(out.length, 2);
      expect(out[0].cover, 'c1', reason: 'cover from the first row');
      expect(out[0].score, 80, reason: 'score from the duplicate');
      expect(out[1].id, 'b1');
    });

    test('left-fold: accumulated value meets each duplicate in order', () {
      final calls = <(String, String)>[];
      final out = mergeBy(
        [_i('a', 'a1'), _i('a', 'a2'), _i('a', 'a3')],
        (x) => x.key,
        (e, i) {
          calls.add((e.id, i.id));
          return _i(e.key, e.id + i.id);
        },
      );
      expect(_ids(out), ['a1a2a3']);
      expect(calls, [('a1', 'a2'), ('a1a2', 'a3')]);
    });

    test('combine order follows duplicate encounter across keys', () {
      final calls = <String>[];
      final out = mergeBy(
        [_i('a', 'a1'), _i('b', 'b1'), _i('b', 'b2'), _i('a', 'a2')],
        (x) => x.key,
        (e, i) {
          calls.add('${e.id}+${i.id}');
          return _i(e.key, '${e.id}${i.id}');
        },
      );
      expect(calls, ['b1+b2', 'a1+a2']);
      expect(_ids(out), ['a1a2', 'b1b2'],
          reason: 'positions are first-occurrence order');
    });

    test('no duplicates never calls combine, elements identical', () {
      var calls = 0;
      final input = [_i('a', 'a1'), _i('b', 'b1')];
      final out = mergeBy(input, (x) => x.key, (e, i) {
        calls++;
        return i;
      });
      expect(calls, 0);
      expect(identical(out[0], input[0]), isTrue);
      expect(mergeBy(<_Item>[], (x) => x.key, (e, i) => i), isEmpty);
    });

    test('null keys are never merged', () {
      var calls = 0;
      final out = mergeBy(
        [_i(null, 'n1'), _i('a', 'a1'), _i(null, 'n2'), _i('a', 'a2')],
        (x) => x.key,
        (e, i) {
          calls++;
          return _i(e.key, e.id + i.id);
        },
      );
      expect(calls, 1);
      expect(_ids(out), ['n1', 'a1a2', 'n2']);
    });

    test('combine throwing propagates and leaves input intact', () {
      final input = [_i('a', 'a1'), _i('a', 'a2')];
      expect(
        () => mergeBy(input, (x) => x.key,
            (e, i) => throw StateError('boom')),
        throwsStateError,
      );
      expect(_ids(input), ['a1', 'a2']);
    });
  });

  group('appendDeduped for pagination', () {
    test('filters against current and within additions', () {
      final fresh = appendDeduped(
        [_i('a', 'a1')],
        [_i('a', 'a2'), _i('b', 'b1'), _i('b', 'b2'), _i('c', 'c1')],
        (x) => x.key,
      );
      expect(_ids(fresh), ['b1', 'c1']);
    });

    test('current duplicates stay, null additions always fresh', () {
      final fresh = appendDeduped(
        [_i('a', 'a1'), _i('a', 'a2')],
        [_i(null, 'n1'), _i(null, 'n2'), _i('a', 'a3')],
        (x) => x.key,
      );
      expect(_ids(fresh), ['n1', 'n2']);
    });

    test('all-duplicate additions give empty fresh (end signal)', () {
      expect(
        appendDeduped([_i('a', 'a1')], [_i('a', 'a2')], (x) => x.key),
        isEmpty,
      );
    });
  });
}
