import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/public_assets/public_asset_resolver.dart';

void main() {
  const resolver = PublicAssetResolver(baseUrl: 'https://cdn.example.com');

  group('PublicAssetResolver', () {
    test('empty base URL disables the seam; default points at live Worker',
        () {
      const inert = PublicAssetResolver(baseUrl: '');
      expect(inert.isConfigured, isFalse);
      expect(inert.assetUrl('og/landing-v2.png'), isNull);
      expect(inert.fallbackChain('og/landing-v2.png'), isEmpty);
      const live = PublicAssetResolver();
      expect(live.isConfigured, isTrue);
      expect(
        live.originalUrl('placeholder/placeholder-v1.png').toString(),
        'https://hutatsu-assets.njirlah.workers.dev'
        '/placeholder/placeholder-v1.png',
      );
    });

    test('rejects a non-https or path-carrying base URL', () {
      for (final base in [
        'http://cdn.example.com',
        'https://cdn.example.com/assets',
        'https://user@cdn.example.com',
        'not a url',
        '',
      ]) {
        expect(
          PublicAssetResolver(baseUrl: base).isConfigured,
          isFalse,
          reason: base,
        );
      }
      expect(
        const PublicAssetResolver(baseUrl: 'https://cdn.example.com/')
            .isConfigured,
        isTrue,
      );
    });

    test('builds original and variant URLs for own public assets', () {
      expect(
        resolver.originalUrl('og/landing-v2.png').toString(),
        'https://cdn.example.com/og/landing-v2.png',
      );
      expect(
        resolver
            .assetUrl('icons/ext-foo.webp',
                variant: PublicAssetVariant.w320)
            .toString(),
        'https://cdn.example.com/icons/ext-foo.webp?v=w320',
      );
      expect(
        resolver
            .fallbackChain('og/landing-v2.png',
                variant: PublicAssetVariant.w640)
            .map((u) => u.toString()),
        [
          'https://cdn.example.com/og/landing-v2.png?v=w640',
          'https://cdn.example.com/og/landing-v2.png',
        ],
      );
    });

    test('variant on JSON/SVG resolves to the original only', () {
      expect(
        resolver
            .fallbackChain('ext-index/index-v7.json',
                variant: PublicAssetVariant.w320)
            .map((u) => u.toString()),
        ['https://cdn.example.com/ext-index/index-v7.json'],
      );
      expect(
        resolver
            .assetUrl('placeholder/cover.svg',
                variant: PublicAssetVariant.w640)
            .toString(),
        'https://cdn.example.com/placeholder/cover.svg',
      );
    });

    test('user-bound and traversal keys never resolve', () {
      for (final key in [
        'avatar/user1.png',
        'users/1/profile.png',
        'og/../icons/x.png',
        'og/%2e%2e/x.png',
        r'og\x.png',
        'og//x.png',
        'og/.hidden.png',
        'og/page.html',
        'ext-index/icon.png',
        'og/data.json',
        '/og/x.png',
        'og/',
        '',
      ]) {
        expect(PublicAssetResolver.isValidKey(key), isFalse, reason: key);
        expect(resolver.assetUrl(key), isNull, reason: key);
        expect(resolver.fallbackChain(key), isEmpty, reason: key);
      }
    });
  });
}
