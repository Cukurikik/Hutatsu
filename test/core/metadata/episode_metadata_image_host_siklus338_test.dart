import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus338 C1 control image host fails closed', () {
    for (final junk in [
      'https://cdn\u0080.example.com/a.jpg',
      'https://cdn\u0085.example.com/a.jpg',
      'https://cdn\u009f.example.com/a.jpg',
      'https://cdn%C2%80.example.com/a.jpg',
      'https://cdn%C2%85.example.com/a.jpg',
      'https://cdn%C2%9F.example.com/a.jpg',
      'https://cdn.example.com/a\u0085b.jpg',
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

  test('siklus338 legitimate image hosts unchanged', () {
    for (final good in [
      'https://cdn-1.example.com/a.jpg',
      'https://cdn.example.com./a.jpg',
      'https://xn--mnchen-3ya.example/a.jpg',
      'https://münchen.example/a.jpg',
      'https://m%C3%BCnchen.example/a.jpg',
      'https://m%C2%A0nchen.example/a.jpg',
      'https://localhost:443/a.jpg',
      'https://127.0.0.1/a.jpg',
      'https://[::1]/a.jpg',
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
