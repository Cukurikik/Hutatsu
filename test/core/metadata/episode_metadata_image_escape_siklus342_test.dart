import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus342 invalid utf8 escape in image url fails closed', () {
    for (final junk in [
      'https://cdn.example.com/a%ED%A0%80b.jpg',
      'https://cdn.example.com/a%ED%BF%BFb.jpg',
      'https://cdn.example.com/a%F4%90%80%80b.jpg',
      'https://cdn.example.com/a%E0%9F%BFb.jpg',
      'https://cdn.example.com/a%F0%8F%BF%BFb.jpg',
      'https://cdn.example.com/a.jpg?x=%ED%A0%80',
      'https://cdn.example.com/a.jpg#%F4%90%80%80',
      'https://cdn.example.com/a%ed%a0%80b.jpg',
    ]) {
      final alone = EpisodeMetadataService.parseAniZip({
        'episodes': {
          '1': {'image': junk},
        },
      });
      expect(alone.containsKey(1), isFalse, reason: junk);
      final withTitle = EpisodeMetadataService.parseAniZip({
        'episodes': {
          '1': {'title': 'Real Title', 'image': junk},
        },
      });
      expect(withTitle[1]?.title, 'Real Title', reason: junk);
      expect(withTitle[1]?.image, isNull, reason: junk);
    }
  });

  test('siklus342 legitimate escapes unchanged', () {
    for (final good in [
      'https://cdn.example.com/caf%C3%A9.jpg',
      'https://cdn.example.com/a%E2%82%ACb.jpg',
      'https://cdn.example.com/a%F0%9F%98%80b.jpg',
      'https://cdn.example.com/a%E9b.jpg',
      'https://cdn.example.com/a%FFb.jpg',
      'https://cdn.example.com/a%E2%80%8Cb.jpg',
      'https://cdn.example.com/a%E2%80%8Db.jpg',
      'https://cdn.example.com/a%25ED%25A0%2580b.jpg',
      'https://cdn.example.com/a%E0%A4%80b.jpg',
      'https://cdn.example.com/a%F0%90%80%80b.jpg',
      'https://cdn.example.com/a.jpg',
    ]) {
      final a = EpisodeMetadataService.parseAniZip({
        'episodes': {
          '1': {'image': good},
        },
      });
      expect(a[1]?.image?.toString(), good, reason: good);
    }
  });
}
