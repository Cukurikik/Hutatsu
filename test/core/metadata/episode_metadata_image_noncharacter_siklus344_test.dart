import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus344 noncharacter host label fails closed', () {
    for (final junk in [
      'https://cdn\uFFFE.example.com/a.jpg',
      'https://cdn\uFFFF.example.com/a.jpg',
      'https://cdn\uFDD0.example.com/a.jpg',
      'https://\uFDEFcdn.example.com/a.jpg',
      'https://cdn\u{1FFFE}.example.com/a.jpg',
      'https://cdn\u{10FFFF}.example.com/a.jpg',
      'https://cdn%EF%BF%BE.example.com/a.jpg',
      'https://cdn%EF%B7%90.example.com/a.jpg',
      'https://cdn%F0%9F%BF%BE.example.com/a.jpg',
      'https://cdn%F4%8F%BF%BF.example.com/a.jpg',
      'https://xn--0n7c.example.com/a.jpg',
      'https://xn--266c.example.com/a.jpg',
      'https://xn--h50i.example.com/a.jpg',
      'https://xn--cdn-cu7s.example.com/a.jpg',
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

  test('siklus344 legitimate neighbours unchanged', () {
    for (final good in [
      'https://cdn\uFDF2.example.com/a.jpg',
      'https://cdn%EF%B7%B2.example.com/a.jpg',
      'https://xn--176c.example.com/a.jpg',
      'https://m%C3%BCnchen.example.com/a.jpg',
      'https://xn--mnchen-3ya.example.com/a.jpg',
      'https://cdn.example.com/a%EF%BF%BEb.jpg',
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
