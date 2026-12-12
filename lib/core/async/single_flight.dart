import 'dart:async';

/// Shares one in-flight asynchronous operation per key, replacing the
/// hand-copied `Map<K, Future<V>>` de-duplication pattern
/// (`putIfAbsent`, `??=`, or check-then-register with a `whenComplete`
/// cleanup) that used to be re-implemented per call site.
///
/// This is de-duplication of work that is *running*, not a cache of
/// finished results: the entry is dropped as soon as the operation
/// completes, so the next caller after completion starts fresh work
/// whether the previous run succeeded or failed. Caching finished
/// results (with TTL/capacity) stays with `MemoryCache`. Unlike
/// `SerialQueue`, different keys still run in parallel; unlike the
/// cancellation helpers, a joiner never cancels the owner's work.
///
/// Guarantees, matching the semantics those call sites already relied on:
///
/// * The first caller for a key starts the task; concurrent callers with
///   an equal key receive the *identical* future, so every awaiter sees
///   the same value, or the same error object and stack trace.
/// * The task is started before it is registered, exactly like the
///   `putIfAbsent`/`??=`/check-then-register code this replaces: a
///   synchronous throw from the task propagates synchronously and leaves
///   no entry behind, and a task that synchronously re-enters [run] for
///   the same key starts a second operation instead of joining itself.
/// * Cleanup is by identity: when an operation completes, its entry is
///   removed only if it is still the registered one. An operation that
///   was invalidated with [remove]/[clear]/[removeWhere] while running
///   therefore never deletes the newer entry a later caller registered
///   for the same key.
/// * Errors are never retained: a failed entry is cleaned up like a
///   successful one, so a later caller retries. Dropping the returned
///   future is safe — the internal cleanup branch handles the error, so
///   a fire-and-forget operation that fails does not surface as an
///   unhandled asynchronous error from the cleanup itself.
/// * [remove], [clear] and [removeWhere] only forget entries; they do
///   not cancel the underlying work, whose existing awaiters still
///   observe its outcome. The next caller for a forgotten key starts a
///   new operation while the old one may still be running.
///
/// Keys use ordinary map equality/`hashCode`; composite keys stay
/// whatever the call site already built (string, record, extension
/// type, enum). There is deliberately no TTL, capacity, or eviction —
/// an entry lives exactly as long as its operation runs.
///
/// Keys must behave like ordinary map keys (stable `==`/`hashCode`
/// while registered), and a [removeWhere] predicate must not mutate
/// this instance while it runs; both inherit plain `Map` semantics,
/// including partial removal if a predicate throws. What the cleanup
/// branch swallows is the *task's* error, not an error thrown by
/// cleanup itself through a pathological key.
final class SingleFlight<K, V> {
  final Map<K, Future<V>> _inFlight = {};

  /// Runs [task] for [key], or joins the operation already running for
  /// an equal key. Joiners never invoke their [task] closure.
  Future<V> run(K key, Future<V> Function() task) {
    final running = _inFlight[key];
    if (running != null) return running;

    // Started BEFORE registration on purpose (see class doc): a
    // synchronous throw leaves no entry, and synchronous re-entry for
    // the same key behaves like the hand-copied maps did.
    final future = task();
    _inFlight[key] = future;
    // Detached cleanup branch, registered before the future is handed
    // out so the entry is gone before any awaiter resumes. The branch
    // swallows the outcome: awaiters still receive the original error
    // from [future] itself, and a dropped future cannot turn the
    // cleanup into a duplicate unhandled error.
    unawaited(
      future.then<void>(
        (_) => _removeIfCurrent(key, future),
        onError: (Object _, StackTrace _) => _removeIfCurrent(key, future),
      ),
    );
    return future;
  }

  /// The operation currently running for [key], or null. For call sites
  /// that must look before deciding (logging a join, joining only under
  /// a condition); prefer [run] for plain de-duplication.
  Future<V>? peek(K key) => _inFlight[key];

  /// Whether an operation for [key] is currently registered.
  bool containsKey(K key) => _inFlight.containsKey(key);

  /// Snapshot of the keys with an operation currently registered.
  ///
  /// A snapshot, not a live view of the internal map: it does not
  /// change as operations start or finish, and it is safe to iterate
  /// while calling [remove] (the prefix-invalidation shape). This is a
  /// deliberate, documented difference from iterating a hand-copied
  /// map's live `keys` view.
  List<K> get keys => List.unmodifiable(_inFlight.keys);

  /// How many operations are currently registered.
  int get length => _inFlight.length;

  /// Forgets the entry for [key] without cancelling its work, returning
  /// the forgotten future (or null if none was registered). The next
  /// [run] for [key] starts a new operation.
  Future<V>? remove(K key) => _inFlight.remove(key);

  /// Forgets every entry without cancelling any work. See [remove].
  void clear() => _inFlight.clear();

  /// Forgets every entry matching [test] without cancelling its work.
  /// See [remove].
  void removeWhere(bool Function(K key, Future<V> future) test) =>
      _inFlight.removeWhere(test);

  void _removeIfCurrent(K key, Future<V> future) {
    if (identical(_inFlight[key], future)) _inFlight.remove(key);
  }
}
