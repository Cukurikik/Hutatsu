import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus334 oversized / hex-IP / %-reserved image host fails closed',
      () {
    final label64 = 'a' * 64;
    final host254 = '${'a' * 63}.${'b' * 63}.${'c' * 63}.${'d' * 62}';
    for (final junk in [
      'https://$label64.example.com/a.jpg',
      'https://$host254/a.jpg',
      'https://0x7f.0.0.1/a.jpg',
      'https://0x7f000001/a.jpg',
      'https://0x7f.1/a.jpg',
      'https://cdn%2fexample.com/a.jpg',
      'https://cdn%5cexample.com/a.jpg',
      'https://cdn%3a443.example.com/a.jpg',
      'https://cdn%20x.example.com/a.jpg',
      'https://cdn%00x.example.com/a.jpg',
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

  test('siklus334 legitimate image hosts unchanged', () {
    final label63 = 'a' * 63;
    final host253 = '${'a' * 63}.${'b' * 63}.${'c' * 63}.${'d' * 61}';
    for (final good in [
      'https://$label63.example.com/a.jpg',
      'https://$host253/a.jpg',
      'https://$host253./a.jpg',
      'https://%63dn.example.com/a.jpg',
      'https://cdn%2eexample.com/a.jpg',
      'https://m%C3%BCnchen.example/a.jpg',
      'https://0x7f.example.com/a.jpg',
      'https://example.123abc/a.jpg',
      'https://xn--mnchen-3ya.example/a.jpg',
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
