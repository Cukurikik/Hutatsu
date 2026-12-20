import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/animation_prefs.dart';
import 'package:hutatsu/core/ui/motion_system.dart';
import 'package:hutatsu/core/ui/reveal_item.dart';
import 'package:visibility_detector/visibility_detector.dart';

MotionPolicy _policy({
  bool disable = false,
  bool list = true,
  bool tv = false,
}) => MotionPolicy.resolve(
  disableAnimations: disable,
  listAnimations: list,
  isTv: tv,
);

Widget _host(Widget child, {bool disableAnimations = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: disableAnimations),
    child: Scaffold(body: child),
  ),
);

void main() {
  setUp(() => AnimationPrefs.listAnimations = true);
  tearDown(() => AnimationPrefs.listAnimations = true);

  group('MotionDurations keep the values surfaces already used', () {
    test('token values', () {
      expect(MotionDurations.press, const Duration(milliseconds: 120));
      expect(MotionDurations.standard, const Duration(milliseconds: 250));
      expect(MotionDurations.switcher, const Duration(milliseconds: 300));
      expect(MotionDurations.detailPage, const Duration(milliseconds: 350));
      expect(MotionDurations.pageReverse, const Duration(milliseconds: 220));
      expect(MotionDurations.reveal, const Duration(milliseconds: 380));
      expect(MotionDurations.carouselPeriod, const Duration(seconds: 5));
    });
  });

  group('MotionPolicy matrix', () {
    test('phone, motion on: everything allowed', () {
      final p = _policy();
      expect(p.animate, isTrue);
      expect(p.parallaxAllowed, isTrue);
      expect(p.kenBurnsAllowed, isTrue);
      expect(p.autoAdvanceAllowed, isTrue);
      expect(p.sharedElementAllowed, isTrue);
      expect(p.duration(MotionDurations.standard), MotionDurations.standard);
      expect(p.imageFade, MotionDurations.standard);
      expect(p.pressScale(true), 0.97);
      expect(p.carouselScale(1), closeTo(0.94, 0.001));
      expect(p.parallaxOffset(2), 1.0);
    });

    test('OS reduced motion: no decorative motion, no timed rotation', () {
      final p = _policy(disable: true);
      expect(p.reduced, isTrue);
      expect(p.animate, isFalse);
      expect(p.parallaxAllowed, isFalse);
      expect(p.autoAdvanceAllowed, isFalse);
      expect(p.sharedElementAllowed, isFalse);
      expect(p.duration(MotionDurations.standard), Duration.zero);
      expect(p.imageFade, Duration.zero);
      expect(p.pressScale(true), 1.0);
      expect(p.carouselScale(1), 1.0);
      expect(p.parallaxOffset(0.5), 0);
    });

    test('in-app toggle off is reduced motion too', () {
      expect(_policy(list: false).reduced, isTrue);
      expect(_policy(list: false).autoAdvanceAllowed, isFalse);
    });

    test('weak TV: parallax/ken-burns/flight/fade off, rotation kept', () {
      final p = _policy(tv: true);
      expect(p.reduced, isFalse);
      expect(p.parallaxAllowed, isFalse);
      expect(p.kenBurnsAllowed, isFalse);
      expect(p.sharedElementAllowed, isFalse);
      expect(p.imageFade, Duration.zero);
      expect(p.autoAdvanceAllowed, isTrue);
      expect(p.carouselScale(0.5), 1.0);
      expect(p.parallaxOffset(-0.5), 0);
    });
  });

  group('posterHeroTag', () {
    const item = MediaItem(
      id: EntityId('42'),
      title: 'T',
      url: WebUrl(''),
      sourceId: SourceId('anilist'),
      type: ProviderType.anime,
    );
    test('source + id, null without identity', () {
      expect(posterHeroTagForItem(item), 'poster:anilist:42');
      expect(posterHeroTagForItem(null), isNull);
      expect(
        posterHeroTagForItem(
          const MediaItem(
            id: EntityId(''),
            title: 'T',
            url: WebUrl(''),
            sourceId: SourceId('anilist'),
            type: ProviderType.anime,
          ),
        ),
        isNull,
      );
    });
  });

  group('SharedPoster', () {
    testWidgets('duplicate tag in one route: one Hero, no throw', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const Column(
            children: [
              SharedPoster(tag: 'poster:x:1', child: Text('a')),
              SharedPoster(tag: 'poster:x:1', child: Text('b')),
              SharedPoster(tag: null, child: Text('c')),
            ],
          ),
        ),
      );
      expect(find.byType(Hero), findsOneWidget);
      expect(find.text('b'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(SharedPoster.claimCountForTest, 0);
    });

    testWidgets('reduced motion renders plain, claims nothing', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const SharedPoster(tag: 'poster:x:2', child: Text('a')),
          disableAnimations: true,
        ),
      );
      expect(find.byType(Hero), findsNothing);
      expect(SharedPoster.claimCountForTest, 0);
    });

    testWidgets('flight pairs card route with detail route', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: GestureDetector(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const Scaffold(
                      body: SharedPoster(
                        tag: 'poster:x:3',
                        child: SizedBox(width: 300, height: 200),
                      ),
                    ),
                  ),
                ),
                child: const SharedPoster(
                  tag: 'poster:x:3',
                  child: SizedBox(width: 100, height: 150),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byType(GestureDetector));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(find.byType(Hero), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('RevealItem under OS reduced motion mounts no detector', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const RevealItem(index: 0, child: Text('card')),
        disableAnimations: true,
      ),
    );
    expect(find.text('card'), findsOneWidget);
    expect(find.byType(VisibilityDetector), findsNothing);
  });
}
