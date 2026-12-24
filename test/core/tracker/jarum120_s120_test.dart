// S120 jarum120: loginStartedAt int mentah dari box
// MAL/Simkl ke DateTime.fromMillisecondsSinceEpoch
// tanpa batas — raksasa/negatif throw RangeError tak
// tertangkap di _handleRedirect, masa-depan jauh
// memperpanjang jendela login 3 menit tanpa batas.
// Satu definisi trackerPendingSinceOrEpoch fail-closed.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/tracker/tracker_login_bridge.dart';

void main() {
  final now = DateTime.fromMillisecondsSinceEpoch(1766000000000);
  final epoch = DateTime.fromMillisecondsSinceEpoch(0);

  group('jarum120 loginStartedAt box tanpa batas', () {
    test('rusak/raksasa/masa-depan jauh jadi epoch fail-closed', () {
      for (final bad in <Object?>[
        null,
        '1766000000000',
        1766000000000.0,
        0,
        -1,
        -8640000000000001,
        8640000000000001,
        253402300799999,
        now.millisecondsSinceEpoch +
            trackerLoginWindow.inMilliseconds +
            1,
      ]) {
        expect(trackerPendingSinceOrEpoch(bad, now), epoch,
            reason: '$bad');
      }
    });

    test('penanda sah baru-baru ini utuh', () {
      final started = now.subtract(const Duration(minutes: 1));
      expect(
        trackerPendingSinceOrEpoch(
            started.millisecondsSinceEpoch, now),
        started,
      );
      expect(
        trackerPendingSinceOrEpoch(
            now.millisecondsSinceEpoch, now),
        now,
      );
    });
  });
}
