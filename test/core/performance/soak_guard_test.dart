import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/lifecycle/disposable_scope.dart';
import 'package:hutatsu/core/performance/soak_guard.dart';

const int mib = 1024 * 1024;

SoakGuard guardWith(List<(int minutes, int rssMiB)> points) {
  final guard = SoakGuard(minInterval: const Duration(seconds: 1));
  for (final (minutes, rss) in points) {
    guard.record(
      SoakSample(elapsed: Duration(minutes: minutes), rssBytes: rss * mib),
    );
  }
  return guard;
}

void main() {
  group('SoakGuard verdicts', () {
    test('warm-up span is insufficient even when growing fast', () {
      final guard = guardWith([(0, 100), (10, 160), (20, 220)]);
      expect(guard.verdict, SoakVerdict.insufficient);
    });

    test('flat long session is stable', () {
      final guard = guardWith([
        for (var h = 0; h <= 8; h++) (h * 60, 200 + (h.isEven ? 2 : -2)),
      ]);
      expect(guard.verdict, SoakVerdict.stable);
      expect(guard.slopeBytesPerHour!.abs(), lessThan(2 * mib));
    });

    test('sustained monotonic growth is leak-suspected', () {
      // +40 MiB/hour for 4 hours, every step up: undisposed shape.
      final guard = guardWith([
        for (var i = 0; i <= 16; i++) (i * 15, 200 + i * 10),
      ]);
      expect(guard.verdict, SoakVerdict.leakSuspected);
      expect(guard.monotonicFraction, 1.0);
      expect(guard.growthBytes, 160 * mib);
    });

    test('steep but sawtooth growth is growing, not leak', () {
      // Slope above the leak line but half the steps fall
      // (cache churn), so shape alone must keep it at growing.
      final guard = guardWith([
        (0, 200), (30, 300), (60, 240), (90, 340), (120, 280),
        (150, 380), (180, 320), (210, 420), (240, 360),
      ]);
      expect(guard.verdict, SoakVerdict.growing);
      expect(guard.monotonicFraction, lessThan(0.7));
    });

    test('steep slope with tiny total growth stays stable', () {
      final guard = guardWith([(0, 200), (15, 205), (30, 210), (45, 212)]);
      expect(guard.verdict, SoakVerdict.stable);
    });

    test('zero-RSS samples never fake a slope', () {
      final guard = SoakGuard(minInterval: const Duration(seconds: 1));
      for (var h = 0; h <= 4; h++) {
        guard.record(SoakSample(elapsed: Duration(hours: h), rssBytes: 0));
      }
      expect(guard.slopeBytesPerHour, isNull);
      expect(guard.verdict, SoakVerdict.insufficient);
    });
  });

  group('SoakGuard bounds', () {
    test('ring is bounded and drops the oldest samples', () {
      final guard = SoakGuard(
        maxSamples: 8,
        minInterval: const Duration(seconds: 1),
      );
      for (var i = 0; i < 100; i++) {
        guard.record(
          SoakSample(elapsed: Duration(minutes: i), rssBytes: 100 * mib),
        );
      }
      expect(guard.sampleCount, 8);
      expect(guard.span, const Duration(minutes: 7));
    });

    test('throttle and out-of-order samples are rejected', () {
      final guard = SoakGuard();
      expect(
        guard.record(
          const SoakSample(elapsed: Duration.zero, rssBytes: 100 * mib),
        ),
        isTrue,
      );
      expect(
        guard.record(
          const SoakSample(
            elapsed: Duration(seconds: 30),
            rssBytes: 101 * mib,
          ),
        ),
        isFalse,
      );
      expect(
        guard.record(
          const SoakSample(elapsed: Duration(minutes: -5), rssBytes: 99 * mib),
        ),
        isFalse,
      );
      expect(guard.sampleCount, 1);
    });

    test('resource growth is tracked separately from RSS', () {
      final guard = SoakGuard(minInterval: const Duration(seconds: 1));
      guard.record(
        const SoakSample(
          elapsed: Duration.zero,
          rssBytes: 200 * mib,
          activeResources: 12,
        ),
      );
      guard.record(
        const SoakSample(
          elapsed: Duration(hours: 3),
          rssBytes: 201 * mib,
          activeResources: 47,
        ),
      );
      expect(guard.resourceGrowth, 35);
      expect(guard.summary()['resourceGrowth'], 35);
      expect(guard.summary()['verdict'], 'stable');
    });

    test('summary carries numbers only, no content fields', () {
      final guard = guardWith([(0, 200), (60, 240), (120, 280)]);
      expect(
        guard.summary().keys,
        containsAll(<String>[
          'samples', 'spanMinutes', 'growthMiB', 'slopeMiBPerHour',
          'monotonic', 'resourceGrowth', 'verdict',
        ]),
      );
      expect(guard.summary().length, 7);
    });
  });

  group('long-session churn soak', () {
    test('8h of session churn leaves no registered resources behind', () {
      // Simulate player/reader/Echo sessions opening and closing
      // for 8 hours: each session registers cleanups in a
      // DisposableScope and disposes it. The guard samples hourly;
      // a healthy run ends with zero live resources and a stable
      // verdict, which is the shape the device soak must reproduce.
      final guard = SoakGuard(minInterval: const Duration(seconds: 1));
      var live = 0;
      var disposed = 0;
      for (var hour = 0; hour <= 8; hour++) {
        for (var session = 0; session < 60; session++) {
          final scope = DisposableScope();
          for (var r = 0; r < 5; r++) {
            live++;
            scope.addDisposable(() {
              live--;
              disposed++;
            });
          }
          scope.dispose();
          // Idempotent: a second dispose must not double-release.
          scope.dispose();
        }
        guard.record(
          SoakSample(
            elapsed: Duration(hours: hour),
            rssBytes: (200 + (hour.isEven ? 1 : -1)) * mib,
            activeResources: live,
          ),
        );
      }
      expect(live, 0);
      expect(disposed, 9 * 60 * 5);
      expect(guard.resourceGrowth, 0);
      expect(guard.verdict, SoakVerdict.stable);
    });

    test('undisposed sessions are visible as resource growth', () {
      final guard = SoakGuard(minInterval: const Duration(seconds: 1));
      var live = 0;
      for (var hour = 0; hour <= 4; hour++) {
        // The leak shape: sessions register and never dispose.
        live += 10;
        guard.record(
          SoakSample(
            elapsed: Duration(hours: hour),
            rssBytes: (200 + hour * 40) * mib,
            activeResources: live,
          ),
        );
      }
      expect(guard.resourceGrowth, 40);
      expect(guard.verdict, SoakVerdict.leakSuspected);
    });
  });
}
