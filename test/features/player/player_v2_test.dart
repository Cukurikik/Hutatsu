import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/player/player_ab_repeat.dart';
import 'package:hutatsu/features/player/player_audio_eq.dart';
import 'package:hutatsu/features/player/player_controls_config.dart';
import 'package:hutatsu/features/player/player_speed.dart';
import 'package:hutatsu/features/player/player_v2_sheets.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  group('AbRepeat', () {
    const dur = Duration(minutes: 24);
    test('three-tap cycle arms, loops, counts', () {
      var ab = AbRepeat.off.setStart(const Duration(minutes: 1), 3,
          duration: dur);
      expect(ab.phase, AbRepeatPhase.aSet);
      ab = ab.setEnd(const Duration(minutes: 2), 3, duration: dur);
      expect(ab.isActive, isTrue);
      expect(ab.length, const Duration(minutes: 1));
      expect(
        ab.loopTarget(const Duration(minutes: 1, seconds: 59), 3,
            playing: true),
        isNull,
      );
      expect(
        ab.loopTarget(const Duration(minutes: 2), 3, playing: true),
        const Duration(minutes: 1),
      );
      expect(ab.countedLoop().loops, 1);
    });

    test('fail-closed: wrong episode, paused, tiny/huge gap, past end', () {
      final armed = AbRepeat.off
          .setStart(const Duration(minutes: 1), 3, duration: dur)
          .setEnd(const Duration(minutes: 2), 3, duration: dur);
      expect(
        armed.loopTarget(const Duration(minutes: 5), 4, playing: true),
        isNull,
      );
      expect(
        armed.loopTarget(const Duration(minutes: 5), 3, playing: false),
        isNull,
      );
      expect(armed.forEpisode(4), AbRepeat.off);
      final a = AbRepeat.off.setStart(const Duration(minutes: 1), 3);
      // Gap under 1s rejected, state unchanged.
      expect(
        a.setEnd(const Duration(minutes: 1, milliseconds: 500), 3).phase,
        AbRepeatPhase.aSet,
      );
      // Gap over 30min rejected.
      expect(
        a.setEnd(const Duration(minutes: 40), 3).phase,
        AbRepeatPhase.aSet,
      );
      // B past duration clamps to duration when the gap stays valid.
      final clamped = a.setEnd(const Duration(minutes: 30), 3, duration: dur);
      expect(clamped.end, dur);
      // A at/after duration rejected.
      expect(
        AbRepeat.off.setStart(dur, 3, duration: dur),
        AbRepeat.off,
      );
      // setEnd without A is a no-op.
      expect(AbRepeat.off.setEnd(const Duration(minutes: 2), 3), AbRepeat.off);
    });

    test('tap before A restarts A; far seek disarms instead of looping', () {
      final a = AbRepeat.off.setStart(const Duration(minutes: 5), 3);
      final restarted = a.setEnd(const Duration(minutes: 2), 3);
      expect(restarted.phase, AbRepeatPhase.aSet);
      expect(restarted.start, const Duration(minutes: 2));
      final armed = AbRepeat.off
          .setStart(const Duration(minutes: 1), 3, duration: dur)
          .setEnd(const Duration(minutes: 2), 3, duration: dur);
      // Within tolerance: still loops.
      expect(
        armed.loopTarget(const Duration(minutes: 2, seconds: 4), 3,
            playing: true),
        const Duration(minutes: 1),
      );
      // Far past B: deliberate seek, no loop, disarm.
      expect(
        armed.loopTarget(const Duration(minutes: 10), 3, playing: true),
        isNull,
      );
      expect(armed.shouldDisarm(const Duration(minutes: 10), 3), isTrue);
      expect(armed.shouldDisarm(const Duration(minutes: 10), 4), isFalse);
    });

    test('marker fractions', () {
      final ab = AbRepeat.off
          .setStart(const Duration(minutes: 6), 0, duration: dur)
          .setEnd(const Duration(minutes: 12), 0, duration: dur);
      expect(ab.markerFractions(dur), [0.25, 0.5]);
      expect(AbRepeat.off.markerFractions(dur), isEmpty);
      expect(ab.markerFractions(Duration.zero), isEmpty);
    });
  });

  group('Audio EQ', () {
    test('flat gains emit no filter (untouched chain unchanged)', () {
      expect(eqFilterChain(const []), '');
      expect(eqFilterChain(kEqPresets.first.gains), '');
      expect(eqIsFlat(const [0, 0, 0]), isTrue);
    });

    test('chain emits only non-zero bands, sanitised', () {
      final chain = eqFilterChain([6, 0, 0, 0, 0, 2.5, 0, 0, 0, 99]);
      expect(
        chain,
        'lavfi=[equalizer=f=31:width_type=o:width=1:g=6],'
        'lavfi=[equalizer=f=1000:width_type=o:width=1:g=2.5],'
        'lavfi=[equalizer=f=16000:width_type=o:width=1:g=12]',
      );
    });

    test('sanitise clamps, quantizes, kills non-finite', () {
      expect(sanitiseEqGain(double.nan), 0);
      expect(sanitiseEqGain(double.infinity), 0);
      expect(sanitiseEqGain(20), 12);
      expect(sanitiseEqGain(-20), -12);
      expect(sanitiseEqGain(1.26), 1.5);
      expect(sanitiseEqGains([1]).length, 10);
      expect(sanitiseEqGains(List.filled(20, 1)).length, 10);
    });

    test('presets, custom detection, encode/decode round-trip', () {
      expect(eqPresetIdFor(kEqPresets[1].gains), 'bass');
      expect(eqPresetIdFor([1, 0, 0, 0, 0, 0, 0, 0, 0, 0]), 'custom');
      expect(eqPresetById('nope'), isNull);
      final gains = [6.0, 5.0, 4.0, 2.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0];
      expect(decodeEqGains(encodeEqGains(gains)), gains);
      expect(eqIsFlat(decodeEqGains('garbage')), isTrue);
      expect(eqIsFlat(decodeEqGains(null)), isTrue);
      expect(eqIsFlat(decodeEqGains('1,x,2')), isTrue);
    });
  });

  group('Fine speed', () {
    test('quantize clamps and steps', () {
      expect(quantizeSpeed(1.13), 1.15);
      expect(quantizeSpeed(0.1), kSpeedSliderMin);
      expect(quantizeSpeed(9), kSpeedSliderMax);
      expect(quantizeSpeed(double.nan), 1.0);
      expect(quantizeSpeed(1.0), 1.0);
    });

    test('format trims zeros', () {
      expect(formatSpeed(1.25), '1.25×');
      expect(formatSpeed(0.5), '0.5×');
      expect(formatSpeed(2), '2×');
      expect(formatSpeed(1.15), '1.15×');
    });
  });

  group('Controls config', () {
    test('eq and abRepeat exist and default to Hidden', () {
      expect(controlById(const EntityId('eq')), isNotNull);
      expect(controlById(const EntityId('abRepeat')), isNotNull);
      expect(PlayerControlsConfig.defaults.hidden, contains('eq'));
      expect(PlayerControlsConfig.defaults.hidden, contains('abRepeat'));
      // A saved layout from before Player v2 sanitises unchanged.
      final old = PlayerControlsConfig.defaults.sanitised();
      expect(old.left, PlayerControlsConfig.defaultLeft);
    });
  });

  group('SpeedSheet widget', () {
    testWidgets('shows presets and fine slider, chip tap selects',
        (tester) async {
      double? picked;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SpeedSheet(
              currentRate: 1.0,
              onSelect: (r) => picked = r,
            ),
          ),
        ),
      );
      expect(find.text('Playback Speed'), findsOneWidget);
      expect(find.text('Fine speed'), findsOneWidget);
      expect(find.byType(Slider), findsOneWidget);
      await tester.tap(find.text('1.5x'));
      expect(picked, 1.5);
    });
  });
}
