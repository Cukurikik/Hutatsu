import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/power/wakelock_coordinator.dart';

void main() {
  group('WakelockCoordinator (P6)', () {
    test('platform toggles only on first acquire / last release', () async {
      final calls = <bool>[];
      final c = WakelockCoordinator(backend: (on) async => calls.add(on));
      final player = Object();
      final reader = Object();

      c.acquire(player);
      c.acquire(reader);
      c.acquire(player); // idempotent per owner
      await c.settled;
      expect(calls, [true]);
      expect(c.ownerCount, 2);
      expect(c.isHeld, isTrue);

      // Closing the reader must not drop keep-awake under the player.
      c.release(reader);
      await c.settled;
      expect(calls, [true]);
      expect(c.isHeld, isTrue);

      c.release(player);
      await c.settled;
      expect(calls, [true, false]);
      expect(c.isHeld, isFalse);
    });

    test('pause of one owner does not switch off another owner', () async {
      final calls = <bool>[];
      final c = WakelockCoordinator(backend: (on) async => calls.add(on));
      final player = Object();
      final reader = Object();

      c.setHeld(reader, true);
      c.setHeld(player, true);
      c.setHeld(player, false); // player paused, reader still open
      await c.settled;
      expect(calls, [true]);
      expect(c.isHeld, isTrue);

      c.setHeld(reader, false); // pref off / reader closed: last hold
      await c.settled;
      expect(calls, [true, false]);
    });

    test('release of an owner that never held is a no-op', () async {
      final calls = <bool>[];
      final c = WakelockCoordinator(backend: (on) async => calls.add(on));
      c.release(Object());
      c.setHeld(Object(), false);
      await c.settled;
      expect(calls, isEmpty);
      expect(c.isHeld, isFalse);
    });

    test('platform failure is best-effort and retried on next change',
        () async {
      var attempts = 0;
      final c = WakelockCoordinator(
        backend: (on) async {
          attempts++;
          if (attempts == 1) throw StateError('no channel');
        },
      );
      final a = Object();
      final b = Object();
      c.acquire(a);
      await c.settled;
      expect(attempts, 1);
      // The failed enable is not believed: the next owner change retries.
      c.acquire(b);
      await c.settled;
      expect(attempts, 2);
      c.release(a);
      c.release(b);
      await c.settled;
      expect(attempts, 3); // disable after successful enable
    });

    test('rapid acquire/release burst collapses in call order', () async {
      final calls = <bool>[];
      final c = WakelockCoordinator(backend: (on) async => calls.add(on));
      final a = Object();
      c.acquire(a);
      c.release(a);
      c.acquire(a);
      await c.settled;
      expect(c.isHeld, isTrue);
      expect(calls.last, isTrue);
    });
  });
}
