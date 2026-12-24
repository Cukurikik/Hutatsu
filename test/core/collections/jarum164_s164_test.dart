import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/collections/keyset_cursor.dart';

/// Jarum164: keysetNextState must not claim progress it cannot prove.
/// A full page whose last cursor does not move strictly after the
/// previous cursor (server ignored the filter / repeated page) used
/// to advance with hasMore true, so the drain refetched the same
/// page forever. An invalid pageSize buried history behind a wrong
/// hasMore false on an empty page. Both fail closed like a malformed
/// last row: keep the previous state, hasMore stays true.
void main() {
  Map<String, dynamic> row(int u, String h) => {
    'updated_at': u,
    'source_id': 's',
    'show_id': h,
  };
  const previous = HistoryCursor(updated: 10, sourceId: 's', showId: 'p');

  test('full page ending at the previous cursor does not advance', () {
    final next = keysetNextState(
      rows: [row(11, 'a'), row(10, 'p')],
      pageSize: 2,
      updatedColumn: 'updated_at',
      previous: previous,
    );
    expect(next.advance, isFalse);
    expect(next.cursor, previous);
    expect(next.hasMore, isTrue);
  });

  test('full page ending before the previous cursor does not advance', () {
    final next = keysetNextState(
      rows: [row(12, 'a'), row(11, 'b')],
      pageSize: 2,
      updatedColumn: 'updated_at',
      previous: previous,
    );
    expect(next.advance, isFalse);
    expect(next.cursor, previous);
    expect(next.hasMore, isTrue);
  });

  test('invalid pageSize never settles or advances state', () {
    for (final pageSize in [0, -1]) {
      final empty = keysetNextState(
        rows: const [],
        pageSize: pageSize,
        updatedColumn: 'updated_at',
        previous: previous,
      );
      expect(empty.advance, isFalse, reason: 'pageSize $pageSize empty');
      expect(empty.cursor, previous);
      expect(empty.hasMore, isTrue);
      final some = keysetNextState(
        rows: [row(9, 'a')],
        pageSize: pageSize,
        updatedColumn: 'updated_at',
        previous: previous,
      );
      expect(some.advance, isFalse, reason: 'pageSize $pageSize rows');
      expect(some.cursor, previous);
      expect(some.hasMore, isTrue);
    }
  });

  test('valid moving full page still advances exactly as before', () {
    final next = keysetNextState(
      rows: [row(9, 'a'), row(8, 'b')],
      pageSize: 2,
      updatedColumn: 'updated_at',
      previous: previous,
    );
    expect(next.advance, isTrue);
    expect(next.hasMore, isTrue);
    expect(
      next.cursor,
      const HistoryCursor(updated: 8, sourceId: 's', showId: 'b'),
    );
  });
}
