import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/echo/echo_crossfade.dart';
import 'package:hutatsu/core/echo/echo_gapless.dart';
import 'package:hutatsu/core/echo/echo_library.dart';

EchoCrossfadePlan? crossfade(double rate, {int positionSeconds = 100}) {
  return echoCrossfadePlan(
    fadeSeconds: 12,
    playing: true,
    position: Duration(seconds: positionSeconds),
    duration: const Duration(seconds: 110),
    rate: rate,
    sleepAtEndOfTrack: false,
    repeat: EchoRepeatMode.off,
    shuffle: false,
    index: 0,
    queueLength: 3,
    nextGated: false,
    nextPlayable: true,
  );
}

EchoGaplessPlan? gapless(double rate, {int positionSeconds = 100}) {
  return echoGaplessPlan(
    enabled: true,
    crossfadeSeconds: 0,
    playing: true,
    position: Duration(seconds: positionSeconds),
    duration: const Duration(seconds: 110),
    rate: rate,
    sleepAtEndOfTrack: false,
    repeat: EchoRepeatMode.off,
    shuffle: false,
    index: 0,
    queueLength: 3,
    nextGated: false,
    nextPlayable: true,
  );
}

void main() {
  group('pin118 echo plan rate di luar kontrak 0.5-2.0', () {
    test('rate ekstrem finite fail closed null, tidak throw', () {
      for (final rate in [1e308, 1e100, 3.0, 0.25, 1e-308]) {
        expect(crossfade(rate), isNull, reason: 'crossfade rate=$rate');
        expect(gapless(rate), isNull, reason: 'gapless rate=$rate');
      }
    });

    test('rate sah batas 0.5 dan 2.0 tetap berencana', () {
      expect(crossfade(2.0)?.nextIndex, 1);
      expect(crossfade(0.5, positionSeconds: 105)?.nextIndex, 1);
      expect(gapless(2.0)?.nextIndex, 1);
      expect(gapless(0.5)?.nextIndex, 1);
      expect(crossfade(1.0)?.fadeSeconds, 12);
    });
  });
}
