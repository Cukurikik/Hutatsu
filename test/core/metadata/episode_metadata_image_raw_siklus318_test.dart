import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus318 AniZip image with raw invalid URI chars fails closed', () {
    final junk = <String>[
      r'https://cdn.example.com/a\b.jpg',
      'https://cdn.example.com/a{b}.jpg',
      'https://cdn.example.com/a|b.jpg',
      'https://cdn.example.com/a^b.jpg',
      'https://cdn.example.com/a`b.jpg',
      'https://cdn.example.com/a<b>.jpg',
      'https://cdn.example.com/a"b.jpg',
      r'https://cdn.example.com\a.jpg',
    ];
    final a = EpisodeMetadataService.parseAniZip({
      'episodes': {
        for (var i = 0; i < junk.length; i++)
          '${i + 1}': {'title': {'en': 'T${i + 1}'}, 'image': junk[i]},
        '99': {'image': junk.first},
      },
    });
    for (var i = 1; i <= junk.length; i++) {
      expect(a[i]?.image, isNull, reason: 'episode $i');
      expect(a[i]?.title, isNotNull, reason: 'episode $i title survives');
    }
    expect(a.containsKey(99), isFalse);
  });

  test('siklus318 TMDB still_path with raw invalid URI chars fails closed',
      () {
    final t = EpisodeMetadataService.parseTmdbSeason({
      'episodes': [
        {'episode_number': 1, 'name': 'One', 'still_path': r'/a\b.jpg'},
        {'episode_number': 2, 'name': 'Two', 'still_path': '/a{b}.jpg'},
        {'episode_number': 3, 'name': 'Three', 'still_path': '/a|b.jpg'},
        {'episode_number': 4, 'name': 'Four', 'still_path': '/abc.jpg'},
      ],
    });
    for (var i = 1; i <= 3; i++) {
      expect(t[i]?.image, isNull, reason: 'episode $i');
      expect(t[i]?.title, isNotNull, reason: 'episode $i title survives');
    }
    expect(t[4]?.image, 'https://image.tmdb.org/t/p/w300/abc.jpg');
  });

  test('siklus318 legitimate image URLs unchanged', () {
    final a = EpisodeMetadataService.parseAniZip({
      'episodes': {
        '1': {'image': 'https://cdn.example.com/a%5Cb.jpg'},
        '2': {'image': 'https://cdn.example.com/café.jpg'},
        '3': {'image': 'https://cdn.example.com/a~b_c-d.jpg#frag'},
        '4': {'image': ' http://cdn.example.com/a.jpg?x=1&y=2 '},
      },
    });
    expect(a[1]?.image, 'https://cdn.example.com/a%5Cb.jpg');
    expect(a[2]?.image, 'https://cdn.example.com/café.jpg');
    expect(a[3]?.image, 'https://cdn.example.com/a~b_c-d.jpg#frag');
    expect(a[4]?.image, 'http://cdn.example.com/a.jpg?x=1&y=2');
  });
}
