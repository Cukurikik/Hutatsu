import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/animation_prefs.dart';
import 'package:hutatsu/core/ui/image_fade.dart';
import 'package:hutatsu/core/ui/motion_system.dart';

Widget _host({
  required Widget child,
  bool disableAnimations = false,
}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: Scaffold(body: child),
    ),
  );
}

void main() {
  setUp(() => AnimationPrefs.listAnimations = true);
  tearDown(() => AnimationPrefs.listAnimations = true);

  group('motionPlanFor — one rule, every input reduces', () {
    test('all clear is full', () {
      expect(
        motionPlanFor(disableAnimations: false, listAnimations: true),
        MotionPlan.full,
      );
    });

    test('platform reduced motion reduces even with the toggle on', () {
      expect(
        motionPlanFor(disableAnimations: true, listAnimations: true),
        MotionPlan.reduced,
      );
    });

    test('Appearance toggle off reduces even without platform request', () {
      expect(
        motionPlanFor(disableAnimations: false, listAnimations: false),
        MotionPlan.reduced,
      );
    });

    test('TV reduces even with everything else on', () {
      expect(
        motionPlanFor(
          disableAnimations: false,
          listAnimations: true,
          isTv: true,
        ),
        MotionPlan.reduced,
      );
    });
  });

  group('tokens', () {
    test('durations keep the settled per-surface values, ordered', () {
      expect(MotionDurations.instant, Duration.zero);
      expect(MotionDurations.micro.inMilliseconds, 120);
      expect(MotionDurations.fast.inMilliseconds, 180);
      expect(MotionDurations.standard.inMilliseconds, 250);
      expect(MotionDurations.page.inMilliseconds, 300);
      expect(MotionDurations.reveal.inMilliseconds, 380);
      expect(MotionDurations.cinematic.inMilliseconds, 650);
      expect(MotionDurations.heroSlide.inMilliseconds, 750);
      expect(MotionDurations.staggerStep.inMilliseconds, 45);
    });

    test('reduced motion collapses any token to instant', () {
      expect(
        motionDuration(MotionDurations.page, MotionPlan.reduced),
        Duration.zero,
      );
      expect(
        motionDuration(MotionDurations.page, MotionPlan.full),
        MotionDurations.page,
      );
    });
  });

  group('parallax', () {
    test('full motion clamps offset and scales with distance', () {
      expect(parallaxForOffset(0.5, MotionPlan.full), 0.5);
      expect(parallaxForOffset(2, MotionPlan.full), 1);
      expect(parallaxForOffset(-2, MotionPlan.full), -1);
      expect(parallaxScaleForOffset(0, MotionPlan.full), 1);
      expect(parallaxScaleForOffset(1, MotionPlan.full), closeTo(0.94, 1e-9));
      expect(parallaxScaleForOffset(5, MotionPlan.full), closeTo(0.94, 1e-9));
    });

    test('reduced motion pins parallax and scale still', () {
      expect(parallaxForOffset(0.8, MotionPlan.reduced), 0);
      expect(parallaxScaleForOffset(0.8, MotionPlan.reduced), 1);
    });

    test('auto-advance only under full motion', () {
      expect(autoAdvanceAllowed(MotionPlan.full), isTrue);
      expect(autoAdvanceAllowed(MotionPlan.reduced), isFalse);
    });
  });

  group('posterHeroTag', () {
    test('surface and id both form the tag', () {
      expect(
        posterHeroTag(surface: 'home-rail', id: '42'),
        'poster:home-rail:42',
      );
      // Same title, another surface: no duplicate Hero tag.
      expect(
        posterHeroTag(surface: 'search', id: '42'),
        isNot(posterHeroTag(surface: 'home-rail', id: '42')),
      );
    });

    test('missing identity gets no flight, never a guessed tag', () {
      expect(posterHeroTag(surface: 'home-rail', id: null), isNull);
      expect(posterHeroTag(surface: 'home-rail', id: '  '), isNull);
      expect(posterHeroTag(surface: '', id: '42'), isNull);
    });
  });

  group('PosterHero', () {
    const poster = SizedBox(width: 60, height: 90, child: Text('poster'));

    testWidgets('full motion mounts a Hero with the tag', (tester) async {
      await tester.pumpWidget(
        _host(
          child: PosterHero(
            tag: posterHeroTag(surface: 'home-rail', id: '42'),
            child: poster,
          ),
        ),
      );
      expect(find.byType(Hero), findsOneWidget);
      expect(find.text('poster'), findsOneWidget);
    });

    testWidgets('reduced motion mounts no Hero at all', (tester) async {
      await tester.pumpWidget(
        _host(
          disableAnimations: true,
          child: PosterHero(
            tag: posterHeroTag(surface: 'home-rail', id: '42'),
            child: poster,
          ),
        ),
      );
      expect(find.byType(Hero), findsNothing);
      expect(find.text('poster'), findsOneWidget);
    });

    testWidgets('toggle off and TV and null tag all render plainly',
        (tester) async {
      AnimationPrefs.listAnimations = false;
      await tester.pumpWidget(
        _host(child: const PosterHero(tag: 'poster:x:1', child: poster)),
      );
      expect(find.byType(Hero), findsNothing);

      AnimationPrefs.listAnimations = true;
      await tester.pumpWidget(
        _host(
          child: const PosterHero(tag: 'poster:x:1', isTv: true, child: poster),
        ),
      );
      expect(find.byType(Hero), findsNothing);

      await tester.pumpWidget(
        _host(child: const PosterHero(tag: null, child: poster)),
      );
      expect(find.byType(Hero), findsNothing);
      expect(find.text('poster'), findsOneWidget);
    });

    testWidgets('flight runs between routes under full motion',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: GestureDetector(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const Scaffold(
                      body: PosterHero(
                        tag: 'poster:home-rail:42',
                        child: SizedBox(
                          width: 200,
                          height: 300,
                          child: Text('detail poster'),
                        ),
                      ),
                    ),
                  ),
                ),
                child: const PosterHero(
                  tag: 'poster:home-rail:42',
                  child: SizedBox(
                    width: 60,
                    height: 90,
                    child: Text('rail poster'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('rail poster'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      // Mid-flight the shuttle carries the source poster.
      expect(find.text('rail poster'), findsWidgets);
      await tester.pumpAndSettle();
      expect(find.text('detail poster'), findsOneWidget);
    });
  });

  group('imageFadeIn under the motion system', () {
    testWidgets('full motion fades a fresh decode in', (tester) async {
      await tester.pumpWidget(
        _host(
          child: Builder(
            builder: (context) =>
                imageFadeIn(context, const Text('art'), 1, false),
          ),
        ),
      );
      final fade = tester.widget<AnimatedOpacity>(
        find.byType(AnimatedOpacity),
      );
      expect(fade.duration, MotionDurations.standard);
      expect(fade.opacity, 1);
    });

    testWidgets('reduced motion shows the art instantly, no fade widget',
        (tester) async {
      await tester.pumpWidget(
        _host(
          disableAnimations: true,
          child: Builder(
            builder: (context) =>
                imageFadeIn(context, const Text('art'), 1, false),
          ),
        ),
      );
      expect(find.byType(AnimatedOpacity), findsNothing);
      expect(find.text('art'), findsOneWidget);
    });

    testWidgets('toggle off also shows the art instantly', (tester) async {
      AnimationPrefs.listAnimations = false;
      await tester.pumpWidget(
        _host(
          child: Builder(
            builder: (context) =>
                imageFadeIn(context, const Text('art'), 1, false),
          ),
        ),
      );
      expect(find.byType(AnimatedOpacity), findsNothing);
    });
  });
}
