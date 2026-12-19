import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/player/tv_av_native_player.dart';

void main() {
  group('appleTvDanmakuPayload', () {
    test('off + gate closed: cannot enable, never display', () {
      final state = appleTvDanmakuPayload(
        optIn: false,
        canEnable: false,
        provenSafe: true,
        adultToggle: true,
      );
      expect(state['danmakuEnabled'], isFalse);
      expect(state['danmakuCanEnable'], isFalse);
      expect(state['danmakuDisplayAllowed'], isFalse);
    });

    test('off + gate open: may enable, still not displaying', () {
      final state = appleTvDanmakuPayload(
        optIn: false,
        canEnable: true,
        provenSafe: true,
        adultToggle: false,
      );
      expect(state['danmakuCanEnable'], isTrue);
      expect(state['danmakuDisplayAllowed'], isFalse);
    });

    test('on + identity gate closed (Kids/incognito): display hidden', () {
      final state = appleTvDanmakuPayload(
        optIn: true,
        canEnable: false,
        provenSafe: true,
        adultToggle: true,
      );
      // Opt-in stays reported on so the menu can still turn it off.
      expect(state['danmakuEnabled'], isTrue);
      expect(state['danmakuDisplayAllowed'], isFalse);
    });

    test('on + gate open + proven-safe title: display allowed', () {
      final state = appleTvDanmakuPayload(
        optIn: true,
        canEnable: true,
        provenSafe: true,
        adultToggle: false,
      );
      expect(state['danmakuDisplayAllowed'], isTrue);
    });

    test('on + unproven title needs the 18+ toggle', () {
      expect(
        appleTvDanmakuPayload(
          optIn: true,
          canEnable: true,
          provenSafe: false,
          adultToggle: false,
        )['danmakuDisplayAllowed'],
        isFalse,
      );
      expect(
        appleTvDanmakuPayload(
          optIn: true,
          canEnable: true,
          provenSafe: false,
          adultToggle: true,
        )['danmakuDisplayAllowed'],
        isTrue,
      );
    });
  });

  group('TvAvNativePlayer.handleDanmakuToggle', () {
    test('no prefs/profile registered: fail-closed, no crash', () async {
      final state = await TvAvNativePlayer.handleDanmakuToggle();
      expect(state['danmakuEnabled'], isFalse);
      expect(state['danmakuCanEnable'], isFalse);
      expect(state['danmakuDisplayAllowed'], isFalse);
    });
  });
}
