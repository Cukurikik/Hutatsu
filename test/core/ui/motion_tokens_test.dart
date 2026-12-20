import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/image_fade.dart';
import 'package:hutatsu/core/ui/motion_tokens.dart';

void main() {
  group('MotionTokens.resolve', () {
    test('reduced motion is instant, never just shorter', () {
      for (final base in [
        MotionTokens.micro,
        MotionTokens.short,
        MotionTokens.imageFade,
        MotionTokens.medium,
        MotionTokens.entrance,
        MotionTokens.hero,
      ]) {
        expect(
          MotionTokens.resolve(base, reduceMotion: true),
          Duration.zero,
        );
        expect(
          MotionTokens.resolve(base, reduceMotion: true, weakDevice: true),
          Duration.zero,
        );
      }
    });

    test('weak device caps long durations, keeps short ones', () {
      expect(
        MotionTokens.resolve(
          MotionTokens.entrance,
          reduceMotion: false,
          weakDevice: true,
        ),
        MotionTokens.weakDeviceCap,
      );
      expect(
        MotionTokens.resolve(
          MotionTokens.hero,
          reduceMotion: false,
          weakDevice: true,
        ),
        MotionTokens.weakDeviceCap,
      );
      expect(
        MotionTokens.resolve(
          MotionTokens.micro,
          reduceMotion: false,
          weakDevice: true,
        ),
        MotionTokens.micro,
      );
    });

    test('normal device keeps the tuned timing unchanged', () {
      expect(
        MotionTokens.resolve(MotionTokens.entrance, reduceMotion: false),
        const Duration(milliseconds: 380),
      );
      expect(
        MotionTokens.resolve(MotionTokens.imageFade, reduceMotion: false),
        const Duration(milliseconds: 250),
      );
    });

    test('token ladder is strictly increasing', () {
      final ladder = [
        MotionTokens.micro,
        MotionTokens.short,
        MotionTokens.imageFade,
        MotionTokens.medium,
        MotionTokens.entrance,
        MotionTokens.hero,
      ];
      for (var i = 1; i < ladder.length; i++) {
        expect(ladder[i] > ladder[i - 1], isTrue);
      }
    });
  });

  group('MotionTokens.stagger', () {
    test('cascades across a screenful then wraps, capped', () {
      expect(
        MotionTokens.stagger(0, reduceMotion: false),
        Duration.zero,
      );
      expect(
        MotionTokens.stagger(1, reduceMotion: false),
        const Duration(milliseconds: 45),
      );
      expect(
        MotionTokens.stagger(7, reduceMotion: false),
        const Duration(milliseconds: 315),
      );
      expect(
        MotionTokens.stagger(8, reduceMotion: false),
        Duration.zero,
      );
      expect(
        MotionTokens.stagger(100, reduceMotion: false),
        const Duration(milliseconds: 180),
      );
    });

    test('reduced motion and weak device shrink the cascade', () {
      expect(MotionTokens.stagger(5, reduceMotion: true), Duration.zero);
      expect(
        MotionTokens.stagger(5, reduceMotion: false, weakDevice: true),
        const Duration(milliseconds: 100),
      );
      expect(MotionTokens.stagger(-3, reduceMotion: false), Duration.zero);
    });
  });

  group('gates', () {
    test('entrance needs toggle on, non-TV, and motion allowed', () {
      expect(
        MotionTokens.entranceAllowed(
          listAnimations: true,
          isTv: false,
          reduceMotion: false,
        ),
        isTrue,
      );
      expect(
        MotionTokens.entranceAllowed(
          listAnimations: false,
          isTv: false,
          reduceMotion: false,
        ),
        isFalse,
      );
      expect(
        MotionTokens.entranceAllowed(
          listAnimations: true,
          isTv: true,
          reduceMotion: false,
        ),
        isFalse,
      );
      // The system setting used to be ignored by the list entrance.
      expect(
        MotionTokens.entranceAllowed(
          listAnimations: true,
          isTv: false,
          reduceMotion: true,
        ),
        isFalse,
      );
    });

    test('parallax never runs reduced or on TV', () {
      expect(
        MotionTokens.parallaxAllowed(reduceMotion: false, isTv: false),
        isTrue,
      );
      expect(
        MotionTokens.parallaxAllowed(reduceMotion: true, isTv: false),
        isFalse,
      );
      expect(
        MotionTokens.parallaxAllowed(reduceMotion: false, isTv: true),
        isFalse,
      );
    });
  });

  group('imageFadeIn wiring', () {
    Future<Widget> pumpFade(
      WidgetTester tester, {
      required bool disableAnimations,
    }) async {
      late Widget built;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: disableAnimations),
            child: Builder(
              builder: (context) {
                built = imageFadeIn(
                  context,
                  const SizedBox(width: 10, height: 10),
                  0,
                  false,
                );
                return built;
              },
            ),
          ),
        ),
      );
      return built;
    }

    testWidgets('fades over the imageFade token normally', (tester) async {
      final fade =
          await pumpFade(tester, disableAnimations: false) as AnimatedOpacity;
      expect(fade.duration, MotionTokens.imageFade);
      expect(fade.curve, MotionTokens.fade);
    });

    testWidgets('reduced motion makes the fade instant', (tester) async {
      // HEAD motion system: reduced plan mounts no fade widget at all.
      final built = await pumpFade(tester, disableAnimations: true);
      expect(built, isA<SizedBox>());
    });
  });
}
