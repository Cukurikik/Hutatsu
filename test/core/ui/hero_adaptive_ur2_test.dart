import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/featured_carousel.dart';
import 'package:hutatsu/core/ui/featured_hero.dart';

/// UR2: hero adaptif per tinggi layar, CTA tidak bersaing.
void main() {
  test('normal portrait phones keep the tuned height exactly', () {
    expect(heroHeightForSize(const Size(400, 872.7)), closeTo(480, 1));
    expect(heroHeightForSize(const Size(400, 640)), closeTo(352, 1));
    expect(heroHeightForSize(const Size(400, 500)), kHeroHeightMin);
    expect(heroHeightForSize(const Size(800, 1400)), kHeroHeightMax);
  });

  test('very short screens never let the hero swallow the page', () {
    for (final h in [320.0, 360.0, 400.0, 436.0]) {
      final hero = heroHeightForSize(Size(800, h));
      expect(hero, lessThanOrEqualTo(h * 0.78), reason: 'h=$h');
      expect(hero, lessThan(h), reason: 'h=$h must leave page visible');
    }
    expect(heroHeightForSize(const Size(800, 400)), closeTo(312, 0.1));
  });

  test('large text grows the hero a little, capped', () {
    final base = heroHeightForSize(const Size(400, 800));
    final big = heroHeightForSize(const Size(400, 800), textScale: 1.6);
    expect(big, greaterThan(base));
    expect(big - base, lessThanOrEqualTo(48));
    final huge = heroHeightForSize(const Size(400, 800), textScale: 3);
    expect(huge, lessThanOrEqualTo(800 * 0.62));
    // Short screen cap still wins over text growth.
    expect(
      heroHeightForSize(const Size(800, 400), textScale: 2),
      lessThanOrEqualTo(400 * 0.78),
    );
  });

  test('density is compact only on short screens', () {
    expect(heroDensityForSize(const Size(400, 800)), HeroDensity.regular);
    expect(heroDensityForSize(const Size(800, 400)), HeroDensity.compact);
    expect(heroCompactForSize(const Size(800, 400)), isTrue);
    expect(heroCompactForSize(const Size(400, 800)), isFalse);
  });

  testWidgets('compact hero: CTA row fits, title one line, no overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: heroHeightForSize(const Size(360, 400)),
            child: FeaturedHero(
              item: MediaItem(
                id: EntityId('1'),
                title: 'Judul Sangat Panjang Sekali Yang Biasanya Dua Baris',
                url: WebUrl('https://example.com/1'),
                type: ProviderType.anime,
                sourceId: SourceId('test'),
              ),
              inList: false,
              onPlay: () {},
              onInfo: () {},
              onToggleList: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Play'), findsOneWidget);
    final title = tester.widget<Text>(
      find.text('Judul Sangat Panjang Sekali Yang Biasanya Dua Baris'),
    );
    expect(title.maxLines, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('regular hero keeps two-line title', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 495,
            child: FeaturedHero(
              item: MediaItem(
                id: EntityId('2'),
                title: 'Judul Panjang',
                url: WebUrl('https://example.com/2'),
                type: ProviderType.anime,
                sourceId: SourceId('test'),
              ),
              inList: true,
              onPlay: () {},
              onInfo: () {},
              onToggleList: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.widget<Text>(find.text('Judul Panjang')).maxLines, 2);
    expect(find.text('Play'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

