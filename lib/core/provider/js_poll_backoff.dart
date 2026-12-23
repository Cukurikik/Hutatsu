/// AY60 battery contract: polling a JS bridge result must not spin
/// at a fixed 10 ms for the whole call timeout.
///
/// The provider/Seanime/Hayase runtimes wait for a JS call by
/// repeatedly evaluating a result slot (and draining native
/// requests) until a deadline. A fixed 10 ms delay is 100 bridge
/// round-trips per second for calls that legitimately take tens of
/// seconds — pure CPU/radio wakeups with no user benefit, because
/// the result cannot arrive faster than the JS work itself.
///
/// [JsPollBackoff] keeps the fast path honest: the first
/// [fastPolls] polls stay at 10 ms so short calls keep today's
/// latency, then the delay grows geometrically to [maxDelay].
/// Worst-case added latency for a long call is one [maxDelay]
/// (120 ms), and native-request servicing in the same loop is
/// delayed by at most that too. A 30 s call drops from ~3000
/// polls to a few hundred.
class JsPollBackoff {
  JsPollBackoff();

  /// Polls kept at [initialDelay] before growing.
  static const int fastPolls = 20;

  static const Duration initialDelay = Duration(milliseconds: 10);

  /// Hard cap: bounds added result/native-request latency.
  static const Duration maxDelay = Duration(milliseconds: 120);

  Duration _current = initialDelay;
  int _polls = 0;

  /// How many delays have been handed out.
  int get polls => _polls;

  /// The delay to wait before the next poll.
  Duration next() {
    _polls++;
    if (_polls <= fastPolls) return initialDelay;
    final grown = Duration(
      microseconds: (_current.inMicroseconds * 1.6).ceil(),
    );
    _current = grown > maxDelay ? maxDelay : grown;
    return _current;
  }
}
