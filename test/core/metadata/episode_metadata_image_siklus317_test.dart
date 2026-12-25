import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus317 AniZip image with internal whitespace/control fails closed',
      () {
    final a = EpisodeMetadataService.parseAniZip({
      'episodes': {
        '1': {
          'title': {'en': 'One'},
          'image': 'https://cdn.example.com/a b.jpg',
        },
        '2': {
          'title': {'en': 'Two'},
          'image': 'https://cdn.example.com/a\tb.jpg',
        },
        '3': {
          'title': {'en': 'Three'},
          'image': 'https://cdn.example.com/a\nb.jpg',
        },
        '4': {
          'title': {'en': 'Four'},
          'image': 'https://cdn.example.com/a\u0001b.jpg',
        },
        '5': {
          'title': {'en': 'Five'},
          'image': 'https://cdn .example.com/a.jpg',
        },
        '6': {'image': 'https://cdn.example.com/a b.jpg'},
      },
    });
    for (var i = 1; i <= 5; i++) {
      expect(a[i]?.image, isNull, reason: 'episode $i');
      expect(a[i]?.title, isNotNull, reason: 'episode $i title survives');
    }
    expect(a.containsKey(6), isFalse);
  });

  test('siklus317 legitimate image URLs unchanged', () {
    final a = EpisodeMetadataService.parseAniZip({
      'episodes': {
        '1': {'image': 'https://cdn.example.com/a.jpg'},
        '2': {'image': ' https://cdn.example.com/a.jpg '},
        '3': {'image': 'https://cdn.example.com/a%20b.jpg'},
        '4': {'image': 'http://cdn.example.com/a.jpg?x=1&y=2'},
      },
    });
    expect(a[1]?.image, 'https://cdn.example.com/a.jpg');
    expect(a[2]?.image, 'https://cdn.example.com/a.jpg');
    expect(a[3]?.image, 'https://cdn.example.com/a%20b.jpg');
    expect(a[4]?.image, 'http://cdn.example.com/a.jpg?x=1&y=2');
  });
}
