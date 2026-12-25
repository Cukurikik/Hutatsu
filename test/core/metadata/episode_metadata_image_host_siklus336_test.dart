import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus336 invalid UTF-8 %-escape image host label fails closed', () {
    for (final junk in [
      'https://cdn%FF.example.com/a.jpg',
      'https://cdn%80.example.com/a.jpg',
      'https://cdn%C3.example.com/a.jpg',
      'https://cdn%E2%82.example.com/a.jpg',
      'https://cdn%C0%80.example.com/a.jpg',
      'https://cdn%E0%80%80.example.com/a.jpg',
      'https://cdn%ED%A0%80.example.com/a.jpg',
      'https://cdn%F4%90%80%80.example.com/a.jpg',
      'https://cdn%F5%80%80%80.example.com/a.jpg',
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

  test('siklus336 legitimate image hosts unchanged', () {
    for (final good in [
      'https://cdn.example.com/a.jpg',
      'https://m%C3%BCnchen.example/a.jpg',
      'https://cdn%E2%82%AC.example.com/a.jpg',
      'https://cdn%F0%9F%98%80.example.com/a.jpg',
      'https://münchen.example/a.jpg',
      'https://xn--mnchen-3ya.example/a.jpg',
      'https://xn--bcher-kva.example/a.jpg',
      'https://CDN.EXAMPLE.COM/a.jpg',
      'https://localhost/a.jpg',
      'https://x/a.jpg',
      'https://[::1]/a.jpg',
      'https://127.0.0.1/a.jpg',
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
