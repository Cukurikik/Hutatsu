import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  group('episode_metadata _meta nonfinite junk siklus307', () {
    test('non-finite rating dropped, other fields kept', () {
      final tmdb = EpisodeMetadataService.parseTmdbSeason({
        'episodes': [
          {'episode_number': 1, 'name': 'A', 'vote_average': double.infinity},
          {'episode_number': 2, 'name': 'B', 'vote_average': double.nan},
        ],
      });
      expect(tmdb[1]?.title, 'A');
      expect(tmdb[1]?.rating, isNull);
      expect(tmdb[2]?.rating, isNull);
      final ani = EpisodeMetadataService.parseAniZip({
        'episodes': {
          '1': {'title': 'A', 'rating': 'Infinity'},
          '2': {'title': 'B', 'rating': '-Infinity'},
        },
      });
      expect(ani[1]?.title, 'A');
      expect(ani[1]?.rating, isNull);
      expect(ani[2]?.rating, isNull);
    });

    test('non-finite runtime never throws, sibling episodes survive', () {
      final tmdb = EpisodeMetadataService.parseTmdbSeason({
        'episodes': [
          {'episode_number': 1, 'name': 'A', 'runtime': double.infinity},
          {'episode_number': 2, 'name': 'B', 'runtime': 24},
        ],
      });
      expect(tmdb.keys.toList(), [1, 2]);
      expect(tmdb[1]?.runtime, isNull);
      expect(tmdb[2]?.runtime, 24);
      final ani = EpisodeMetadataService.parseAniZip({
        'episodes': {
          '1': {'title': 'A', 'runtime': double.nan},
          '2': {'title': 'B', 'length': double.negativeInfinity},
          '3': {'title': 'C', 'runtime': 24},
        },
      });
      expect(ani.keys.toList(), [1, 2, 3]);
      expect(ani[1]?.runtime, isNull);
      expect(ani[2]?.runtime, isNull);
      expect(ani[3]?.runtime, 24);
    });

    test('legitimate payloads unchanged', () {
      final tmdb = EpisodeMetadataService.parseTmdbSeason({
        'episodes': [
          {'episode_number': 1, 'name': 'A', 'vote_average': 8.5, 'runtime': 24},
          {'episode_number': 2, 'name': 'B', 'vote_average': 0, 'runtime': 24.9},
        ],
      });
      expect(tmdb[1]?.rating, 8.5);
      expect(tmdb[1]?.runtime, 24);
      expect(tmdb[2]?.rating, isNull);
      expect(tmdb[2]?.runtime, 24);
      final ani = EpisodeMetadataService.parseAniZip({
        'episodes': {
          '1': {'title': 'A', 'rating': '8.02', 'runtime': '24'},
        },
      });
      expect(ani[1]?.rating, 8.02);
      expect(ani[1]?.runtime, 24);
    });
  });
}
