import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus303 junk duplicate fractional episode_number never poison', () {
    final m = EpisodeMetadataService.parseTmdbSeason({
      'episodes': [
        {'episode_number': 1, 'name': 'Real1', 'still_path': '/real1.jpg'},
        {'episode_number': 2, 'name': 'Real2', 'still_path': '/real2.jpg'},
        {'episode_number': -3, 'name': 'Neg', 'still_path': '/neg.jpg'},
        {'episode_number': 0, 'name': 'Zero', 'still_path': '/zero.jpg'},
        {'episode_number': 100001, 'name': 'Huge', 'still_path': '/huge.jpg'},
        {'episode_number': 1, 'name': 'Dup1', 'still_path': '/dup1.jpg'},
        {'episode_number': 2.9, 'name': 'Frac', 'still_path': '/frac.jpg'},
      ],
    });
    expect(m.keys.toList()..sort(), [1, 2]);
    expect(m[1]?.image, endsWith('/real1.jpg'));
    expect(m[2]?.image, endsWith('/real2.jpg'));
    // Clean min/max keep restart-at-1 detection: offset by absoluteBase.
    final nums = m.keys.toList()..sort();
    expect(
      EpisodeMetadataService.absoluteEpisodeNumber(
        seasonEpisodeNumber: 2,
        seasonEpisodeCount: 2,
        absoluteBase: 10,
        minNumInSeason: nums.first,
        maxNumInSeason: nums.last,
      ),
      12,
    );
  });

  test('siklus303 valid continuous numbering stays exact', () {
    final m = EpisodeMetadataService.parseTmdbSeason({
      'episodes': [
        {'episode_number': 33, 'name': 'Ep33', 'still_path': '/e33.jpg'},
        {'episode_number': 34, 'name': 'Ep34', 'still_path': '/e34.jpg'},
      ],
    });
    expect(m.keys.toList()..sort(), [33, 34]);
    expect(m[33]?.image, endsWith('/e33.jpg'));
    expect(m[34]?.image, endsWith('/e34.jpg'));
  });
}
