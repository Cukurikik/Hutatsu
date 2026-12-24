import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/reading/chapter_nav.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

Episode _c(double? n, String id, [String? group]) => Episode(
  id: EntityId(id),
  title: 'Chapter $id',
  number: n,
  url: WebUrl('https://s/$id'),
  scanlator: group,
);

void main() {
  test('jarum170 invalid source number falls back to row position', () {
    final eps = [
      _c(1, 'a'),
      _c(double.infinity, 'b'),
      _c(double.nan, 'c'),
      _c(-1, 'd'),
      _c(1e21, 'e'),
    ];
    expect(chapterNumberLabel(eps, 1), '2');
    expect(chapterNumberLabel(eps, 2), '3');
    expect(chapterNumberLabel(eps, 3), '4');
    expect(chapterNumberLabel(eps, 4), '5');
    // Valid numbers keep their exact labels, fraction included.
    expect(chapterNumberLabel([_c(0, 'z'), _c(10.5, 'y')], 0), '0');
    expect(chapterNumberLabel([_c(0, 'z'), _c(10.5, 'y')], 1), '10.5');
  });

  test('jarum170 count ignores invalid numbers', () {
    expect(
      chapterCountLabel([_c(1, 'a'), _c(double.infinity, 'b'), _c(3, 'c')]),
      '3',
    );
    expect(chapterCountLabel([_c(double.nan, 'a'), _c(-2, 'b')]), '2');
    expect(chapterCountLabel([_c(10.5, 'a'), _c(2, 'b')]), '10.5');
  });

  test('jarum170 nav treats invalid number as unnumbered', () {
    final eps = [_c(double.nan, 'a'), _c(2, 'b'), _c(3, 'c')];
    expect(adjacentChapterIndex(eps, 0, step: 1), 1);
    final mixed = [_c(1, 'a', 'Alpha'), _c(double.infinity, 'b', 'Beta')];
    // No valid number further on: the true end, not an Infinity chapter.
    expect(adjacentChapterIndex(mixed, 0, step: 1), isNull);
  });
}
