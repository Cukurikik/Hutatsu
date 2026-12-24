import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/motion_tokens.dart';

void main() {
  group('siklus158 MotionTokens.resolve negative base', () {
    test('negative base collapses to zero, plain and weak device', () {
      const negative = Duration(milliseconds: -50);
      expect(
        MotionTokens.resolve(negative, reduceMotion: false),
        Duration.zero,
      );
      expect(
        MotionTokens.resolve(
          negative,
          reduceMotion: false,
          weakDevice: true,
        ),
        Duration.zero,
      );
      expect(
        MotionTokens.resolve(negative, reduceMotion: true),
        Duration.zero,
      );
    });

    test('legit tokens resolve exactly as before', () {
      expect(
        MotionTokens.resolve(MotionTokens.entrance, reduceMotion: false),
        MotionTokens.entrance,
      );
      expect(
        MotionTokens.resolve(
          MotionTokens.entrance,
          reduceMotion: false,
          weakDevice: true,
        ),
        MotionTokens.weakDeviceCap,
      );
      expect(
        MotionTokens.resolve(MotionTokens.micro, reduceMotion: false),
        MotionTokens.micro,
      );
      expect(
        MotionTokens.resolve(Duration.zero, reduceMotion: false),
        Duration.zero,
      );
      expect(
        MotionTokens.resolve(MotionTokens.hero, reduceMotion: true),
        Duration.zero,
      );
    });
  });
}
