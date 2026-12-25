import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  group('episode_metadata nonfinite junk siklus306', () {
    test('parseAniZipSeason drops non-finite seasonNumber whole', () {
      expect(
        EpisodeMetadataService.parseAniZipSeason({
          'episodes': {
            '1': {'seasonNumber': double.infinity},
          },
        }),
        isNull,
      );
      expect(
        EpisodeMetadataService.parseAniZipSeason({
          'episodes': {
            '1': {'seasonNumber': double.negativeInfinity},
            '2': {'seasonNumber': double.nan},
            '3': {'seasonNumber': 2},
          },
        }),
        2,
      );
    });

    test('parseTmdbSeason drops non-finite episode_number whole', () {
      final out = EpisodeMetadataService.parseTmdbSeason({
        'episodes': [
          {'episode_number': double.infinity, 'name': 'Inf'},
          {'episode_number': double.negativeInfinity, 'name': 'NegInf'},
          {'episode_number': double.nan, 'name': 'Nan'},
          {'episode_number': 3, 'name': 'Ep3'},
        ],
      });
      expect(out.keys.toList(), [3]);
      expect(out[3]?.title, 'Ep3');
    });

    test('legitimate payloads unchanged', () {
      expect(
        EpisodeMetadataService.parseAniZipSeason({
          'episodes': {
            '1': {'seasonNumber': 1},
            '2': {'seasonNumber': 0},
          },
        }),
        1,
      );
      final out = EpisodeMetadataService.parseTmdbSeason({
        'episodes': [
          {'episode_number': 1.0, 'name': 'Ep1'},
          {'episode_number': 100000, 'name': 'EpBig'},
        ],
      });
      expect(out.keys.toList(), [1, 100000]);
    });
  });
}
