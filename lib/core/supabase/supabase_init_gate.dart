import 'dart:async';

/// Lifecycle of the single Supabase initialization this process can
/// ever perform.
enum SupabaseInitPhase { notStarted, running, ready, failed }

/// Honest single-flight wrapper around `Supabase.initialize`.
///
/// supabase_flutter sets its initialized flag synchronously, before
/// auth initialization (session restore + deep-link observer) has
/// finished, and every later `Supabase.initialize` call returns
/// immediately as a no-op "success". A caller that times out the
/// first attempt and then retries therefore used to be told the
/// retry succeeded even while the original auth initialization was
/// still running — or had already thrown, in which case it can
/// never run again in this process.
///
/// This gate keeps the one real initialize future: a timed-out
/// [attempt] reports failure but keeps the future, the next
/// [attempt] awaits that same future instead of starting a fake
/// second initialization, and a thrown initialization stays
/// [SupabaseInitPhase.failed] forever instead of being laundered
/// into success by the package's no-op return.
class SupabaseInitGate {
  SupabaseInitGate({required Future<void> Function() initialize})
    : _initialize = initialize;

  final Future<void> Function() _initialize;

  SupabaseInitPhase _phase = SupabaseInitPhase.notStarted;
  Future<void>? _inFlight;
  Object? _failure;

  SupabaseInitPhase get phase => _phase;
  Object? get failure => _failure;
  bool get isReady => _phase == SupabaseInitPhase.ready;
  bool get isRunning => _phase == SupabaseInitPhase.running;
  bool get hasFailed => _phase == SupabaseInitPhase.failed;

  /// Runs (or joins) the single initialization, waiting at most
  /// [timeout] for it this time. Returns true only when the real
  /// initialize future has completed successfully; a timeout or a
  /// thrown initialization returns false, and a later call can
  /// still join a timed-out attempt that is genuinely running.
  Future<bool> attempt({
    Duration timeout = const Duration(seconds: 8),
  }) async {
    if (isReady) return true;
    if (hasFailed) return false;
    _inFlight ??= _run();
    try {
      await _inFlight!.timeout(timeout);
    } on TimeoutException {
      return false;
    }
    return isReady;
  }

  Future<void> _run() async {
    _phase = SupabaseInitPhase.running;
    try {
      await _initialize();
      _phase = SupabaseInitPhase.ready;
    } catch (e) {
      _failure = e;
      _phase = SupabaseInitPhase.failed;
    }
  }
}
