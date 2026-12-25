import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  group('episode_metadata cast junk siklus308', () {
    test('non-string AniZip title dropped, other fields and siblings kept', () {
      final ani = EpisodeMetadataService.parseAniZip({
        'episodes': {
          '1': {'title': 123, 'overview': 'O1'},
          '2': {'title': ['A'], 'overview': 'O2'},
          '3': {'title': 'C'},
        },
      });
      expect(ani.keys.toList(), [1, 2, 3]);
      expect(ani[1]?.title, isNull);
      expect(ani[1]?.overview, 'O1');
      expect(ani[2]?.title, isNull);
      expect(ani[2]?.overview, 'O2');
      expect(ani[3]?.title, 'C');
    });

    test('junk language entry falls through to next valid language', () {
      final ani = EpisodeMetadataService.parseAniZip({
        'episodes': {
          '1': {'title': {'en': 123, 'x-jat': 'J1', 'ja': 'J2'}},
          '2': {'title': {'en': true, 'x-jat': null, 'ja': 'J3'}},
          '3': {'title': {'en': 123}, 'overview': 'O3'},
        },
      });
      expect(ani[1]?.title, 'J1');
      expect(ani[2]?.title, 'J3');
      expect(ani[3]?.title, isNull);
      expect(ani[3]?.overview, 'O3');
    });

    test('non-string still_path dropped, title and siblings kept', () {
      final tmdb = EpisodeMetadataService.parseTmdbSeason({
        'episodes': [
          {'episode_number': 1, 'name': 'A', 'still_path': 123},
          {'episode_number': 2, 'name': 'B', 'still_path': ['/b.jpg']},
          {'episode_number': 3, 'name': 'C', 'still_path': '/c.jpg'},
        ],
      });
      expect(tmdb.keys.toList(), [1, 2, 3]);
      expect(tmdb[1]?.title, 'A');
      expect(tmdb[1]?.image, isNull);
      expect(tmdb[2]?.image, isNull);
      expect(tmdb[3]?.image, 'https://image.tmdb.org/t/p/w300/c.jpg');
    });

    test('legitimate payloads unchanged', () {
      final ani = EpisodeMetadataService.parseAniZip({
        'episodes': {
          '1': {'title': {'en': 'A', 'x-jat': 'J'}},
          '2': {'title': {'x-jat': 'J2'}},
          '3': {'title': 'Plain'},
          '4': {'title': null, 'overview': 'O4'},
        },
      });
      expect(ani[1]?.title, 'A');
      expect(ani[2]?.title, 'J2');
      expect(ani[3]?.title, 'Plain');
      expect(ani[4]?.title, isNull);
      final tmdb = EpisodeMetadataService.parseTmdbSeason({
        'episodes': [
          {'episode_number': 1, 'name': 'A', 'still_path': '/a.jpg'},
          {'episode_number': 2, 'name': 'B', 'still_path': ''},
          {'episode_number': 3, 'name': 'C'},
        ],
      });
      expect(tmdb[1]?.image, 'https://image.tmdb.org/t/p/w300/a.jpg');
      expect(tmdb[2]?.image, isNull);
      expect(tmdb[3]?.image, isNull);
    });
  });
}
