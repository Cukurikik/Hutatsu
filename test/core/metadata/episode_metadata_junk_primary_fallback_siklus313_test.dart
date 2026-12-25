import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

/// Siklus313: a junk non-blank AniZip primary blocked its valid
/// fallback. overview 42 / a list hid summary, runtime true / 'abc' /
/// 9999 hid length and airDate as a number / map hid airdate, so the
/// episode merged none of those fields (siklus311 only covered blank
/// strings). Junk means absent; a legitimate primary still wins
/// exactly, including a numeric-string runtime and the fractional
/// runtime truncation pinned by siklus307.
void main() {
  test('siklus313 junk text primaries fall back to summary/airdate', () {
    final az = EpisodeMetadataService.parseAniZip({
      'episodes': {
        '1': {
          'title': {'en': 'A'},
          'overview': 42,
          'summary': 'RingkasanSatu',
          'airDate': 20200101,
          'airdate': '2020-01-01',
        },
        '2': {
          'title': {'en': 'B'},
          'overview': ['x'],
          'summary': 'RingkasanDua',
          'airDate': {'d': 1},
          'airdate': '2020-02-02',
        },
      },
    });
    expect(az[1]?.overview, 'RingkasanSatu');
    expect(az[1]?.airDate, '2020-01-01');
    expect(az[2]?.overview, 'RingkasanDua');
    expect(az[2]?.airDate, '2020-02-02');
  });

  test('siklus313 junk runtime primaries fall back to length', () {
    final az = EpisodeMetadataService.parseAniZip({
      'episodes': {
        '1': {
          'title': {'en': 'A'},
          'runtime': true,
          'length': 24,
        },
        '2': {
          'title': {'en': 'B'},
          'runtime': 'abc',
          'length': 25,
        },
        '3': {
          'title': {'en': 'C'},
          'runtime': 9999,
          'length': 27,
        },
      },
    });
    expect(az[1]?.runtime, 24);
    expect(az[2]?.runtime, 25);
    expect(az[3]?.runtime, 27);
  });

  test('siklus313 legitimate primaries unchanged, junk both merges nothing',
      () {
    final az = EpisodeMetadataService.parseAniZip({
      'episodes': {
        '1': {
          'title': {'en': 'A'},
          'overview': 'Ov',
          'summary': 'Sum',
          'runtime': 30,
          'length': 99,
          'airDate': '2021-02-02',
          'airdate': '1999-09-09',
        },
        '2': {
          'title': {'en': 'B'},
          'runtime': '26',
          'length': 99,
        },
        '3': {
          'title': {'en': 'C'},
          'runtime': 24.9,
          'length': 99,
        },
        '4': {
          'overview': 42,
          'summary': true,
          'runtime': 'abc',
          'length': ['x'],
          'airDate': 20200101,
          'airdate': {'d': 1},
        },
      },
    });
    expect(az[1]?.overview, 'Ov');
    expect(az[1]?.runtime, 30);
    expect(az[1]?.airDate, '2021-02-02');
    expect(az[2]?.runtime, 26);
    expect(az[3]?.runtime, 24);
    expect(az.containsKey(4), isFalse);
  });
}
