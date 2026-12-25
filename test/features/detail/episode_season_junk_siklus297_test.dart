import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/episode_season.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

Episode ep(String title, {int? season}) => Episode(
  id: EntityId(title),
  title: title,
  number: 1,
  url: WebUrl('x'),
  season: season,
);

void main() {
  group('siklus297 impossible season is unseasoned', () {
    test('parseSeason refuses seasons above the detail ceiling', () {
      expect(parseSeason('S1000 E1'), isNull);
      expect(parseSeason('S100000 E1'), isNull);
      expect(parseSeason('S99999999999999999999 E1'), isNull);
    });

    test('seasonOf refuses negative/huge source-reported seasons', () {
      expect(seasonOf(ep('Episode 1', season: -3)), isNull);
      expect(seasonOf(ep('Episode 1', season: 100000)), isNull);
      // A junk field must not mask a valid title prefix either.
      expect(seasonOf(ep('S2 E1', season: -3)), 2);
    });

    test('junk seasons fold into season 1 instead of a fake picker', () {
      final eps = [ep('S100000 E1'), ep('Episode 2', season: -3)];
      expect(seasonsOf(eps), {1});
      expect(episodesInSeason(eps, 1).length, 2);
    });

    test('specials season 0 and boundary seasons stay exact', () {
      expect(parseSeason('S0 E1'), 0);
      expect(seasonOf(ep('Episode 1', season: 0)), 0);
      expect(parseSeason('S2 E1'), 2);
      expect(parseSeason('S999 E1'), 999);
      expect(seasonOf(ep('Episode 1', season: 999)), 999);
      expect(parseSeason('Episode 5'), isNull);
    });
  });
}
