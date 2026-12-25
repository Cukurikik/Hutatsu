import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus339 format/bidi image host fails closed', () {
    for (final junk in [
      'https://cdn\u00ad.example.com/a.jpg',
      'https://cdn\u200b.example.com/a.jpg',
      'https://cdn\u202a.example.com/a.jpg',
      'https://cdn\u202e.example.com/a.jpg',
      'https://cdn\u2066.example.com/a.jpg',
      'https://cdn\u2060.example.com/a.jpg',
      'https://cdn%C2%AD.example.com/a.jpg',
      'https://cdn%E2%80%8B.example.com/a.jpg',
      'https://cdn%E2%80%AE.example.com/a.jpg',
      'https://cdn%E2%81%A6.example.com/a.jpg',
      'https://cdn%E2%81%A0.example.com/a.jpg',
      'https://cdn%EF%BB%BF.example.com/a.jpg',
      'https://cdn.example.com/a\u00adb.jpg',
      'https://cdn.example.com/a\u200bb.jpg',
      'https://cdn.example.com/a\u202eb.jpg',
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

  test('siklus339 legitimate image hosts unchanged', () {
    for (final good in [
      'https://cdn\u200c.example.com/a.jpg',
      'https://cdn\u200d.example.com/a.jpg',
      'https://cdn%E2%80%8C.example.com/a.jpg',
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
