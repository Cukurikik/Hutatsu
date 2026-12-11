import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_image_provider.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  group('AniyomiImage equality and keying', () {
    const url = 'https://i.animepahe.pw/covers/example.jpg';
    const id = 8272;

    test('two instances with same sourceId+url are equal', () {
      const a = AniyomiImage(SourceNumericId(id), WebUrl(url));
      const b = AniyomiImage(SourceNumericId(id), WebUrl(url));
      expect(a, equals(b));
    });

    test('different sourceId → not equal', () {
      const a = AniyomiImage(SourceNumericId(id), WebUrl(url));
      const b = AniyomiImage(SourceNumericId(9999), WebUrl(url));
      expect(a, isNot(equals(b)));
    });

    test('different url → not equal', () {
      const a = AniyomiImage(SourceNumericId(id), WebUrl(url));
      const b = AniyomiImage(SourceNumericId(id), WebUrl('https://i.animepahe.pw/other.jpg'));
      expect(a, isNot(equals(b)));
    });

    test('hashCode is equal for equal instances', () {
      const a = AniyomiImage(SourceNumericId(id), WebUrl(url));
      const b = AniyomiImage(SourceNumericId(id), WebUrl(url));
      expect(a.hashCode, equals(b.hashCode));
    });

    test('hashCode differs for different instances (most cases)', () {
      const a = AniyomiImage(SourceNumericId(id), WebUrl(url));
      const b = AniyomiImage(SourceNumericId(9999), WebUrl(url));
      // Not a guarantee but almost certain for these inputs
      expect(a.hashCode, isNot(equals(b.hashCode)));
    });

    test('can be used as a Map key (deduplication)', () {
      final seen = <AniyomiImage, int>{};
      seen[const AniyomiImage(SourceNumericId(id), WebUrl(url))] = 1;
      seen[const AniyomiImage(SourceNumericId(id), WebUrl(url))] = 2; // should overwrite
      expect(seen.length, 1);
      expect(seen[const AniyomiImage(SourceNumericId(id), WebUrl(url))], 2);
    });

    test('toString contains sourceId and url', () {
      const a = AniyomiImage(SourceNumericId(id), WebUrl(url));
      final s = a.toString();
      expect(s, contains('$id'));
      expect(s, contains(url));
    });
  });
}
