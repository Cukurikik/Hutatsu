import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus345 private-use host label fails closed', () {
    for (final junk in [
      'https://cdn\uE000.example.com/a.jpg',
      'https://cdn\uF8FF.example.com/a.jpg',
      'https://cdn\u{F0000}.example.com/a.jpg',
      'https://cdn\u{FFFFD}.example.com/a.jpg',
      'https://cdn\u{100000}.example.com/a.jpg',
      'https://cdn\u{10FFFD}.example.com/a.jpg',
      'https://cdn%EE%80%80.example.com/a.jpg',
      'https://cdn%EF%A3%BF.example.com/a.jpg',
      'https://cdn%F3%B0%80%80.example.com/a.jpg',
      'https://cdn%F4%8F%BF%BD.example.com/a.jpg',
      'https://xn--0y0c.example.com/a.jpg',
      'https://xn--u65c.example.com/a.jpg',
      'https://xn--hn61f.example.com/a.jpg',
      'https://xn--cdn-c30q.example.com/a.jpg',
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

  test('siklus345 legitimate neighbours unchanged', () {
    for (final good in [
      'https://cdn\uF900.example.com/a.jpg',
      'https://cdn%EF%A4%80.example.com/a.jpg',
      'https://xn--v65c.example.com/a.jpg',
      'https://m%C3%BCnchen.example.com/a.jpg',
      'https://xn--mnchen-3ya.example.com/a.jpg',
      'https://cdn.example.com/a%EE%80%80b.jpg',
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
