import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus332 empty-label image host fails closed', () {
    for (final junk in [
      'https://.example.com/a.jpg',
      'https://example..com/a.jpg',
      'https://.com/a.jpg',
      'https://..example.com/a.jpg',
      'https://example.com../a.jpg',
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

  test('siklus332 legitimate image hosts unchanged', () {
    for (final good in [
      'https://cdn.example.com/a.jpg',
      'https://example.com./a.jpg',
      'https://localhost/a.jpg',
      'https://127.0.0.1/a.jpg',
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
