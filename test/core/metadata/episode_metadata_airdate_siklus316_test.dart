import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus316 junk AniZip airDate fails closed per field', () {
    final a = EpisodeMetadataService.parseAniZip({
      'episodes': {
        '1': {'title': {'en': 'One'}, 'airDate': 'not-a-date'},
        '2': {'title': {'en': 'Two'}, 'airDate': '2020-13-45'},
        '3': {'title': {'en': 'Three'}, 'airDate': '2020-02-30'},
        '4': {'title': {'en': 'Four'}, 'airDate': '29/09/2023'},
        '5': {'airDate': 'junk-only'},
      },
    });
    for (var i = 1; i <= 4; i++) {
      expect(a[i]?.airDate, isNull, reason: 'episode $i');
      expect(a[i]?.title, isNotNull, reason: 'episode $i title survives');
    }
    expect(a.containsKey(5), isFalse);
  });

  test('siklus316 junk airDate does not block valid airdate fallback', () {
    final a = EpisodeMetadataService.parseAniZip({
      'episodes': {
        '1': {
          'title': {'en': 'One'},
          'airDate': 'not-a-date',
          'airdate': '2020-01-01',
        },
        '2': {
          'title': {'en': 'Two'},
          'airDate': '2021-02-02',
          'airdate': '2020-01-01',
        },
      },
    });
    expect(a[1]?.airDate, '2020-01-01');
    expect(a[2]?.airDate, '2021-02-02');
  });

  test('siklus316 junk TMDB air_date fails closed, legit dates unchanged', () {
    final t = EpisodeMetadataService.parseTmdbSeason({
      'episodes': [
        {'episode_number': 1, 'name': 'T1', 'air_date': 'junk'},
        {'episode_number': 2, 'name': 'T2', 'air_date': '0000-00-00'},
        {'episode_number': 3, 'name': 'T3', 'air_date': '2020-05-01'},
        {'episode_number': 4, 'air_date': 'junk-only'},
      ],
    });
    expect(t[1]?.airDate, isNull);
    expect(t[1]?.title, 'T1');
    expect(t[2]?.airDate, isNull);
    expect(t[3]?.airDate, '2020-05-01');
    expect(t.containsKey(4), isFalse);
    final a = EpisodeMetadataService.parseAniZip({
      'episodes': {
        '7': {'title': {'en': 'Seven'}, 'airDate': '2023-09-29'},
        '8': {'title': {'en': 'Eight'}, 'airDate': ' 2024-02-29 '},
      },
    });
    expect(a[7]?.airDate, '2023-09-29');
    expect(a[8]?.airDate, '2024-02-29');
  });
}
