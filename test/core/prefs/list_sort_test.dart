import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/prefs/list_sort.dart';
import 'package:hutatsu/features/home/cubit/my_list_cubit.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

MyListEntry e(
  String title, {
  double? score,
  DateTime? updated,
  String? id,
  String source = 's',
  int? savedAtMs,
}) => MyListEntry(
      MediaItem(
        id: EntityId(id ?? title),
        title: title,
        url: WebUrl('/${id ?? title}'),
        type: ProviderType.anime,
        sourceId: SourceId(source),
        savedAtMs: savedAtMs,
      ),
      null,
      score: score,
      updatedAt: updated,
    );

void main() {
  group('sorting never touches the stored list', () {
    test('returns a new list and leaves the original order alone', () {
      // The saved list lives in Hive and the cubit hands out its own list.
      // Sorting in place would quietly reorder that state — this is the check
      // that a sort can never lose or rearrange what someone saved.
      final original = [e('Zebra'), e('Apple'), e('Mango')];
      final before = original.map((x) => x.item.title).toList();

      final sorted = sortLibrary(original, ListSort.title, false);

      expect(sorted, isNot(same(original)));
      expect(original.map((x) => x.item.title).toList(), before);
      expect(sorted.map((x) => x.item.title).toList(),
          ['Apple', 'Mango', 'Zebra']);
    });

    test('every entry survives the sort — nothing dropped', () {
      final src = [e('B', score: 8), e('A'), e('C', score: 5)];
      for (final by in ListSort.values) {
        for (final desc in [true, false]) {
          expect(sortLibrary(src, by, desc).length, src.length,
              reason: '$by desc=$desc lost an entry');
        }
      }
    });
  });

  group('order', () {
    test('title sorts case-insensitively, both ways', () {
      final src = [e('banana'), e('Apple'), e('cherry')];
      expect(sortLibrary(src, ListSort.title, false).map((x) => x.item.title),
          ['Apple', 'banana', 'cherry']);
      expect(sortLibrary(src, ListSort.title, true).map((x) => x.item.title),
          ['cherry', 'banana', 'Apple']);
    });

    test('recently added is just the stored order, reversed for newest', () {
      final src = [e('first'), e('second'), e('third')];
      expect(sortLibrary(src, ListSort.added, false).map((x) => x.item.title),
          ['first', 'second', 'third']);
      expect(sortLibrary(src, ListSort.added, true).map((x) => x.item.title),
          ['third', 'second', 'first']);
    });

    test('unscored titles sink to the bottom in BOTH directions', () {
      // A missing score means "not rated", not "rated zero" — it shouldn't
      // lead a low-to-high sort.
      final src = [e('none'), e('high', score: 9), e('low', score: 3)];
      expect(sortLibrary(src, ListSort.score, true).map((x) => x.item.title),
          ['high', 'low', 'none']);
      expect(sortLibrary(src, ListSort.score, false).map((x) => x.item.title),
          ['low', 'high', 'none']);
    });
  });

  group('last updated', () {
    final old = DateTime(2020, 1, 1);
    final mid = DateTime(2023, 6, 1);
    final recent = DateTime(2026, 8, 1);

    test('recent first, and reversed the other way', () {
      final src = [e('mid', updated: mid), e('old', updated: old),
                   e('new', updated: recent)];
      expect(sortLibrary(src, ListSort.updated, true).map((x) => x.item.title),
          ['new', 'mid', 'old']);
      expect(sortLibrary(src, ListSort.updated, false).map((x) => x.item.title),
          ['old', 'mid', 'new']);
    });

    test('entries with no date sink to the bottom BOTH ways', () {
      // A tracker that didn't report a date isn't "the oldest" — it's unknown,
      // and shouldn't lead the oldest-first order.
      final src = [e('none'), e('new', updated: recent), e('old', updated: old)];
      expect(sortLibrary(src, ListSort.updated, true).map((x) => x.item.title),
          ['new', 'old', 'none']);
      expect(sortLibrary(src, ListSort.updated, false).map((x) => x.item.title),
          ['old', 'new', 'none']);
    });

    test('is offered on tracker lists but not on your own', () {
      // The own list stores no such timestamp, so the option would do nothing.
      expect(optionsFor(isMyList: false), contains(ListSort.updated));
      expect(optionsFor(isMyList: true), isNot(contains(ListSort.updated)));
    });
  });

  group('ties are identical in both directions (round 62)', () {
    // The old implementation sorted one way and reversed for the
    // other, which reversed every tied group too. Direction now flips
    // the key only; ties break by title/source/id either way.
    List<String> ids(List<MyListEntry> xs) =>
        xs.map((x) => x.item.id).toList();

    test('equal scores keep one tie order high-low and low-high', () {
      final src = [
        e('Beta', id: 'b', score: 8),
        e('Alpha', id: 'a', score: 8),
        e('Zulu', id: 'z', score: 9),
        e('NoScore B', id: 'nb'),
        e('NoScore A', id: 'na'),
      ];
      expect(ids(sortLibrary(src, ListSort.score, true)),
          ['z', 'a', 'b', 'na', 'nb']);
      expect(ids(sortLibrary(src, ListSort.score, false)),
          ['a', 'b', 'z', 'na', 'nb']);
    });

    test('case-only title ties break by exact title both ways', () {
      final src = [
        e('apple', id: 'lower'),
        e('APPLE', id: 'upper'),
        e('Apple', id: 'mixed'),
        e('banana', id: 'banana'),
      ];
      expect(ids(sortLibrary(src, ListSort.title, false)),
          ['upper', 'mixed', 'lower', 'banana']);
      expect(ids(sortLibrary(src, ListSort.title, true)),
          ['banana', 'upper', 'mixed', 'lower']);
    });

    test('equal updated dates tie-break the same; undated sink both ways',
        () {
      final at = DateTime(2026, 1, 1);
      final src = [
        e('Beta', id: 'b', updated: at),
        e('Alpha', id: 'a', updated: at),
        e('Undated B', id: 'ub'),
        e('Undated A', id: 'ua'),
      ];
      expect(ids(sortLibrary(src, ListSort.updated, true)),
          ['a', 'b', 'ua', 'ub']);
      expect(ids(sortLibrary(src, ListSort.updated, false)),
          ['a', 'b', 'ua', 'ub']);
    });

    test('equal save dates (bulk restore) tie-break the same both ways',
        () {
      final src = [
        e('Beta', id: 'b', savedAtMs: 100),
        e('Alpha', id: 'a', savedAtMs: 100),
        e('Legacy', id: 'legacy'),
      ];
      // Undated stays at the old end: first oldest-first, last newest.
      expect(ids(sortLibrary(src, ListSort.added, false)),
          ['legacy', 'a', 'b']);
      expect(ids(sortLibrary(src, ListSort.added, true)),
          ['a', 'b', 'legacy']);
    });
  });

  group('options offered per list', () {
    test('your own list is not offered score — it has none', () {
      expect(optionsFor(isMyList: true), isNot(contains(ListSort.score)));
      expect(optionsFor(isMyList: true), contains(ListSort.added));
    });

    test('a tracker list is offered score and defaults to it', () {
      expect(optionsFor(isMyList: false), contains(ListSort.score));
      expect(defaultSortFor(isMyList: false), ListSort.score);
      expect(defaultSortFor(isMyList: true), ListSort.added);
    });
  });
}
