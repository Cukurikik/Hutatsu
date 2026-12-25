import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/skip_service.dart';
import 'package:hutatsu/core/playback/tv_playback_helpers.dart';

SkipInterval iv(String type, int startS, int endS) => SkipInterval(
      start: Duration(seconds: startS),
      end: Duration(seconds: endS),
      type: type,
    );

void main() {
  group('siklus154 manual skip fail-closed', () {
    test('unknown type never surfaces as a manual pill', () {
      for (final type in ['preview', 'credits', '', '   ', 'opening']) {
        expect(activeSkipInterval([iv(type, 10, 30)], 15000), isNull,
            reason: 'type=$type');
      }
    });

    test('unknown interval does not shadow a known one behind it', () {
      final skips = [iv('preview', 10, 40), iv('op', 10, 30)];
      expect(activeSkipInterval(skips, 15000)?.type, 'op');
    });

    test('known types keep surfacing, case/padding-insensitive', () {
      for (final type in ['op', 'mixed-op', 'ed', 'mixed-ed', 'recap']) {
        expect(activeSkipInterval([iv(type, 10, 30)], 15000)?.type, type);
      }
      expect(activeSkipInterval([iv(' ED ', 10, 30)], 15000)?.type, ' ED ');
      expect(activeSkipInterval([iv('Mixed-Op', 10, 30)], 15000)?.type,
          'Mixed-Op');
    });

    test('manualSkipAt hideBeforeEnd preserves caller edge semantics', () {
      final skips = [iv('mixed-ed', 10, 30)];
      // Phone/TV-bar callers hide the pill in the last second.
      expect(
        manualSkipAt(skips, const Duration(seconds: 29),
            hideBeforeEnd: const Duration(seconds: 1)),
        isNull,
      );
      expect(
        manualSkipAt(skips, const Duration(milliseconds: 28999),
                hideBeforeEnd: const Duration(seconds: 1))
            ?.type,
        'mixed-ed',
      );
      // Remote/TV callers keep it to the exact end.
      expect(manualSkipAt(skips, const Duration(seconds: 29))?.type,
          'mixed-ed');
      expect(manualSkipAt(skips, const Duration(seconds: 30)), isNull);
      // A mixed ending is an ending on every pill surface.
      expect(isEndingSkip('mixed-ed'), isTrue);
      expect(skipLabel('mixed-ed'), 'Skip Ending');
      expect(isKnownSkipType('preview'), isFalse);
      expect(isKnownSkipType(' Recap '), isTrue);
    });

    test('end stays exclusive and outside stays null', () {
      expect(activeSkipInterval([iv('op', 10, 30)], 30000), isNull);
      expect(activeSkipInterval([iv('op', 10, 30)], 5000), isNull);
      expect(activeSkipInterval(const [], 15000), isNull);
    });
  });
}
