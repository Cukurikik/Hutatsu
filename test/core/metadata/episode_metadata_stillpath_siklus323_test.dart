import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus323 TMDB still_path encoded slash and bad percent fail closed',
      () {
    final junk = <String>[
      '/%2e%2e%2fa.jpg',
      '/..%2fa.jpg',
      '/a%2f..%2fb.jpg',
      '/%2Fevil.example%2fa.jpg',
      '/%zz.jpg',
      '/a%.jpg',
      '/a%2.jpg',
      '/%2g.jpg',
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

  test('siklus323 legitimate still_path forms unchanged', () {
    final a = EpisodeMetadataService.parseTmdbSeason({
      'episodes': [
        {'episode_number': 1, 'still_path': '/a.jpg'},
        {'episode_number': 2, 'still_path': '/a/b.jpg'},
        {'episode_number': 3, 'still_path': '/caf%C3%A9.jpg'},
        {'episode_number': 4, 'still_path': '/a%2ejpg'},
        {'episode_number': 5, 'still_path': '/a%25b.jpg'},
        {'episode_number': 6, 'still_path': '/%2e%2e%2e/a.jpg'},
        {'episode_number': 7, 'still_path': '/..a.jpg'},
      ],
    });
    expect(a[1]?.image, 'https://image.tmdb.org/t/p/w300/a.jpg');
    expect(a[2]?.image, 'https://image.tmdb.org/t/p/w300/a/b.jpg');
    expect(a[3]?.image, 'https://image.tmdb.org/t/p/w300/caf%C3%A9.jpg');
    expect(a[4]?.image, 'https://image.tmdb.org/t/p/w300/a%2ejpg');
    expect(a[5]?.image, 'https://image.tmdb.org/t/p/w300/a%25b.jpg');
    expect(a[6]?.image, 'https://image.tmdb.org/t/p/w300/%2e%2e%2e/a.jpg');
    expect(a[7]?.image, 'https://image.tmdb.org/t/p/w300/..a.jpg');
  });
}
