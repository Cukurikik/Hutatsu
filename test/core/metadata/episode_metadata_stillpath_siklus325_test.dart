import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus325 TMDB still_path encoded junk chars fail closed', () {
    final junk = <String>[
      '/a%7cb.jpg',
      '/a%7Cb.jpg',
      '/a%5eb.jpg',
      '/a%60b.jpg',
      '/a%7bb%7d.jpg',
      '/a%3cb%3e.jpg',
      '/a%22b.jpg',
      '/a%00b.jpg',
      '/a%09b.jpg',
      '/a%1fb.jpg',
      '/a%7fb.jpg',
      '/a%20b.jpg',
      '/%20.jpg',
    ];
    final a = EpisodeMetadataService.parseTmdbSeason({
      'episodes': [
        for (var i = 0; i < junk.length; i++)
          {
            'episode_number': i + 1,
            'name': 'T${i + 1}',
            'still_path': junk[i],
          },
        {'episode_number': 99, 'still_path': junk.first},
      ],
    });
    for (var i = 1; i <= junk.length; i++) {
      expect(a[i]?.image, isNull, reason: 'episode $i');
      expect(a[i]?.title, isNotNull, reason: 'episode $i title survives');
    }
    expect(a.containsKey(99), isFalse);
  });

  test('siklus325 legitimate still_path forms unchanged', () {
    final a = EpisodeMetadataService.parseTmdbSeason({
      'episodes': [
        {'episode_number': 1, 'still_path': '/a.jpg'},
        {'episode_number': 2, 'still_path': '/a/b.jpg'},
        {'episode_number': 3, 'still_path': '/caf%C3%A9.jpg'},
        {'episode_number': 4, 'still_path': '/a%5Bb%5D.jpg'},
        {'episode_number': 5, 'still_path': '/a%25b.jpg'},
        {'episode_number': 6, 'still_path': '/a%2ejpg'},
        {'episode_number': 7, 'still_path': '/a%26b.jpg'},
        {'episode_number': 8, 'still_path': '/a%27b.jpg'},
        {'episode_number': 9, 'still_path': '/a%28b%29.jpg'},
        {'episode_number': 10, 'still_path': '/a%2bb.jpg'},
        {'episode_number': 11, 'still_path': '/a%3db.jpg'},
        {'episode_number': 12, 'still_path': '/a%40b.jpg'},
      ],
    });
    expect(a[1]?.image, 'https://image.tmdb.org/t/p/w300/a.jpg');
    expect(a[2]?.image, 'https://image.tmdb.org/t/p/w300/a/b.jpg');
    expect(a[3]?.image, 'https://image.tmdb.org/t/p/w300/caf%C3%A9.jpg');
    expect(a[4]?.image, 'https://image.tmdb.org/t/p/w300/a%5Bb%5D.jpg');
    expect(a[5]?.image, 'https://image.tmdb.org/t/p/w300/a%25b.jpg');
    expect(a[6]?.image, 'https://image.tmdb.org/t/p/w300/a%2ejpg');
    expect(a[7]?.image, 'https://image.tmdb.org/t/p/w300/a%26b.jpg');
    expect(a[8]?.image, 'https://image.tmdb.org/t/p/w300/a%27b.jpg');
    expect(a[9]?.image, 'https://image.tmdb.org/t/p/w300/a%28b%29.jpg');
    expect(a[10]?.image, 'https://image.tmdb.org/t/p/w300/a%2bb.jpg');
    expect(a[11]?.image, 'https://image.tmdb.org/t/p/w300/a%3db.jpg');
    expect(a[12]?.image, 'https://image.tmdb.org/t/p/w300/a%40b.jpg');
  });
}
