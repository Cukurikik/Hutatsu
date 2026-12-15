import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/collections/keyset_cursor.dart';

/// Ronde 64 keyset pagination, pure layer: PostgREST filter encoding,
/// tuple order, persisted-state decoding, and the mutation property.
/// The store+fake layer lives in keyset_pagination_test.dart and the
/// wire layer (real URL capture, incl. the novel double-`or`) in
/// keyset_remote_vps_test.dart. A fake proves tuple semantics; only
/// the golden strings here prove what PostgREST will be asked to
/// parse, and only a live PostgREST could prove its parsing — that
/// last step stays a stated caveat until a sync server is configured.
void main() {
  group('quotePostgrestValue (T25-T28)', () {
    test('always double-quotes, even a plain id', () {
      expect(quotePostgrestValue('src'), '"src"');
      expect(quotePostgrestValue(''), '""');
    });

    test('reserved logical-filter characters stay inside the quotes', () {
      for (final id in ['a,b', 'a(b)', 'a.b', 'a:b', 'a)b(c', ',,,', '(((']) {
        expect(quotePostgrestValue(id), '"$id"', reason: id);
      }
    });

    test('quote and backslash are backslash-escaped, backslash first', () {
      expect(quotePostgrestValue('a"b'), r'"a\"b"');
      expect(quotePostgrestValue(r'a\b'), r'"a\\b"');
      expect(quotePostgrestValue(r'a\"b'), r'"a\\\"b"');
      expect(quotePostgrestValue('"'), r'"\""');
      expect(quotePostgrestValue(r'\'), r'"\\"');
    });

    test('spaces, URL punctuation, whitespace and unicode pass through', () {
      for (final id in [
        ' lead',
        'trail ',
        'a b',
        'a%b&c=d+e#f?g/h',
        'a\tb',
        'a\nb',
        'caf\u00e9-\u{1f600}',
        'https://x.test/watch?v=1,2',
      ]) {
        expect(quotePostgrestValue(id), '"$id"', reason: id);
      }
    });

    test('filter-lookalike ids cannot break out of the value', () {
      expect(
        quotePostgrestValue('x,updated_at.gt.0'),
        '"x,updated_at.gt.0"',
      );
      expect(quotePostgrestValue('"),or=('), r'"\"),or=("');
      expect(quotePostgrestValue('a.eq.b'), '"a.eq.b"');
    });

    test('a very long id is quoted whole', () {
      final id = 'x' * 600;
      expect(quotePostgrestValue(id), '"$id"');
    });
  });

  group('historyCursorOrFilter golden (T29)', () {
    test('watch column, plain ids', () {
      expect(
        historyCursorOrFilter(
          'updated_at',
          const HistoryCursor(updated: 123, sourceId: 'src', showId: 'show1'),
        ),
        'updated_at.lt.123,'
        'and(updated_at.eq.123,source_id.gt."src"),'
        'and(updated_at.eq.123,source_id.eq."src",show_id.gt."show1")',
      );
    });

    test('reading column, u=0 legacy tail, special ids both sides', () {
      expect(
        historyCursorOrFilter(
          'updated_ms',
          const HistoryCursor(updated: 0, sourceId: 'a,b', showId: 'c"d'),
        ),
        r'updated_ms.lt.0,'
        r'and(updated_ms.eq.0,source_id.gt."a,b"),'
        r'and(updated_ms.eq.0,source_id.eq."a,b",show_id.gt."c\"d")',
      );
    });

    test('negative updated interpolates as a plain integer', () {
      expect(
        historyCursorOrFilter(
          'updated_at',
          const HistoryCursor(updated: -5, sourceId: 's', showId: 'h'),
        ),
        startsWith('updated_at.lt.-5,and(updated_at.eq.-5,'),
      );
    });
  });

  group('ascTupleOrFilter golden (listFor / notify)', () {
    test('two columns: source/show seed enumeration', () {
      expect(
        ascTupleOrFilter(const ['source_id', 'show_id'], const ['a,b', 'h']),
        'source_id.gt."a,b",and(source_id.eq."a,b",show_id.gt."h")',
      );
    });

    test('two columns: subscriptions profile/id, empty profile', () {
      expect(
        ascTupleOrFilter(const ['profile_id', 'id'], const ['', 'x|y:z']),
        'profile_id.gt."",and(profile_id.eq."",id.gt."x|y:z")',
      );
    });

    test('one column: notifications id', () {
      expect(ascTupleOrFilter(const ['id'], const ['n,1']), 'id.gt."n,1"');
    });
  });

  group('HistoryCursor order (T15-T19 semantics)', () {
    HistoryCursor c(int u, String s, String h) =>
        HistoryCursor(updated: u, sourceId: s, showId: h);

    test('updated DESC decides first', () {
      expect(c(200, 'a', 'a').isAfter(c(100, 'z', 'z')), isFalse);
      expect(c(100, 'z', 'z').isAfter(c(200, 'a', 'a')), isTrue);
    });

    test('equal updated: source ASC, then show ASC, strictly', () {
      final cursor = c(100, 'm', 'm');
      expect(c(100, 'n', 'a').isAfter(cursor), isTrue);
      expect(c(100, 'l', 'z').isAfter(cursor), isFalse);
      expect(c(100, 'm', 'n').isAfter(cursor), isTrue);
      expect(c(100, 'm', 'l').isAfter(cursor), isFalse);
      expect(cursor.isAfter(cursor), isFalse); // never repeats itself
    });

    test('source and show are not interchangeable', () {
      // Asymmetric ids: swapping the components would flip both.
      expect(c(7, 'b', 'a').isAfter(c(7, 'a', 'z')), isTrue);
      expect(c(7, 'a', 'z').isAfter(c(7, 'b', 'a')), isFalse);
    });

    test('updated=0 legacy rows order among themselves by id', () {
      expect(c(0, 'a', 'b').isAfter(c(0, 'a', 'a')), isTrue);
      expect(c(0, 'a', 'a').isAfter(c(1, 'z', 'z')), isTrue);
    });

    test('equality and hashCode are by tuple value', () {
      expect(c(1, 'a', 'b'), c(1, 'a', 'b'));
      expect(c(1, 'a', 'b').hashCode, c(1, 'a', 'b').hashCode);
      expect(c(1, 'a', 'b') == c(1, 'b', 'a'), isFalse);
    });
  });

  group('historyCursorFromRow / ascTupleFromRow (T24)', () {
    test('well-formed rows, incl. empty ids and integral doubles', () {
      expect(
        historyCursorFromRow(
          {'updated_at': 42, 'source_id': '', 'show_id': 'h'},
          'updated_at',
        ),
        const HistoryCursor(updated: 42, sourceId: '', showId: 'h'),
      );
      expect(
        historyCursorFromRow(
          {'updated_ms': 42.0, 'source_id': 's', 'show_id': 'h'},
          'updated_ms',
        )?.updated,
        42,
      );
    });

    test('malformed rows name no cursor instead of inventing one', () {
      for (final row in <Map<String, dynamic>>[
        {'source_id': 's', 'show_id': 'h'}, // updated missing
        {'updated_at': null, 'source_id': 's', 'show_id': 'h'},
        {'updated_at': 'soon', 'source_id': 's', 'show_id': 'h'},
        {'updated_at': 1.5, 'source_id': 's', 'show_id': 'h'},
        {'updated_at': true, 'source_id': 's', 'show_id': 'h'},
        {'updated_at': 1, 'source_id': null, 'show_id': 'h'},
        {'updated_at': 1, 'source_id': 's', 'show_id': 9},
        {'updated_at': 1, 'show_id': 'h'},
      ]) {
        expect(historyCursorFromRow(row, 'updated_at'), isNull, reason: '$row');
      }
    });

    test('asc tuple requires every component to be a string', () {
      expect(
        ascTupleFromRow(
          {'profile_id': '', 'id': 'x'},
          const ['profile_id', 'id'],
        ),
        ['', 'x'],
      );
      expect(ascTupleFromRow({'id': 'x'}, const ['profile_id', 'id']), isNull);
      expect(ascTupleFromRow({'id': 3}, const ['id']), isNull);
    });

    test('sameAscTuple is element-wise, not joined-string', () {
      expect(sameAscTuple(const ['ab', 'c'], const ['a', 'bc']), isFalse);
      expect(sameAscTuple(const ['a', 'bc'], const ['a', 'bc']), isTrue);
      expect(sameAscTuple(null, const ['a']), isFalse);
    });
  });

  group('page state encode/decode (T20-T22, T31-T33)', () {
    const scope = 'watch_history_page:user1';

    test('round-trips cursor and hasMore, writes no offset', () {
      final encoded = encodeKeysetPageState(
        scope: scope,
        cursor: const HistoryCursor(updated: 9, sourceId: 'a,b', showId: 'h'),
        hasMore: true,
      );
      expect(encoded.containsKey('offset'), isFalse);
      // Downgrade: a pre-ronde-64 build reads offset ?? 0 and
      // refetches from the top instead of jumping.
      expect(encoded['offset'] as int? ?? 0, 0);
      final decoded = decodeKeysetPageState(encoded, scope: scope);
      expect(decoded.valid, isTrue);
      expect(decoded.hasMore, isTrue);
      expect(
        decoded.cursor,
        const HistoryCursor(updated: 9, sourceId: 'a,b', showId: 'h'),
      );
    });

    test('null cursor and hasMore=false round-trip (exhausted scope)', () {
      final decoded = decodeKeysetPageState(
        encodeKeysetPageState(scope: scope, cursor: null, hasMore: false),
        scope: scope,
      );
      expect(decoded.valid, isTrue);
      expect(decoded.cursor, isNull);
      expect(decoded.hasMore, isFalse);
    });

    test('missing state is a fresh scope, not corruption', () {
      final decoded = decodeKeysetPageState(null, scope: scope);
      expect(decoded.valid, isTrue);
      expect(decoded.cursor, isNull);
      expect(decoded.hasMore, isTrue);
    });

    test('legacy offset state is ignored and starts from the top', () {
      for (final legacy in [
        {'offset': 400, 'hasMore': true},
        {'offset': 0, 'hasMore': false}, // must not bury the history
        {'offset': 200},
      ]) {
        final decoded = decodeKeysetPageState(legacy, scope: scope);
        expect(decoded.valid, isFalse, reason: '$legacy');
        expect(decoded.cursor, isNull);
        expect(decoded.hasMore, isTrue);
      }
    });

    test('corrupt shapes reset honestly (no crash, no buried history)', () {
      final corrupt = <Object?>[
        'junk',
        42,
        ['v', 2],
        <String, dynamic>{},
        {'v': 0, 'scope': scope, 'cursor': null, 'hasMore': false},
        {'v': 3, 'scope': scope, 'cursor': null, 'hasMore': false},
        {'v': '2', 'scope': scope, 'cursor': null, 'hasMore': false},
        {'v': 2, 'scope': scope, 'cursor': null, 'hasMore': 'yes'},
        {'v': 2, 'scope': scope, 'cursor': 'x', 'hasMore': true},
        {
          'v': 2,
          'scope': scope,
          'cursor': {'u': 5},
          'hasMore': true,
        },
        {
          'v': 2,
          'scope': scope,
          'cursor': {'u': 5, 's': 'a'},
          'hasMore': true,
        },
        {
          'v': 2,
          'scope': scope,
          'cursor': {'u': '5', 's': 'a', 'h': 'b'},
          'hasMore': true,
        },
        {
          'v': 2,
          'scope': scope,
          'cursor': {'u': 5.5, 's': 'a', 'h': 'b'},
          'hasMore': true,
        },
        {
          'v': 2,
          'scope': scope,
          'cursor': {'u': true, 's': 'a', 'h': 'b'},
          'hasMore': true,
        },
        {
          'v': 2,
          'scope': scope,
          'cursor': {'u': 5, 's': null, 'h': 'b'},
          'hasMore': true,
        },
        {
          'v': 2,
          'scope': scope,
          'cursor': {'u': 5, 's': 'a', 'h': 7},
          'hasMore': false,
        },
      ];
      for (final raw in corrupt) {
        final decoded = decodeKeysetPageState(raw, scope: scope);
        expect(decoded.valid, isFalse, reason: '$raw');
        expect(decoded.cursor, isNull, reason: '$raw');
        expect(decoded.hasMore, isTrue, reason: '$raw');
      }
    });

    test('a state copied from another scope is foreign and resets', () {
      final foreign = encodeKeysetPageState(
        scope: 'p:kid::watch_history_page:user1',
        cursor: const HistoryCursor(updated: 5, sourceId: 'a', showId: 'b'),
        hasMore: false,
      );
      final decoded = decodeKeysetPageState(foreign, scope: scope);
      expect(decoded.valid, isFalse);
      expect(decoded.cursor, isNull);
      expect(decoded.hasMore, isTrue);
    });

    test('integral-double u and empty ids are accepted as written', () {
      // Hive/JSON may widen the int; '' is a legal id. Rejecting
      // either would reset paging to the top on every loadMore.
      final decoded = decodeKeysetPageState(
        {
          'v': 2,
          'scope': scope,
          'cursor': {'u': 5.0, 's': '', 'h': ''},
          'hasMore': true,
        },
        scope: scope,
      );
      expect(decoded.valid, isTrue);
      expect(
        decoded.cursor,
        const HistoryCursor(updated: 5, sourceId: '', showId: ''),
      );
    });

    test('cursor ids with NUL or lone surrogates reset (LOW-3)', () {
      // Postgres text cannot contain NUL and a lone surrogate cannot
      // come from a real row, so either in stored state is corruption:
      // retrying such a cursor would fail the query forever instead
      // of resetting honestly to the top.
      for (final bad in [
        'a\u0000b',
        '\u0000',
        'a\uD800b',
        'a\uDC00b',
        '\uD800',
        'a\uD800\uD800b',
      ]) {
        for (final cursor in [
          {'u': 5, 's': bad, 'h': 'b'},
          {'u': 5, 's': 'a', 'h': bad},
        ]) {
          final decoded = decodeKeysetPageState(
            {'v': 2, 'scope': scope, 'cursor': cursor, 'hasMore': false},
            scope: scope,
          );
          expect(decoded.valid, isFalse, reason: '$cursor');
          expect(decoded.cursor, isNull, reason: '$cursor');
          expect(decoded.hasMore, isTrue, reason: '$cursor');
        }
      }
      // A paired surrogate (an emoji id) is a real row's id: accepted.
      final decoded = decodeKeysetPageState(
        {
          'v': 2,
          'scope': scope,
          'cursor': {'u': 5, 's': '\uD83D\uDE00', 'h': 'a\uD83D\uDE00b'},
          'hasMore': true,
        },
        scope: scope,
      );
      expect(decoded.valid, isTrue);
      expect(decoded.cursor?.sourceId, '\uD83D\uDE00');
    });

  });

  group('keysetNextState (T2, T24)', () {
    Map<String, dynamic> row(int u, String h) => {
      'updated_at': u,
      'source_id': 's',
      'show_id': h,
    };
    const previous = HistoryCursor(updated: 10, sourceId: 's', showId: 'p');

    test('empty page keeps the cursor and ends paging', () {
      final next = keysetNextState(
        rows: const [],
        pageSize: 2,
        updatedColumn: 'updated_at',
        previous: previous,
      );
      expect(next.cursor, previous);
      expect(next.hasMore, isFalse);
      expect(next.advance, isTrue);
    });

    test('full page advances to its last row, hasMore stays true', () {
      final next = keysetNextState(
        rows: [row(9, 'a'), row(8, 'b')],
        pageSize: 2,
        updatedColumn: 'updated_at',
        previous: previous,
      );
      expect(
        next.cursor,
        const HistoryCursor(updated: 8, sourceId: 's', showId: 'b'),
      );
      expect(next.hasMore, isTrue);
      expect(next.advance, isTrue);
    });

    test('short page ends paging at its last row', () {
      final next = keysetNextState(
        rows: [row(9, 'a')],
        pageSize: 2,
        updatedColumn: 'updated_at',
        previous: previous,
      );
      expect(next.hasMore, isFalse);
      expect(next.cursor?.showId, 'a');
    });

    test('full page with a malformed last row does not advance', () {
      final next = keysetNextState(
        rows: [
          row(9, 'a'),
          {'updated_at': null, 'source_id': 's', 'show_id': 'b'},
        ],
        pageSize: 2,
        updatedColumn: 'updated_at',
        previous: previous,
      );
      expect(next.advance, isFalse);
      expect(next.cursor, previous);
      expect(next.hasMore, isTrue);
    });

    test('short page with a malformed last row still settles', () {
      final next = keysetNextState(
        rows: [
          {'updated_at': null, 'source_id': 's', 'show_id': 'b'},
        ],
        pageSize: 2,
        updatedColumn: 'updated_at',
        previous: previous,
      );
      expect(next.advance, isTrue);
      expect(next.cursor, previous);
      expect(next.hasMore, isFalse);
    });
  });

  group('KeysetPageEpochs (MEDIUM-1)', () {
    test('bump invalidates earlier captures for that scope only', () {
      final epochs = KeysetPageEpochs();
      final a = epochs.capture('a');
      final b = epochs.capture('b');
      expect(epochs.isCurrent(a), isTrue);
      final claim = epochs.bump('a');
      expect(epochs.isCurrent(a), isFalse);
      expect(epochs.isCurrent(claim), isTrue);
      expect(epochs.isCurrent(b), isTrue); // other scope untouched
      // The pull write-time bump invalidates captures from the claim
      // era too (a loadMore that started during the pull).
      epochs.bump('a');
      expect(epochs.isCurrent(claim), isFalse);
      expect(epochs.isCurrent(b), isTrue);
    });

    test('bumpAll invalidates every scope', () {
      final epochs = KeysetPageEpochs();
      final a = epochs.capture('a');
      final claim = epochs.bump('b');
      epochs.bumpAll();
      expect(epochs.isCurrent(a), isFalse);
      expect(epochs.isCurrent(claim), isFalse);
      expect(epochs.isCurrent(epochs.capture('a')), isTrue);
    });
  });

  group('seeded mutation property (T14)', () {
    // The simulated server pages with the PRODUCTION predicate; the
    // expectation (stable rows delivered exactly once, cursor
    // monotonic, session terminates) is computed from the mutation
    // log alone, so a wrong tuple direction cannot pass by agreeing
    // with itself.
    for (final seed in [42, 7, 2026]) {
      test('seed $seed: stable rows exactly once under mutation', () {
        final rng = Random(seed);
        const pageSize = 7;
        // Heavy timestamp ties: updated from a tiny set.
        var rows = <HistoryCursor>[
          for (var i = 0; i < 120; i++)
            HistoryCursor(
              updated: rng.nextInt(5),
              sourceId: 'src${i % 3}',
              showId: 'show$i',
            ),
        ];
        final stable = rows.map((r) => r.showId).toSet();
        final delivered = <String>[];
        HistoryCursor? cursor;
        var inserted = 0;
        var pages = 0;
        while (true) {
          pages++;
          expect(pages, lessThan(60), reason: 'seed $seed must terminate');
          final sorted = [...rows]..sort();
          final page = sorted
              .where((r) => cursor == null || r.isAfter(cursor))
              .take(pageSize)
              .toList();
          if (page.isEmpty) break;
          delivered.addAll(page.map((r) => r.showId));
          final next = page.last;
          if (cursor != null) {
            expect(
              next.isAfter(cursor),
              isTrue,
              reason: 'seed $seed cursor must move strictly forward',
            );
          }
          cursor = next;
          if (page.length < pageSize) break;
          // 0-6 mutations between pages: insert / delete / update.
          for (var m = 0, n = rng.nextInt(7); m < n; m++) {
            switch (rng.nextInt(3)) {
              case 0:
                rows.add(
                  HistoryCursor(
                    updated: rng.nextInt(8),
                    sourceId: 'src${rng.nextInt(3)}',
                    showId: 'ins${inserted++}',
                  ),
                );
              case 1:
                if (rows.isNotEmpty) {
                  final victim = rows.removeAt(rng.nextInt(rows.length));
                  stable.remove(victim.showId);
                }
              case 2:
                if (rows.isNotEmpty) {
                  final i = rng.nextInt(rows.length);
                  stable.remove(rows[i].showId);
                  rows[i] = HistoryCursor(
                    updated: rng.nextInt(8),
                    sourceId: rows[i].sourceId,
                    showId: rows[i].showId,
                  );
                }
            }
          }
        }
        for (final id in stable) {
          expect(
            delivered.where((d) => d == id),
            hasLength(1),
            reason: 'seed $seed stable row $id delivered exactly once',
          );
        }
      });
    }
  });
}
