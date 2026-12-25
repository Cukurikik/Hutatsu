import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus298: seasonEpisodeOf counted positions inside impossible
// seasons (negative / >999) that siklus297 already refuses in
// seasonOf/seasonsOf, so a junk-season episode got a real
// episode-within-season number to persist/send. Impossible season
// now answers null, exactly like a missing season.
Episode _ep(String id, int number, int? season, [String? title]) => Episode(
      id: EntityId(id),
      title: title ?? id,
      number: number.toDouble(),
      url: WebUrl(id),
      season: season,
    );

void main() {
  group('siklus298 impossible season has no season-episode', () {
    test('negative season is null, even titled as a real season', () {
      final eps = [
        _ep('a', 1, 1),
        _ep('b', 2, -3),
        _ep('c', 3, -3),
        _ep('d', 9, -3, 'S2 E9'),
      ];
      expect(seasonEpisodeOf(eps, eps[1]), isNull);
      expect(seasonEpisodeOf(eps, eps[2]), isNull);
      expect(seasonEpisodeOf(eps, eps[3]), isNull);
    });

    test('huge season over the 999 ceiling is null', () {
      final eps = [
        _ep('a', 1, 1000),
        _ep('b', 2, 100000),
        _ep('c', 3, 100000),
      ];
      expect(seasonEpisodeOf(eps, eps[0]), isNull);
      expect(seasonEpisodeOf(eps, eps[2]), isNull);
    });

    test('specials season 0 and boundary seasons stay exact', () {
      final eps = [
        _ep('s0a', 1, 0),
        _ep('s0b', 2, 0),
        _ep('s1a', 3, 1),
        _ep('s999a', 4, 999),
        _ep('s999b', 5, 999),
      ];
      expect(seasonEpisodeOf(eps, eps[1]), 2);
      expect(seasonEpisodeOf(eps, eps[2]), 1);
      expect(seasonEpisodeOf(eps, eps[4]), 2);
    });

    test('valid continuous numbering and missing season unchanged', () {
      final eps = [
        for (var i = 1; i <= 8; i++) _ep('s2e$i', i + 8, 2),
        _ep('none', 99, null),
      ];
      expect(seasonEpisodeOf(eps, eps[2]), 3);
      expect(seasonEpisodeOf(eps, eps.last), isNull);
      expect(seasonEpisodeOf(eps, _ep('stranger', 1, 2)), isNull);
    });
  });
}
