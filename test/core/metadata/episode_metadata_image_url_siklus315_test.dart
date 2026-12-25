import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus315 junk AniZip image fails closed per field', () {
    final a = EpisodeMetadataService.parseAniZip({
      'episodes': {
        '1': {'title': {'en': 'One'}, 'image': 'not a url'},
        '2': {'title': {'en': 'Two'}, 'image': 'javascript:alert(1)'},
        '3': {'title': {'en': 'Three'}, 'image': '//evil.example/x.jpg'},
        '4': {'title': {'en': 'Four'}, 'image': '/relative/x.jpg'},
        '5': {'title': {'en': 'Five'}, 'image': 'https://'},
        '6': {'title': {'en': 'Six'}, 'image': 'data:image/png;base64,AAAA'},
      },
    });
    for (var i = 1; i <= 6; i++) {
      expect(a[i]?.image, isNull, reason: 'episode $i');
      expect(a[i]?.title, isNotNull, reason: 'episode $i title survives');
    }
  });

  test('siklus315 junk TMDB still_path fails closed per field', () {
    final t = EpisodeMetadataService.parseTmdbSeason({
      'episodes': [
        {'episode_number': 1, 'name': 'T1', 'still_path': 'not a path'},
        {
          'episode_number': 2,
          'name': 'T2',
          'still_path': 'https://evil.example/x.jpg'
        },
        {'episode_number': 3, 'name': 'T3', 'still_path': 'abc.jpg'},
        {'episode_number': 4, 'name': 'T4', 'still_path': '/a b.jpg'},
      ],
    });
    for (var i = 1; i <= 4; i++) {
      expect(t[i]?.image, isNull, reason: 'episode $i');
      expect(t[i]?.title, 'T$i');
    }
  });

  test('siklus315 legitimate image urls unchanged', () {
    final a = EpisodeMetadataService.parseAniZip({
      'episodes': {
        '7': {
          'title': {'en': 'Seven'},
          'image': 'https://cdn.example/still7.jpg',
          'airDate': '2023-09-29',
        },
        '8': {'title': {'en': 'Eight'}, 'image': 'http://cdn.example/s8.jpg'},
        '9': {
          'title': {'en': 'Nine'},
          'image': '  https://cdn.example/still9.jpg  '
        },
      },
    });
    expect(a[7]?.image, 'https://cdn.example/still7.jpg');
    expect(a[7]?.airDate, '2023-09-29');
    expect(a[8]?.image, 'http://cdn.example/s8.jpg');
    expect(a[9]?.image, 'https://cdn.example/still9.jpg');
    final t = EpisodeMetadataService.parseTmdbSeason({
      'episodes': [
        {
          'episode_number': 1,
          'name': 'T1',
          'still_path': '/abc.jpg',
          'air_date': '2020-05-01'
        },
      ],
    });
    expect(t[1]?.image, 'https://image.tmdb.org/t/p/w300/abc.jpg');
    expect(t[1]?.airDate, '2020-05-01');
  });
}
