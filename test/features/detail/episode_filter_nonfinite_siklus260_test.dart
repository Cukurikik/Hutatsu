import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/episode_filter.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

Episode ep(String id, String title, double? number) =>
    Episode(id: EntityId(id), title: title, number: number, url: WebUrl('u$id'));

void main() {
  group('siklus260 non-finite episode number is numberless', () {
    final eps = [
      ep('1', 'First', 1),
      ep('inf', 'Infinite Special', double.infinity),
      ep('nan', 'Mystery', double.nan),
      ep('2', 'Second', 2),
    ];

    test('filterEpisodes does not throw and matches title only', () {
      expect(filterEpisodes(eps, 'infinite').map((e) => e.id), ['inf']);
      expect(filterEpisodes(eps, 'mystery').map((e) => e.id), ['nan']);
      // Non-finite numbers never match a numeric query.
      expect(filterEpisodes(eps, 'infinity'), isEmpty);
      expect(filterEpisodes(eps, 'nan'), isEmpty);
      expect(filterEpisodes(eps, '2').map((e) => e.id), ['2']);
    });

    test('sortEpisodesSmart uses list position for non-finite', () {
      final asc = sortEpisodesSmart(eps, EpisodeSortDirection.ascending);
      expect(asc.map((e) => e.id), ['1', 'inf', '2', 'nan']);
      final desc = sortEpisodesSmart(eps, EpisodeSortDirection.descending);
      expect(desc.map((e) => e.id), ['nan', 'inf', '2', '1']);
    });

    test('episodeNumLabel falls back instead of throwing', () {
      expect(episodeNumLabel(eps[1], 7), '7');
      expect(episodeNumLabel(eps[2], 8), '8');
      expect(episodeNumLabel(eps[0], 9), '1');
    });
  });
}
