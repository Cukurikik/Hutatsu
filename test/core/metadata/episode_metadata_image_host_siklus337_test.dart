import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus337 broken punycode image host label fails closed', () {
    for (final junk in [
      'https://xn--a.example.com/a.jpg',
      'https://xn--aa.example.com/a.jpg',
      'https://xn--zzzzzzzz.example.com/a.jpg',
      'https://xn--b.example.com/a.jpg',
      'https://xn--z.example.com/a.jpg',
      'https://xn--0.example.com/a.jpg',
      'https://xn--a-b.example.com/a.jpg',
      'https://xn--a--b.example.com/a.jpg',
      'https://xn---a.example.com/a.jpg',
      'https://xn--a90chb.example.com/a.jpg',
      'https://example.xn--a/a.jpg',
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

  test('siklus337 legitimate image hosts unchanged', () {
    for (final good in [
      'https://cdn-1.example.com/a.jpg',
      'https://cdn.example.com./a.jpg',
      'https://xn--mnchen-3ya.example/a.jpg',
      'https://xn--bcher-kva.example/a.jpg',
      'https://XN--BCHER-KVA.example/a.jpg',
      'https://xn--n3h.example/a.jpg',
      'https://xn--wgv.example/a.jpg',
      'https://example.xn--p1ai/a.jpg',
      'https://münchen.example/a.jpg',
      'https://localhost/a.jpg',
      'https://cdn.example.com:443/a.jpg',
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
