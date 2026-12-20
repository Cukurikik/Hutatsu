import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/player/gesture_math.dart';

void main() {
  const min = 60000;

  group('scrubSpanMs', () {
    test(
      'is a minute for an episode, 90s from half an hour, 2 min from an hour',
      () {
        expect(scrubSpanMs(25 * min), min); // a normal episode
        expect(scrubSpanMs(10 * min), min);
        expect(scrubSpanMs(30 * min), 90000);
        expect(scrubSpanMs(59 * min), 90000);
        expect(scrubSpanMs(60 * min), 2 * min);
        expect(scrubSpanMs(180 * min), 2 * min);
      },
    );

    test('never more than the video itself', () {
      expect(scrubSpanMs(30000), 30000);
      expect(scrubSpanMs(0), 0);
    });
  });

  group('scrubDeltaMs', () {
    test('a full-width swipe covers exactly the span', () {
      expect(scrubDeltaMs(1000, 1000, 25 * min), 60000);
      expect(scrubDeltaMs(-1000, 1000, 25 * min), -60000);
    });

    test('a small swipe is a small move', () {
      // 10% of the width on a 25 minute episode: 6 seconds, not minutes.
      expect(scrubDeltaMs(100, 1000, 25 * min), 6000);
    });

    test('nothing to scrub without a duration or width', () {
      expect(scrubDeltaMs(100, 1000, 0), 0);
      expect(scrubDeltaMs(100, 0, 25 * min), 0);
    });
  });

  group('slideDelta', () {
    test('a full height of travel moves brightness by 0.65 of its range', () {
      expect(slideDelta(400, 400, brightnessSlideHeights), closeTo(0.65, 1e-9));
      expect(slideDelta(40, 400, brightnessSlideHeights), closeTo(0.065, 1e-9));
    });

    test('dragging down lowers the value', () {
      expect(
        slideDelta(-40, 400, brightnessSlideHeights),
        closeTo(-0.065, 1e-9),
      );
    });

    test('volume needs twice the travel per slider unit (0-200% range)', () {
      expect(
        slideDelta(40, 400, volumeSlideHeights),
        closeTo(slideDelta(40, 400, brightnessSlideHeights) / 2, 1e-9),
      );
    });

    test('no height means no change', () {
      expect(slideDelta(40, 0, brightnessSlideHeights), 0);
    });
  });

  group('custom gestures (T1)', () {
    test('sensitivity parse falls back to normal on anything unknown', () {
      expect(GestureSensitivity.parse('low'), GestureSensitivity.low);
      expect(GestureSensitivity.parse('high'), GestureSensitivity.high);
      expect(GestureSensitivity.parse('normal'), GestureSensitivity.normal);
      expect(GestureSensitivity.parse(null), GestureSensitivity.normal);
      expect(GestureSensitivity.parse('turbo'), GestureSensitivity.normal);
      expect(GestureSensitivity.normal.factor, 1.0);
    });

    test('sides: left brightness by default, swapped on request', () {
      expect(
        dragIsBrightnessSide(x: 100, width: 1000, swapSides: false),
        isTrue,
      );
      expect(
        dragIsBrightnessSide(x: 900, width: 1000, swapSides: false),
        isFalse,
      );
      expect(
        dragIsBrightnessSide(x: 100, width: 1000, swapSides: true),
        isFalse,
      );
      expect(
        dragIsBrightnessSide(x: 900, width: 1000, swapSides: true),
        isTrue,
      );
      // Centre line belongs to the right half, as before.
      expect(
        dragIsBrightnessSide(x: 500, width: 1000, swapSides: false),
        isFalse,
      );
      expect(dragIsBrightnessSide(x: 0, width: 0, swapSides: false), isFalse);
    });

    test('allowed matrix: master, per-side and lock all gate', () {
      bool allowed({
        bool master = true,
        bool brightness = true,
        bool volume = true,
        bool isBrightness = true,
        bool locked = false,
      }) => verticalGestureAllowed(
        masterEnabled: master,
        brightnessEnabled: brightness,
        volumeEnabled: volume,
        isBrightness: isBrightness,
        locked: locked,
      );
      expect(allowed(), isTrue);
      expect(allowed(isBrightness: false), isTrue);
      expect(allowed(master: false), isFalse);
      expect(allowed(locked: true), isFalse);
      expect(allowed(locked: true, isBrightness: false), isFalse);
      expect(allowed(brightness: false), isFalse);
      expect(allowed(brightness: false, isBrightness: false), isTrue);
      expect(allowed(volume: false, isBrightness: false), isFalse);
      expect(allowed(volume: false), isTrue);
    });

    test('scaled deltas: normal is identity, low/high scale travel', () {
      final base = slideDelta(40, 400, brightnessSlideHeights);
      expect(
        slideDeltaScaled(
          40,
          400,
          brightnessSlideHeights,
          GestureSensitivity.normal,
        ),
        closeTo(base, 1e-12),
      );
      expect(
        slideDeltaScaled(
          40,
          400,
          brightnessSlideHeights,
          GestureSensitivity.low,
        ),
        closeTo(base * 0.6, 1e-12),
      );
      expect(
        slideDeltaScaled(
          40,
          400,
          brightnessSlideHeights,
          GestureSensitivity.high,
        ),
        closeTo(base * 1.5, 1e-12),
      );
      expect(
        scrubDeltaMsScaled(100, 1000, 25 * min, GestureSensitivity.normal),
        6000,
      );
      expect(
        scrubDeltaMsScaled(100, 1000, 25 * min, GestureSensitivity.low),
        3600,
      );
      expect(
        scrubDeltaMsScaled(100, 1000, 25 * min, GestureSensitivity.high),
        9000,
      );
      expect(
        scrubDeltaMsScaled(-100, 1000, 25 * min, GestureSensitivity.high),
        -9000,
      );
    });
  });
}
