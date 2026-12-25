import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

/// Siklus310: finite-but-impossible rating/runtime in _meta. Both sources
/// rate on a 0-10 scale (AniZip string, TMDB vote_average) and ship runtime
/// in minutes, yet rating 999 / 10.5 and runtime 100000000 merged verbatim
/// into the episode list. Out-of-range values fail closed per field; the
/// title and every legitimate field still merge exactly.
void main() {
  test('siklus310 rating above the 0-10 scale merges nothing', () {
    final az = EpisodeMetadataService.parseAniZip({
      'episodes': {
        '1': {'title': {'en': 'A'}, 'rating': '999', 'runtime': 24},
        '2': {'title': {'en': 'B'}, 'rating': 10.5},
        '3': {'title': {'en': 'C'}, 'rating': '10.0001'},
      },
    });
    expect(az[1]?.rating, isNull);
    expect(az[1]?.title, 'A');
    expect(az[1]?.runtime, 24);
    expect(az[2]?.rating, isNull);
    expect(az[2]?.title, 'B');
    expect(az[3]?.rating, isNull);

    final tm = EpisodeMetadataService.parseTmdbSeason({
      'episodes': [
        {'episode_number': 1, 'name': 'A', 'vote_average': 999.0, 'runtime': 42},
      ],
    });
    expect(tm[1]?.rating, isNull);
    expect(tm[1]?.title, 'A');
    expect(tm[1]?.runtime, 42);
  });

  test('siklus310 runtime beyond a day merges nothing', () {
    final az = EpisodeMetadataService.parseAniZip({
      'episodes': {
        '1': {'title': {'en': 'A'}, 'rating': '8.02', 'runtime': 100000000},
        '2': {'title': {'en': 'B'}, 'length': 1441},
      },
    });
    expect(az[1]?.runtime, isNull);
    expect(az[1]?.title, 'A');
    expect(az[1]?.rating, 8.02);
    expect(az[2]?.runtime, isNull);
    expect(az[2]?.title, 'B');

    final tm = EpisodeMetadataService.parseTmdbSeason({
      'episodes': [
        {'episode_number': 1, 'name': 'A', 'vote_average': 8.5, 'runtime': 100000000},
      ],
    });
    expect(tm[1]?.runtime, isNull);
    expect(tm[1]?.rating, 8.5);
  });

  test('siklus310 legitimate payloads unchanged', () {
    final az = EpisodeMetadataService.parseAniZip({
      'episodes': {
        '1': {'title': {'en': 'A'}, 'rating': '8.02', 'runtime': 24},
        '2': {'title': {'en': 'B'}, 'rating': 10, 'runtime': 1440},
        '3': {'title': {'en': 'C'}, 'rating': 0, 'runtime': 0},
        '4': {'title': {'en': 'D'}, 'rating': -1, 'length': -5},
      },
    });
    expect(az[1]?.rating, 8.02);
    expect(az[1]?.runtime, 24);
    expect(az[2]?.rating, 10.0);
    expect(az[2]?.runtime, 1440);
    expect(az[3]?.rating, isNull);
    expect(az[3]?.runtime, isNull);
    expect(az[4]?.rating, isNull);
    expect(az[4]?.runtime, isNull);

    final tm = EpisodeMetadataService.parseTmdbSeason({
      'episodes': [
        {'episode_number': 1, 'name': 'A', 'vote_average': 10.0, 'runtime': 600},
        {'episode_number': 2, 'name': 'B', 'vote_average': 8.5, 'runtime': 42},
      ],
    });
    expect(tm[1]?.rating, 10.0);
    expect(tm[1]?.runtime, 600);
    expect(tm[2]?.rating, 8.5);
    expect(tm[2]?.runtime, 42);
  });
}
