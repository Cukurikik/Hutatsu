import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';

void main() {
  test('siklus340 junk percent escape in image url fails closed', () {
    for (final junk in [
      // Invalid pct-encoded (RFC 3986: "%" HEXDIG HEXDIG).
      'https://cdn.example.com/a%zzb.jpg',
      'https://cdn.example.com/a%2.jpg',
      'https://cdn.example.com/a%.jpg',
      'https://cdn.example.com/a.jpg?x=%zz',
      'https://cdn.example.com/a.jpg#%zz',
      // Encoded C0 / DEL controls.
      'https://cdn.example.com/a%00b.jpg',
      'https://cdn.example.com/a%09b.jpg',
      'https://cdn.example.com/a%0Ab.jpg',
      'https://cdn.example.com/a%1Fb.jpg',
      'https://cdn.example.com/a%7Fb.jpg',
      // Encoded C1 controls (UTF-8).
      'https://cdn.example.com/a%C2%80b.jpg',
      'https://cdn.example.com/a%C2%85b.jpg',
      'https://cdn.example.com/a%C2%9Fb.jpg',
      // Encoded format / bidi controls (UTF-8), siklus339 set.
      'https://cdn.example.com/a%C2%ADb.jpg',
      'https://cdn.example.com/a%E2%80%8Bb.jpg',
      'https://cdn.example.com/a%E2%80%AAb.jpg',
      'https://cdn.example.com/a%E2%80%AEb.jpg',
      'https://cdn.example.com/a%E2%81%A0b.jpg',
      'https://cdn.example.com/a%E2%81%A6b.jpg',
      'https://cdn.example.com/a%EF%BB%BFb.jpg',
      'https://cdn.example.com/a.jpg?x=%C2%AD',
      // Overlong UTF-8 escapes landing on an ASCII control.
      'https://cdn.example.com/a%C0%80b.jpg',
      'https://cdn.example.com/a%E0%80%80b.jpg',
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

  test('siklus340 legitimate percent escapes unchanged', () {
    for (final good in [
      'https://cdn.example.com/a%20b.jpg',
      'https://cdn.example.com/caf%C3%A9.jpg',
      'https://cdn.example.com/a%2Eb.jpg',
      'https://cdn.example.com/a%25b.jpg',
      'https://cdn.example.com/a%25C2%ADb.jpg',
      'https://cdn.example.com/a%40b.jpg',
      'https://cdn.example.com/a@2x.jpg',
      'https://cdn.example.com/a%22b.jpg',
      'https://cdn.example.com/a%5Cb.jpg',
      'https://cdn.example.com/a%C2%A0b.jpg',
      'https://cdn.example.com/a%E2%80%8Cb.jpg',
      'https://cdn.example.com/a%E2%80%8Db.jpg',
      'https://cdn.example.com/a.jpg?x[]=1&y=%20',
      'https://m%C3%BCnchen.example/a.jpg',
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
