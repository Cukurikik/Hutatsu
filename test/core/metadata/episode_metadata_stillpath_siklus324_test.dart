import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus324 TMDB still_path encoded backslash and ?/# fail closed', () {
    final junk = <String>[
      '/%5cevil.example%5ca.jpg',
      '/..%5ca.jpg',
      '/a%5C..%5Cb.jpg',
      '/a%3fx=1.jpg',
      '/a%3Fx.jpg',
      '/a%23frag.jpg',
      '/a%23.jpg',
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

  test('siklus324 legitimate still_path forms unchanged', () {
    final a = EpisodeMetadataService.parseTmdbSeason({
      'episodes': [
        {'episode_number': 1, 'still_path': '/a.jpg'},
        {'episode_number': 2, 'still_path': '/a/b.jpg'},
        {'episode_number': 3, 'still_path': '/caf%C3%A9.jpg'},
        {'episode_number': 4, 'still_path': '/a%5Bb%5D.jpg'},
        {'episode_number': 5, 'still_path': '/a%25b.jpg'},
        {'episode_number': 6, 'still_path': '/a%2ejpg'},
      ],
    });
    expect(a[1]?.image, 'https://image.tmdb.org/t/p/w300/a.jpg');
    expect(a[2]?.image, 'https://image.tmdb.org/t/p/w300/a/b.jpg');
    expect(a[3]?.image, 'https://image.tmdb.org/t/p/w300/caf%C3%A9.jpg');
    expect(a[4]?.image, 'https://image.tmdb.org/t/p/w300/a%5Bb%5D.jpg');
    expect(a[5]?.image, 'https://image.tmdb.org/t/p/w300/a%25b.jpg');
    expect(a[6]?.image, 'https://image.tmdb.org/t/p/w300/a%2ejpg');
  });
}
