import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus320 AniZip image userinfo and impossible port fail closed',
      () {
    final junk = <String>[
      'https://user:pass@cdn.example.com/a.jpg',
      'https://cdn.example.com@evil.example/a.jpg',
      'https://user@cdn.example.com/a.jpg',
      'https://cdn.example.com:99999/a.jpg',
      'https://cdn.example.com:65536/a.jpg',
      'https://cdn.example.com:0/a.jpg',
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

  test('siklus320 legitimate authority forms unchanged', () {
    final a = EpisodeMetadataService.parseAniZip({
      'episodes': {
        '1': {'image': 'https://cdn.example.com/a@2x.jpg'},
        '2': {'image': 'https://cdn.example.com:8443/a.jpg'},
        '3': {'image': 'https://cdn.example.com:65535/a.jpg'},
        '4': {'image': 'https://[2001:db8::1]:8443/a.jpg'},
        '5': {'image': 'https://cdn.example.com/a.jpg?x[]=1'},
        '6': {'image': ' https://cdn.example.com/café.jpg '},
      },
    });
    expect(a[1]?.image, 'https://cdn.example.com/a@2x.jpg');
    expect(a[2]?.image, 'https://cdn.example.com:8443/a.jpg');
    expect(a[3]?.image, 'https://cdn.example.com:65535/a.jpg');
    expect(a[4]?.image, 'https://[2001:db8::1]:8443/a.jpg');
    expect(a[5]?.image, 'https://cdn.example.com/a.jpg?x[]=1');
    expect(a[6]?.image, 'https://cdn.example.com/café.jpg');
  });
}
