import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus333 non-LDH / impossible-IPv4 image host fails closed', () {
    for (final junk in [
      'https://-cdn.example.com/a.jpg',
      'https://cdn-.example.com/a.jpg',
      'https://-.example.com/a.jpg',
      'https://cdn_x.example.com/a.jpg',
      'https://_cdn.example.com/a.jpg',
      'https://999.999.999.999/a.jpg',
      'https://256.1.1.1/a.jpg',
      'https://1.2.3.4.5/a.jpg',
      'https://123.456/a.jpg',
      'https://0177.0.0.1/a.jpg',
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

  test('siklus333 legitimate image hosts unchanged', () {
    for (final good in [
      'https://cdn-1.example.com/a.jpg',
      'https://a-b.example.com/a.jpg',
      'https://123.example.com/a.jpg',
      'https://example.com./a.jpg',
      'https://localhost/a.jpg',
      'https://127.0.0.1/a.jpg',
      'https://192.168.1.1/a.jpg',
      'https://0.0.0.0/a.jpg',
      'https://[::1]/a.jpg',
      'https://cdn.example.com:443/a.jpg',
      'https://xn--nxasmq6b.example/a.jpg',
      'https://cdn.example.com/a@2x.jpg?x=1',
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
