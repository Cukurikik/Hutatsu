import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/episode_filter.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

Episode ep(String id, String title, double? number) =>
    Episode(id: EntityId(id), title: title, number: number, url: WebUrl('u$id'));

void main() {
  group('siklus296 negative/huge episode number is numberless', () {
    final eps = [
      ep('1', 'First', 1),
      ep('neg', 'Negative Special', -3),
      ep('huge', 'Huge Special', 1e20),
      ep('2', 'Second', 2),
    ];

    test('episodeNumLabel falls back, fractional label stays exact', () {
      expect(episodeNumLabel(eps[1], 7), '7');
      expect(episodeNumLabel(eps[2], 8), '8');
      expect(episodeNumLabel(ep('f', 'Frac', 1.5), 9), '1.5');
      expect(episodeNumLabel(ep('0', 'Zero', 0), 9), '0');
      expect(episodeNumLabel(ep('m', 'Max', 99999), 9), '99999');
      expect(episodeNumLabel(eps[0], 9), '1');
    });

    test('filterEpisodes matches junk numbers by title only', () {
      expect(filterEpisodes(eps, 'negative').map((e) => e.id), ['neg']);
      expect(filterEpisodes(eps, '-3'), isEmpty);
      expect(filterEpisodes(eps, '9223372036854775807'), isEmpty);
      expect(filterEpisodes(eps, '2').map((e) => e.id), ['2']);
      expect(
        filterEpisodes([ep('f', 'Frac', 1.5)], '1.5').map((e) => e.id),
        ['f'],
      );
    });

    test('sortEpisodesSmart uses list position for junk numbers', () {
      final asc = sortEpisodesSmart(eps, EpisodeSortDirection.ascending);
      expect(asc.map((e) => e.id), ['1', 'neg', '2', 'huge']);
      final desc = sortEpisodesSmart(eps, EpisodeSortDirection.descending);
      expect(desc.map((e) => e.id), ['huge', 'neg', '2', '1']);
    });
  });
}
