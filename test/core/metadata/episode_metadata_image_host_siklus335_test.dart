import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus335 non-LDH sub-delim/tilde image host label fails closed', () {
    for (final junk in [
      'https://cdn!.example.com/a.jpg',
      'https://cdn~.example.com/a.jpg',
      'https://cdn\$.example.com/a.jpg',
      'https://cdn+.example.com/a.jpg',
      'https://cdn,.example.com/a.jpg',
      'https://cdn;.example.com/a.jpg',
      'https://cdn=.example.com/a.jpg',
      'https://cdn&.example.com/a.jpg',
      "https://cdn'.example.com/a.jpg",
      'https://cdn(.example.com/a.jpg',
      'https://cdn).example.com/a.jpg',
      'https://cdn*.example.com/a.jpg',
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

  test('siklus335 legitimate image hosts unchanged', () {
    for (final good in [
      'https://cdn.example.com/a.jpg',
      'https://cdn-1.example.com/a.jpg',
      'https://a---b.example.com/a.jpg',
      'https://CDN.EXAMPLE.COM/a.jpg',
      'https://münchen.example/a.jpg',
      'https://m%C3%BCnchen.example/a.jpg',
      'https://xn--mnchen-3ya.example/a.jpg',
      'https://[::1]/a.jpg',
      'https://[2001:db8::1]:8443/a.jpg',
      'https://localhost/a.jpg',
      'https://x/a.jpg',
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
