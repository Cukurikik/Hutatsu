import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus341 empty userinfo in image url fails closed', () {
    for (final junk in [
      'https://@cdn.example.com/a.jpg',
      'http://@cdn.example.com/a.jpg',
      'https://@cdn.example.com:8443/a.jpg',
      'https://@[2001:db8::1]/a.jpg',
      'https://@localhost/a.jpg',
      'https://@127.0.0.1/a.jpg',
      'HTTPS://@cdn.example.com/a.jpg',
      'https://@cdn.example.com./a.jpg',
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

  test('siklus341 legitimate at-sign forms unchanged', () {
    for (final good in [
      'https://cdn.example.com/a@2x.jpg',
      'https://cdn.example.com/a.jpg?x=@y',
      'https://cdn.example.com/a.jpg#@frag',
      'https://cdn.example.com/a%40b.jpg',
      'https://cdn.example.com:8443/a.jpg',
      'https://cdn.example.com./a.jpg',
      'https://[2001:db8::1]:8443/a.jpg',
      'https://localhost/a.jpg',
      'https://127.0.0.1/a.jpg',
      'https://cdn.example.com/café.jpg',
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
