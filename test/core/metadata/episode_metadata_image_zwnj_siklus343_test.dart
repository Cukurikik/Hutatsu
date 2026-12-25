import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus343 context-invalid ZWNJ/ZWJ host label fails closed', () {
    for (final junk in [
      'https://\u200Ccdn.example.com/a.jpg',
      'https://\u200Dcdn.example.com/a.jpg',
      'https://cdn-\u200C.example.com/a.jpg',
      'https://cdn-\u200D.example.com/a.jpg',
      'https://%E2%80%8Ccdn.example.com/a.jpg',
      'https://%E2%80%8Dcdn.example.com/a.jpg',
      'https://cdn-%E2%80%8C.example.com/a.jpg',
      'https://xn--0ug.example.com/a.jpg',
      'https://xn--1ug.example.com/a.jpg',
      'https://xn--a--k1t.example.com/a.jpg',
      'https://xn--a--n1t.example.com/a.jpg',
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

  test('siklus343 legitimate ZWNJ/ZWJ contexts unchanged', () {
    for (final good in [
      'https://cdn\u200Cx.example.com/a.jpg',
      'https://cdn\u200Dx.example.com/a.jpg',
      'https://cdn%E2%80%8Cx.example.com/a.jpg',
      'https://\u0645\u200C\u0645.example.com/a.jpg',
      'https://\u0915\u094D\u200D.example.com/a.jpg',
      'https://xn--mnchen-3ya.example.com/a.jpg',
      'https://xn--ab-j1t.example.com/a.jpg',
      'https://xn--hhba019q.example.com/a.jpg',
      'https://xn--11b6iy14e.example.com/a.jpg',
      'https://cdn.example.com/a%E2%80%8Cb.jpg',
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
