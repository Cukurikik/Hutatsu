import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus346 mark-initial host label fails closed', () {
    for (final junk in [
      'https://\u0301cdn.example.com/a.jpg',
      'https://\u0300.example.com/a.jpg',
      'https://\u036Fabc.example.com/a.jpg',
      'https://%CC%81cdn.example.com/a.jpg',
      'https://%CD%AFabc.example.com/a.jpg',
      'https://xn--cdn-jdc.example.com/a.jpg',
      'https://xn--ksa.example.com/a.jpg',
      'https://xn--abc-3pc.example.com/a.jpg',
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

  test('siklus346 legitimate neighbours unchanged', () {
    for (final good in [
      'https://cdn\u0301.example.com/a.jpg',
      'https://cdn%CC%81.example.com/a.jpg',
      'https://xn--cdn-mdc.example.com/a.jpg',
      'https://cdn.example.com/a%CC%81b.jpg',
      'https://m%C3%BCnchen.example.com/a.jpg',
      'https://xn--mnchen-3ya.example.com/a.jpg',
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
