import 'dart:async';

import '../lifecycle/disposable_scope.dart';

/// P5 soak harness: long-session churn for player / reader / Echo.
///
/// This is the *driver* half of the soak test, deliberately separate
/// from any in-app RSS guard: it repeatedly opens a session through an
/// injected factory, holds it, disposes it, and proves two things a
/// single unit test cannot:
///
/// 1. Live resources return to zero after every session, for hundreds
///    of cycles, per session kind. A session that still reports live
///    resources after `dispose()` (or whose teardown throws) is
///    counted as a leak, never silently forgiven.
/// 2. Process RSS does not grow monotonically across the whole run.
///    The verdict needs slope *and* shape: a sawtooth allocator that
///    climbs and releases is stable even with a positive slope, while
///    a steady climb past the slope threshold is leak-suspected even
///    when every session closed cleanly (native/player memory the
///    Dart ledger cannot see).
///
/// Everything time- or platform-shaped is injected (clock, sleeper,
/// RSS sampler), so the same harness runs in a unit test with a fake
/// clock simulating eight hours in milliseconds, and on a physical
/// device with real sessions, a real delay, and a real RSS sampler.
/// The report carries numbers only: no titles, URLs, or identifiers.
enum SoakSessionKind { player, reader, echo }

enum SoakVerdict {
  /// Too short / too few samples to judge RSS shape. A proven
  /// resource leak still overrides this (see [SoakReport.verdict]).
  insufficient,

  /// Resources returned to zero and RSS did not climb monotonically.
  stable,

  /// A session leaked resources, teardown threw, or RSS climbed
  /// monotonically past the configured slope.
  leakSuspected,
}

typedef SoakClock = DateTime Function();
typedef SoakSleeper = Future<void> Function(Duration hold);

/// Resident set size in bytes, or 0 when unknown (e.g. web). Zero
/// samples are ignored for slope/shape so an unknown platform cannot
/// fake a flat line.
typedef SoakRssSampler = int Function();

typedef SoakSessionFactory = Future<SoakSession> Function(
  SoakSessionKind kind,
  int cycle,
);

/// One open player/reader/Echo session under soak.
abstract interface class SoakSession {
  /// Resources this session still holds right now. Must be 0 after a
  /// successful [dispose]; anything else is a proven leak.
  int get liveResources;

  Future<void> dispose();
}

/// [SoakSession] backed by a real [DisposableScope]: every tracked
/// cleanup decrements the live ledger exactly once, tracking after
/// dispose cleans up immediately, and dispose is idempotent. Device
/// adapters register their controllers/subscriptions/timers here so
/// the ledger measures the same teardown the app performs.
final class SoakTrackedSession implements SoakSession {
  SoakTrackedSession(this.kind);

  final SoakSessionKind kind;
  final DisposableScope _scope =
      DisposableScope(order: DisposableOrder.lifo);
  int _live = 0;
  int _peakLive = 0;
  bool _disposed = false;

  @override
  int get liveResources => _live;

  int get peakLiveResources => _peakLive;
  bool get isDisposed => _disposed;

  void track(void Function() cleanup) {
    if (_disposed) {
      cleanup();
      return;
    }
    _live++;
    if (_live > _peakLive) _peakLive = _live;
    var done = false;
    _scope.addDisposable(() {
      if (done) return;
      done = true;
      try {
        cleanup();
      } finally {
        _live--;
      }
    });
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _scope.dispose();
  }
}

final class SoakHarnessConfig {
  const SoakHarnessConfig({
    this.cycles = 480,
    this.sessionHold = const Duration(minutes: 1),
    this.kinds = SoakSessionKind.values,
    this.maxSamples = 1440,
    this.leakSlopeBytesPerHour = 32 * 1024 * 1024,
    this.minGrowthBytes = 16 * 1024 * 1024,
    this.minDurationForVerdict = const Duration(minutes: 30),
    this.abortOnLeak = true,
  });

  /// Sessions to churn. 480 one-minute holds simulate an 8-hour run.
  final int cycles;
  final Duration sessionHold;

  /// Rotated round-robin so no kind can hide behind another.
  final List<SoakSessionKind> kinds;

  /// RSS samples retained (ring). The harness must never become the
  /// leak it is watching, so retention is hard-bounded.
  final int maxSamples;

  /// Monotonic RSS slope above this (bytes/hour) is leak-suspected.
  final int leakSlopeBytesPerHour;

  /// Net RSS growth below this is allocator noise, never a verdict.
  final int minGrowthBytes;

  final Duration minDurationForVerdict;

  /// Stop at the first proven resource leak instead of churning on
  /// with a known-broken teardown (device runs); tests that count
  /// leaks turn this off.
  final bool abortOnLeak;

  void validate() {
    if (cycles <= 0) {
      throw ArgumentError.value(cycles, 'cycles', 'must be positive');
    }
    if (kinds.isEmpty) {
      throw ArgumentError.value(kinds, 'kinds', 'must not be empty');
    }
    if (maxSamples < 3) {
      throw ArgumentError.value(maxSamples, 'maxSamples', 'must be >= 3');
    }
    if (sessionHold.isNegative) {
      throw ArgumentError.value(
        sessionHold,
        'sessionHold',
        'must not be negative',
      );
    }
    if (leakSlopeBytesPerHour <= 0 || minGrowthBytes < 0) {
      throw ArgumentError('slope/growth thresholds must be positive');
    }
  }
}

final class SoakReport {
  const SoakReport({
    required this.cyclesRequested,
    required this.cyclesCompleted,
    required this.cyclesFailedToOpen,
    required this.openedByKind,
    required this.closedCleanByKind,
    required this.leakedSessions,
    required this.disposeFailures,
    required this.peakLiveResources,
    required this.duration,
    required this.samplesRetained,
    required this.rssStartBytes,
    required this.rssEndBytes,
    required this.rssPeakBytes,
    required this.rssSlopeBytesPerHour,
    required this.rssMonotonicFraction,
    required this.abortedEarly,
    required this.verdict,
  });

  final int cyclesRequested;
  final int cyclesCompleted;
  final int cyclesFailedToOpen;
  final Map<SoakSessionKind, int> openedByKind;
  final Map<SoakSessionKind, int> closedCleanByKind;
  final int leakedSessions;
  final int disposeFailures;
  final int peakLiveResources;
  final Duration duration;
  final int samplesRetained;
  final int rssStartBytes;
  final int rssEndBytes;
  final int rssPeakBytes;
  final double rssSlopeBytesPerHour;

  /// Fraction of consecutive RSS steps that rose, 0..1. Near 1 is a
  /// steady climb; near 0.5 is a sawtooth allocator breathing.
  final double rssMonotonicFraction;
  final bool abortedEarly;
  final SoakVerdict verdict;

  /// Numbers only, safe for a user-shared diagnostic log.
  Map<String, num> summary() => <String, num>{
        'cyclesCompleted': cyclesCompleted,
        'cyclesFailedToOpen': cyclesFailedToOpen,
        'leakedSessions': leakedSessions,
        'disposeFailures': disposeFailures,
        'peakLiveResources': peakLiveResources,
        'durationMinutes': duration.inMinutes,
        'rssSlopeMiBPerHour': rssSlopeBytesPerHour / (1024 * 1024),
        'rssMonotonicFraction': rssMonotonicFraction,
        'verdictIndex': verdict.index,
      };
}

final class SoakSessionHarness {
  SoakSessionHarness({
    required this.factory,
    required this.clock,
    required this.sleeper,
    required this.rssSampler,
    this.config = const SoakHarnessConfig(),
  }) {
    config.validate();
  }

  final SoakSessionFactory factory;
  final SoakClock clock;
  final SoakSleeper sleeper;
  final SoakRssSampler rssSampler;
  final SoakHarnessConfig config;

  bool _running = false;

  Future<SoakReport> run() async {
    if (_running) {
      throw StateError('soak harness already running');
    }
    _running = true;
    try {
      return await _run();
    } finally {
      _running = false;
    }
  }

  Future<SoakReport> _run() async {
    final startedAt = clock();
    final samples = <(Duration, int)>[];
    void sample() {
      samples.add((clock().difference(startedAt), rssSampler()));
      if (samples.length > config.maxSamples) {
        samples.removeRange(0, samples.length - config.maxSamples);
      }
    }

    final opened = <SoakSessionKind, int>{
      for (final kind in SoakSessionKind.values) kind: 0,
    };
    final closedClean = <SoakSessionKind, int>{
      for (final kind in SoakSessionKind.values) kind: 0,
    };
    var completed = 0;
    var failedToOpen = 0;
    var leaked = 0;
    var disposeFailures = 0;
    var peakLive = 0;
    var abortedEarly = false;

    sample();
    for (var cycle = 0; cycle < config.cycles; cycle++) {
      final kind = config.kinds[cycle % config.kinds.length];
      SoakSession session;
      try {
        session = await factory(kind, cycle);
      } catch (_) {
        // A session that never opened cannot leak; count it apart so
        // a flaky source is not misread as a teardown leak.
        failedToOpen++;
        completed++;
        sample();
        continue;
      }
      opened[kind] = opened[kind]! + 1;
      if (session.liveResources > peakLive) {
        peakLive = session.liveResources;
      }
      await sleeper(config.sessionHold);
      sample();
      var sessionLeaked = false;
      try {
        await session.dispose();
      } catch (_) {
        disposeFailures++;
      }
      if (session.liveResources > 0) {
        leaked++;
        sessionLeaked = true;
      } else {
        // Nothing left live. A throwing teardown is still surfaced
        // via disposeFailures and forces a leak-suspected verdict.
        closedClean[kind] = closedClean[kind]! + 1;
      }
      completed++;
      if (sessionLeaked && config.abortOnLeak) {
        abortedEarly = completed < config.cycles;
        break;
      }
    }
    sample();

    final duration = clock().difference(startedAt);
    final known = samples.where((s) => s.$2 > 0).toList();
    var slope = 0.0;
    var monotonic = 0.0;
    var rssStart = 0;
    var rssEnd = 0;
    var rssPeak = 0;
    if (known.isNotEmpty) {
      rssStart = known.first.$2;
      rssEnd = known.last.$2;
      rssPeak = known.map((s) => s.$2).reduce((a, b) => a > b ? a : b);
      slope = _slopeBytesPerHour(known);
      if (known.length > 1) {
        var rises = 0;
        for (var i = 1; i < known.length; i++) {
          if (known[i].$2 > known[i - 1].$2) rises++;
        }
        monotonic = rises / (known.length - 1);
      }
    }

    final rssLeak = duration >= config.minDurationForVerdict &&
        slope > config.leakSlopeBytesPerHour &&
        monotonic >= 0.7 &&
        rssEnd - rssStart >= config.minGrowthBytes;
    final SoakVerdict verdict;
    if (leaked > 0 || disposeFailures > 0 || rssLeak) {
      // A proven leak needs no minimum duration to be believed.
      verdict = SoakVerdict.leakSuspected;
    } else if (duration < config.minDurationForVerdict ||
        known.length < 3) {
      verdict = SoakVerdict.insufficient;
    } else {
      verdict = SoakVerdict.stable;
    }

    return SoakReport(
      cyclesRequested: config.cycles,
      cyclesCompleted: completed,
      cyclesFailedToOpen: failedToOpen,
      openedByKind: Map.unmodifiable(opened),
      closedCleanByKind: Map.unmodifiable(closedClean),
      leakedSessions: leaked,
      disposeFailures: disposeFailures,
      peakLiveResources: peakLive,
      duration: duration,
      samplesRetained: samples.length,
      rssStartBytes: rssStart,
      rssEndBytes: rssEnd,
      rssPeakBytes: rssPeak,
      rssSlopeBytesPerHour: slope,
      rssMonotonicFraction: monotonic,
      abortedEarly: abortedEarly,
      verdict: verdict,
    );
  }

  static double _slopeBytesPerHour(List<(Duration, int)> samples) {
    if (samples.length < 2) return 0;
    final hours = samples
        .map((s) => s.$1.inMicroseconds / Duration.microsecondsPerHour)
        .toList();
    final meanX = hours.reduce((a, b) => a + b) / hours.length;
    final meanY =
        samples.map((s) => s.$2).reduce((a, b) => a + b) / samples.length;
    var numerator = 0.0;
    var denominator = 0.0;
    for (var i = 0; i < samples.length; i++) {
      numerator += (hours[i] - meanX) * (samples[i].$2 - meanY);
      denominator += (hours[i] - meanX) * (hours[i] - meanX);
    }
    if (denominator == 0) return 0;
    return numerator / denominator;
  }
}
