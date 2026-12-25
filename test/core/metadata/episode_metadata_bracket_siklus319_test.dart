import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus319 AniZip image raw brackets in path/fragment fail closed',
      () {
    final junk = <String>[
      'https://cdn.example.com/a[b].jpg',
      'https://cdn.example.com/a].jpg',
      'https://cdn.example.com/[a].jpg',
      'https://cdn.example.com/a.jpg#frag[1]',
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

  test('siklus319 TMDB still_path raw brackets fail closed', () {
    final t = EpisodeMetadataService.parseTmdbSeason({
      'episodes': [
        {'episode_number': 1, 'name': 'One', 'still_path': '/a[b].jpg'},
        {'episode_number': 2, 'name': 'Two', 'still_path': '/a].jpg'},
        {'episode_number': 3, 'name': 'Three', 'still_path': '/abc.jpg'},
      ],
    });
    for (var i = 1; i <= 2; i++) {
      expect(t[i]?.image, isNull, reason: 'episode $i');
      expect(t[i]?.title, isNotNull, reason: 'episode $i title survives');
    }
    expect(t[3]?.image, 'https://image.tmdb.org/t/p/w300/abc.jpg');
  });

  test('siklus319 legitimate bracket forms unchanged', () {
    final a = EpisodeMetadataService.parseAniZip({
      'episodes': {
        '1': {'image': 'https://[2001:db8::1]/a.jpg'},
        '2': {'image': 'https://cdn.example.com/a.jpg?x[]=1'},
        '3': {'image': 'https://cdn.example.com/a%5Bb%5D.jpg'},
        '4': {'image': ' https://cdn.example.com/café.jpg '},
      },
    });
    expect(a[1]?.image, 'https://[2001:db8::1]/a.jpg');
    expect(a[2]?.image, 'https://cdn.example.com/a.jpg?x[]=1');
    expect(a[3]?.image, 'https://cdn.example.com/a%5Bb%5D.jpg');
    expect(a[4]?.image, 'https://cdn.example.com/café.jpg');
    final t = EpisodeMetadataService.parseTmdbSeason({
      'episodes': [
        {'episode_number': 1, 'name': 'One', 'still_path': '/a%5Bb%5D.jpg'},
      ],
    });
    expect(t[1]?.image, 'https://image.tmdb.org/t/p/w300/a%5Bb%5D.jpg');
  });
}
