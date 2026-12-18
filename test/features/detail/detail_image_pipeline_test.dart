import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/detail/detail_image_pipeline.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    // CacheManager resolves its store through path_provider.
    TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => '/tmp',
        );
  });
  group('detailDecodeWidth buckets', () {
    test('poster rounds up to a stable bucket and caps DPR', () {
      // Relation card ~110dp on a DPR-3 phone: capped at 2.5x.
      expect(
        detailDecodeWidth(
          logicalWidth: 110,
          dpr: 3,
          tier: DetailImageTier.poster,
        ),
        342,
      );
      expect(
        detailDecodeWidth(
          logicalWidth: 110,
          dpr: 2,
          tier: DetailImageTier.poster,
        ),
        342,
      );
      // Never wider than the largest poster bucket.
      expect(
        detailDecodeWidth(
          logicalWidth: 900,
          dpr: 3,
          tier: DetailImageTier.poster,
        ),
        780,
      );
    });

    test('backdrop caps DPR at 2x', () {
      expect(
        detailDecodeWidth(
          logicalWidth: 390,
          dpr: 3,
          tier: DetailImageTier.backdrop,
        ),
        780,
      );
      expect(
        detailDecodeWidth(
          logicalWidth: 800,
          dpr: 2,
          tier: DetailImageTier.backdrop,
        ),
        1600,
      );
    });

    test('unknown geometry fails small, never huge', () {
      for (final bad in [0.0, -10.0, double.nan, double.infinity]) {
        expect(
          detailDecodeWidth(
            logicalWidth: bad,
            dpr: 3,
            tier: DetailImageTier.backdrop,
          ),
          780,
        );
      }
      expect(
        detailDecodeWidth(
          logicalWidth: 390,
          dpr: 0,
          tier: DetailImageTier.poster,
        ),
        500,
      );
    });
  });

  group('detailHeroDecodeSize', () {
    test('tall phone hero backdrop follows height, bucketed to 1920', () {
      final size = detailHeroDecodeSize(
        boxWidth: 390,
        boxHeight: 488,
        dpr: 3,
        tier: DetailImageTier.backdrop,
      );
      expect(size.width, 1920);
      expect(size.height, 1080);
    });

    test('small low-DPR phone decodes a smaller backdrop', () {
      final size = detailHeroDecodeSize(
        boxWidth: 360,
        boxHeight: 450,
        dpr: 1.5,
        tier: DetailImageTier.backdrop,
      );
      expect(size.width, 1280);
      expect(size.height, 720);
    });

    test('wide tablet hero backdrop follows width', () {
      final size = detailHeroDecodeSize(
        boxWidth: 1000,
        boxHeight: 360,
        dpr: 2,
        tier: DetailImageTier.backdrop,
      );
      expect(size.width, 1920);
    });

    test('poster fallback stays in the poster tier', () {
      final size = detailHeroDecodeSize(
        boxWidth: 390,
        boxHeight: 488,
        dpr: 3,
        tier: DetailImageTier.poster,
      );
      expect(size.width, 780);
      expect(size.height, greaterThan(size.width));
    });
  });

  group('detailTierArtUrl', () {
    const backdrop = 'https://image.tmdb.org/t/p/original/backdrop.jpg';
    const poster = 'https://image.tmdb.org/t/p/original/poster.jpg';

    test('backdrop asks for the derivative the screen needs', () {
      expect(
        detailTierArtUrl(backdrop, tier: DetailImageTier.backdrop, neededPx: 780),
        'https://image.tmdb.org/t/p/w780/backdrop.jpg',
      );
      expect(
        detailTierArtUrl(backdrop, tier: DetailImageTier.backdrop, neededPx: 1280),
        'https://image.tmdb.org/t/p/w1280/backdrop.jpg',
      );
      // Past w1280 TMDB only has original; decode stays bucketed.
      expect(
        detailTierArtUrl(backdrop, tier: DetailImageTier.backdrop, neededPx: 1920),
        backdrop,
      );
    });

    test('poster never asks past w780', () {
      expect(
        detailTierArtUrl(poster, tier: DetailImageTier.poster, neededPx: 342),
        'https://image.tmdb.org/t/p/w342/poster.jpg',
      );
      expect(
        detailTierArtUrl(poster, tier: DetailImageTier.poster, neededPx: 4000),
        'https://image.tmdb.org/t/p/w780/poster.jpg',
      );
    });

    test('non-TMDB art is untouched', () {
      const other = 'https://anime.example/cover.jpg';
      expect(
        detailTierArtUrl(other, tier: DetailImageTier.poster, neededPx: 342),
        other,
      );
      expect(
        detailTierArtUrl(other, tier: DetailImageTier.backdrop, neededPx: 780),
        other,
      );
    });

    test('hero URL combines decode size and derivative tier', () {
      expect(
        detailHeroArtUrl(
          backdrop,
          boxWidth: 360,
          boxHeight: 450,
          dpr: 1.5,
          tier: DetailImageTier.backdrop,
        ),
        'https://image.tmdb.org/t/p/w1280/backdrop.jpg',
      );
      expect(
        detailHeroArtUrl(
          poster,
          boxWidth: 390,
          boxHeight: 488,
          dpr: 3,
          tier: DetailImageTier.poster,
        ),
        'https://image.tmdb.org/t/p/w780/poster.jpg',
      );
    });
  });

  group('detailBlurPlaceholderUrl', () {
    test('TMDB art gets the tiny derivative per tier', () {
      expect(
        detailBlurPlaceholderUrl(
          'https://image.tmdb.org/t/p/original/backdrop.jpg',
          tier: DetailImageTier.backdrop,
        ),
        'https://image.tmdb.org/t/p/w300/backdrop.jpg',
      );
      expect(
        detailBlurPlaceholderUrl(
          'https://image.tmdb.org/t/p/w780/poster.jpg',
          tier: DetailImageTier.poster,
        ),
        'https://image.tmdb.org/t/p/w185/poster.jpg',
      );
    });

    test('non-TMDB art reuses its own URL (same host, same headers)', () {
      const other = 'https://anime.example/cover.jpg';
      expect(
        detailBlurPlaceholderUrl(other, tier: DetailImageTier.backdrop),
        other,
      );
    });
  });

  test('poster and backdrop disk tiers are separate stores', () {
    final poster = DetailImageCache.managerFor(DetailImageTier.poster);
    final backdrop = DetailImageCache.managerFor(DetailImageTier.backdrop);
    expect(identical(poster, backdrop), isFalse);
    // Same tier is the same store every time (stable cache identity).
    expect(
      identical(poster, DetailImageCache.managerFor(DetailImageTier.poster)),
      isTrue,
    );
    expect(
      identical(
        backdrop,
        DetailImageCache.managerFor(DetailImageTier.backdrop),
      ),
      isTrue,
    );
  });

  testWidgets('blur placeholder renders a blurred tiny image', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 390,
          height: 488,
          child: DetailBlurPlaceholder(
            url: WebUrl('https://image.tmdb.org/t/p/w1280/backdrop.jpg'),
            tier: DetailImageTier.backdrop,
          ),
        ),
      ),
    );
    expect(find.byType(ImageFiltered), findsOneWidget);
    final image = tester.widget<Image>(find.byType(Image));
    expect(image.fit, BoxFit.cover);
    final provider = image.image as ResizeImage;
    expect(provider.width, 64);
  });
}
