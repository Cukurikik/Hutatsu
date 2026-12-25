import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

/// Siklus311: a blank AniZip primary field blocked its valid fallback.
/// title {en: ''} hid a real x-jat/ja title, overview '' hid summary,
/// runtime '' hid length and airDate '' hid airdate, so the whole
/// episode merged nothing. Blank means absent; a legitimate primary
/// still wins exactly.
void main() {
  test('siklus311 blank title language falls back to x-jat/ja', () {
    final az = EpisodeMetadataService.parseAniZip({
      'episodes': {
        '1': {
          'title': {'en': '', 'x-jat': 'JudulSatu'},
        },
        '2': {
          'title': {'en': '   ', 'x-jat': '', 'ja': 'JudulDua'},
        },
      },
    });
    expect(az[1]?.title, 'JudulSatu');
    expect(az[2]?.title, 'JudulDua');
  });

  test('siklus311 blank overview/runtime/airDate fall back', () {
    final az = EpisodeMetadataService.parseAniZip({
      'episodes': {
        '1': {
          'title': {'en': 'A'},
          'overview': '',
          'summary': 'RingkasanSatu',
          'runtime': '',
          'length': 24,
          'airDate': ' ',
          'airdate': '2020-01-01',
        },
      },
    });
    expect(az[1]?.overview, 'RingkasanSatu');
    expect(az[1]?.runtime, 24);
    expect(az[1]?.airDate, '2020-01-01');
  });

  test('siklus311 legitimate primaries unchanged, all-blank merges nothing',
      () {
    final az = EpisodeMetadataService.parseAniZip({
      'episodes': {
        '1': {
          'title': {'en': 'English', 'x-jat': 'Jat'},
          'overview': 'Ov',
          'summary': 'Sum',
          'runtime': 30,
          'length': 99,
          'airDate': '2021-02-02',
          'airdate': '1999-09-09',
        },
        '2': {
          'title': {'en': '', 'x-jat': ' '},
          'overview': '',
          'summary': '',
          'runtime': '',
          'airDate': '',
        },
      },
    });
    expect(az[1]?.title, 'English');
    expect(az[1]?.overview, 'Ov');
    expect(az[1]?.runtime, 30);
    expect(az[1]?.airDate, '2021-02-02');
    expect(az.containsKey(2), isFalse);
  });
}
