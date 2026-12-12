/// The app's single source of wall-clock time.
///
/// Before this type existed, every expiry/TTL/schedule decision read
/// [DateTime.now] directly (208 call sites) and five services each
/// re-invented the same injection seam as an ad-hoc
/// `DateTime Function()?` parameter with inconsistent names. A [Clock]
/// makes the dependency explicit and lets tests drive time
/// deterministically with [FakeClock] instead of waiting or racing the
/// real clock.
///
/// [now] returns LOCAL time, exactly like [DateTime.now]. A caller that
/// needs UTC keeps calling [DateTime.toUtc] on the result, so each
/// site's existing zone behaviour is preserved. This is wall-clock
/// time, not a monotonic timer: measuring elapsed durations stays with
/// `Stopwatch`/`difference` as before.
abstract interface class Clock {
  /// The current wall-clock time (local zone, like [DateTime.now]).
  DateTime now();
}

/// The production [Clock]: reads the system wall clock.
final class SystemClock implements Clock {
  const SystemClock();

  @override
  DateTime now() => DateTime.now();
}

/// A [Clock] frozen at a settable instant, for tests.
///
/// Time only moves when [advance] or [set] is called, so expiry and
/// day-boundary logic can be exercised at exact boundaries without
/// sleeping. The instant keeps whatever zone it was constructed with
/// (local or UTC), mirroring the value a test would previously have
/// returned from a `DateTime Function()` seam.
final class FakeClock implements Clock {
  FakeClock(this._now);

  DateTime _now;

  @override
  DateTime now() => _now;

  /// Moves the frozen instant by [duration] (negative moves it back).
  void advance(Duration duration) => _now = _now.add(duration);

  /// Sets the frozen instant to [value].
  void set(DateTime value) => _now = value;
}
