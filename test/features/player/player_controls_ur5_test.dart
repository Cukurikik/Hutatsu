import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/player/player_controls_ur5.dart';

void main() {
  group('playerControlsHeld (UR5 auto-hide)', () {
    test('playing bebas tidak ditahan', () {
      expect(
        playerControlsHeld(
          scrubbing: false,
          sheetOpen: false,
          playing: true,
          buffering: false,
        ),
        isFalse,
      );
    });
    test('scrub/sheet/jeda/buffering masing-masing menahan', () {
      for (final held in [
        (scrubbing: true, sheetOpen: false, playing: true, buffering: false),
        (scrubbing: false, sheetOpen: true, playing: true, buffering: false),
        (scrubbing: false, sheetOpen: false, playing: false, buffering: false),
        (scrubbing: false, sheetOpen: false, playing: true, buffering: true),
      ]) {
        expect(
          playerControlsHeld(
            scrubbing: held.scrubbing,
            sheetOpen: held.sheetOpen,
            playing: held.playing,
            buffering: held.buffering,
          ),
          isTrue,
        );
      }
    });
    test('jeda lama tetap 4 detik, cek ulang 1 detik', () {
      expect(kPlayerAutoHideDelay, const Duration(seconds: 4));
      expect(kPlayerAutoHideRecheck, const Duration(seconds: 1));
    });
  });

  group('seekPreviewBubbleWidth/Left (UR5 thumbnail seek)', () {
    test('trek lebar persis perilaku lama 168', () {
      expect(seekPreviewBubbleWidth(800), 168);
      expect(seekPreviewBubbleWidth(374), closeTo(168, 0.6));
    });
    test('trek sempit menyusut, lantai 112, tidak melebihi trek', () {
      expect(seekPreviewBubbleWidth(320), 144);
      expect(seekPreviewBubbleWidth(200), 112);
      expect(seekPreviewBubbleWidth(90), 90);
      expect(seekPreviewBubbleWidth(0), 168);
      expect(seekPreviewBubbleWidth(double.nan), 168);
    });
    test('bubble utuh di dalam trek di kedua ujung', () {
      expect(
        seekPreviewBubbleLeft(fraction: 0, trackWidth: 320, bubbleWidth: 144),
        0,
      );
      expect(
        seekPreviewBubbleLeft(fraction: 1, trackWidth: 320, bubbleWidth: 144),
        176,
      );
      expect(
        seekPreviewBubbleLeft(fraction: 0.5, trackWidth: 320, bubbleWidth: 144),
        88,
      );
      expect(
        seekPreviewBubbleLeft(fraction: 2, trackWidth: 100, bubbleWidth: 168),
        0,
      );
    });
  });

  group('seekDeltaLabel', () {
    test('maju/mundur/jam/kosong', () {
      expect(
        seekDeltaLabel(const Duration(seconds: 83), Duration.zero),
        '+1:23',
      );
      expect(
        seekDeltaLabel(Duration.zero, const Duration(seconds: 45)),
        '-0:45',
      );
      expect(
        seekDeltaLabel(const Duration(seconds: 3723), Duration.zero),
        '+1:02:03',
      );
      expect(
        seekDeltaLabel(
          const Duration(milliseconds: 400),
          Duration.zero,
        ),
        '',
      );
    });
  });
}
