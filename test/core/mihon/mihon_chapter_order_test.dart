import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/mihon/mihon_provider.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

Episode _ch(double n) => Episode(id: EntityId('c$n'), title: 'Ch $n', number: n, url: WebUrl('u$n'));
Episode _chNoNum(String u) => Episode(id: EntityId(u), title: u, url: WebUrl(u));

void main() {
  group('sortChaptersAscending (Mihon newest-first → chronological)', () {
    test('descending numbers → ascending 1→N', () {
      final src = <double>[13, 12, 11, 3, 2, 1].map(_ch).toList();
      expect(
        sortChaptersAscending(src).map((c) => c.number).toList(),
        [1, 2, 3, 11, 12, 13],
      );
    });

    test('specials / half-chapters sort by number (12 → 12.5 → 13)', () {
      final src = <double>[13, 12.5, 12, 1].map(_ch).toList();
      expect(
        sortChaptersAscending(src).map((c) => c.number).toList(),
        [1, 12, 12.5, 13],
      );
    });

    test('no chapter numbers → reversed (source is newest-first)', () {
      final src = [_chNoNum('c'), _chNoNum('b'), _chNoNum('a')];
      expect(sortChaptersAscending(src).map((c) => c.url).toList(), ['a', 'b', 'c']);
    });

    test('duplicate numbers break by title, then id (round 62)', () {
      Episode ch(String id, String title, double n) =>
          Episode(id: EntityId(id), title: title, number: n, url: WebUrl(id));
      final src = [
        ch('b', 'Beta special', 12),
        ch('a', 'Alpha special', 12),
        ch('c', 'Chapter 11', 11),
      ];
      expect(sortChaptersAscending(src).map((c) => c.id).toList(),
          ['c', 'a', 'b']);
      // Same number AND same title: only the id tie-break decides.
      final sameTitle = [ch('b', 'Special', 12), ch('a', 'Special', 12)];
      expect(sortChaptersAscending(sameTitle).map((c) => c.id).toList(),
          ['a', 'b']);
      expect(
        sortChaptersAscending(sameTitle.reversed.toList())
            .map((c) => c.id)
            .toList(),
        ['a', 'b'],
      );
      // Permuted input, same output: the order is total, not arrival.
      expect(
        sortChaptersAscending(src.reversed.toList())
            .map((c) => c.id)
            .toList(),
        ['c', 'a', 'b'],
      );
    });

    test('empty / single list is returned unchanged', () {
      expect(sortChaptersAscending(const <Episode>[]), isEmpty);
      final one = [_chNoNum('x')];
      expect(sortChaptersAscending(one), one);
    });
  });
}
