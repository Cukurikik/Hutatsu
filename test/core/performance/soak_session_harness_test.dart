import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/performance/soak_session_harness.dart';

const _mib = 1024 * 1024;

/// Session whose dispose forgets everything: the leak shape a player
/// or Echo teardown bug would take.
final class _LeakySession implements SoakSession {
  @override
  int get liveResources => 3;

  @override
  Future<void> dispose() async {}
}

void main() {
  group('SoakSessionHarness', () {
    late DateTime now;
    late int globalLive;
    late int rss;

    setUp(() {
      now = DateTime.utc(2026, 12, 20);
      globalLive = 0;
      rss = 200 * _mib;
    });

    SoakSessionHarness harness({
      required SoakSessionFactory factory,
      SoakHarnessConfig config = const SoakHarnessConfig(),
      SoakRssSampler? rssSampler,
    }) {
      return SoakSessionHarness(
        factory: factory,
        clock: () => now,
        sleeper: (hold) async {
          now = now.add(hold);
        },
        rssSampler: rssSampler ?? () => rss,
        config: config,
      );
    }

    Future<SoakSession> trackedFactory(
      SoakSessionKind kind,
      int cycle,
    ) async {
      final session = SoakTrackedSession(kind);
      for (var i = 0; i < 5; i++) {
        globalLive++;
        session.track(() {
          globalLive--;
        });
      }
      return session;
    }

    test('8-hour churn: 480 sessions rotate kinds, live returns to 0',
        () async {
      final report = await harness(factory: trackedFactory).run();

      expect(report.cyclesCompleted, 480);
      expect(report.duration, const Duration(hours: 8));
      for (final kind in SoakSessionKind.values) {
        expect(report.openedByKind[kind], 160, reason: '$kind opened');
        expect(report.closedCleanByKind[kind], 160, reason: '$kind clean');
      }
      expect(report.leakedSessions, 0);
      expect(report.disposeFailures, 0);
      expect(report.peakLiveResources, 5);
      expect(globalLive, 0);
      expect(report.verdict, SoakVerdict.stable);
      expect(report.samplesRetained, lessThanOrEqualTo(1440));
      expect(report.summary()['leakedSessions'], 0); expect(report.summary().length, 9);
    });

    test('leaking Echo session is proven and aborts the run early',
        () async {
      final report = await harness(
        factory: (kind, cycle) async {
          if (kind == SoakSessionKind.echo && cycle > 30) {
            return _LeakySession();
          }
          return trackedFactory(kind, cycle);
        },
      ).run();

      expect(report.leakedSessions, 1);
      expect(report.abortedEarly, isTrue);
      expect(report.cyclesCompleted, lessThan(480));
      expect(report.verdict, SoakVerdict.leakSuspected);
    });

    test('abortOnLeak off counts every leak exactly', () async {
      final report = await harness(
        factory: (kind, cycle) async {
          if (cycle % 10 == 9) return _LeakySession();
          return trackedFactory(kind, cycle);
        },
        config: const SoakHarnessConfig(cycles: 100, abortOnLeak: false),
      ).run();

      expect(report.cyclesCompleted, 100);
      expect(report.leakedSessions, 10);
      expect(report.abortedEarly, isFalse);
      expect(report.verdict, SoakVerdict.leakSuspected);
    });

    test('monotonic RSS climb is leak-suspected despite clean sessions',
        () async {
      // +1 MiB per one-minute hold = 60 MiB/hour, every step rising.
      final report = await harness(
        factory: trackedFactory,
        config: const SoakHarnessConfig(cycles: 120),
        rssSampler: () {
          final current = rss;
          rss += _mib;
          return current;
        },
      ).run();

      expect(report.leakedSessions, 0);
      expect(report.rssSlopeBytesPerHour, greaterThan(32 * _mib));
      expect(report.rssMonotonicFraction, greaterThan(0.9));
      expect(report.verdict, SoakVerdict.leakSuspected);
    });

    test('sawtooth RSS with positive slope stays stable', () async {
      // Alternating +12/-10 MiB: net slope above the leak line, but
      // only half the steps rise, so shape alone holds the verdict.
      var step = 0;
      final report = await harness(
        factory: trackedFactory,
        config: const SoakHarnessConfig(cycles: 120),
        rssSampler: () {
          final current = rss;
          rss += step.isEven ? 12 * _mib : -10 * _mib;
          step++;
          return current;
        },
      ).run();

      expect(report.rssSlopeBytesPerHour, greaterThan(32 * _mib));
      expect(report.rssMonotonicFraction, lessThan(0.7));
      expect(report.verdict, SoakVerdict.stable);
    });

    test('throwing teardown is surfaced, rest still cleaned', () async {
      final report = await harness(
        factory: (kind, cycle) async {
          final session = SoakTrackedSession(kind);
          globalLive++;
          session.track(() {
            globalLive--;
            throw StateError('teardown broke');
          });
          globalLive++;
          session.track(() {
            globalLive--;
          });
          return session;
        },
        config: const SoakHarnessConfig(cycles: 60),
      ).run();

      expect(report.disposeFailures, 60);
      expect(report.leakedSessions, 0);
      expect(globalLive, 0);
      expect(report.verdict, SoakVerdict.leakSuspected);
    });

    test('sessions that fail to open are not counted as leaks', () async {
      final report = await harness(
        factory: (kind, cycle) async {
          if (cycle % 3 == 2) throw StateError('source unavailable');
          return trackedFactory(kind, cycle);
        },
        config: const SoakHarnessConfig(cycles: 90),
      ).run();

      expect(report.cyclesFailedToOpen, 30);
      expect(report.leakedSessions, 0);
      expect(globalLive, 0);
      expect(report.verdict, SoakVerdict.stable);
    });

    test('short run is insufficient, unknown RSS cannot fake stable',
        () async {
      final short = await harness(
        factory: trackedFactory,
        config: const SoakHarnessConfig(cycles: 10),
      ).run();
      expect(short.verdict, SoakVerdict.insufficient);

      now = DateTime.utc(2026, 12, 20);
      final unknownRss = await harness(
        factory: trackedFactory,
        config: const SoakHarnessConfig(cycles: 120),
        rssSampler: () => 0,
      ).run();
      expect(unknownRss.rssSlopeBytesPerHour, 0);
      expect(unknownRss.verdict, SoakVerdict.insufficient);
    });

    test('sample ring is hard-bounded on very long runs', () async {
      final report = await harness(
        factory: trackedFactory,
        config: const SoakHarnessConfig(cycles: 300, maxSamples: 10),
      ).run();

      expect(report.samplesRetained, 10);
      expect(report.cyclesCompleted, 300);
    });

    test('invalid config is rejected before any session opens', () {
      expect(
        () => harness(
          factory: trackedFactory,
          config: const SoakHarnessConfig(cycles: 0),
        ),
        throwsArgumentError,
      );
      expect(
        () => harness(
          factory: trackedFactory,
          config: const SoakHarnessConfig(kinds: []),
        ),
        throwsArgumentError,
      );
    });
  });

  group('SoakTrackedSession', () {
    test('double dispose idempotent, late track cleans immediately',
        () async {
      var cleaned = 0;
      final session = SoakTrackedSession(SoakSessionKind.player);
      session.track(() {
        cleaned++;
      });
      expect(session.liveResources, 1);
      expect(session.peakLiveResources, 1);

      await session.dispose();
      await session.dispose();
      expect(cleaned, 1);
      expect(session.liveResources, 0);

      session.track(() {
        cleaned++;
      });
      expect(cleaned, 2);
      expect(session.liveResources, 0);
    });
  });
}
