import 'dart:async';

/// Runs asynchronous operations one at a time, in the order they were
/// enqueued (FIFO), replacing the hand-copied future-chain pattern
/// (`_tail = _tail.then((_) => op())`) that used to be re-implemented
/// per call site with slightly different error handling.
///
/// Guarantees, matching the semantics those call sites already relied on:
///
/// * An operation never starts until every operation enqueued before it
///   has finished, whether it succeeded or failed. An error therefore
///   never breaks or poisons the queue.
/// * The future returned by [run] completes with that operation's own
///   result or error, so each caller observes exactly its own outcome.
/// * Dropping the returned future is safe: the queue itself always
///   handles the error internally, so a fire-and-forget operation that
///   fails does not surface as an unhandled asynchronous error.
/// * Enqueueing never runs the operation synchronously; even on an idle
///   queue it starts in a later microtask, like a `then` callback.
///
/// An operation may enqueue further work on the same queue without
/// awaiting it; that work runs after everything already queued. It must
/// not `await` a [run] on the same queue from inside an operation: the
/// inner operation can only start after the outer one finishes, so
/// awaiting it would deadlock.
final class SerialQueue {
  Future<void> _tail = Future<void>.value();

  /// Enqueues [operation] behind everything already queued and returns
  /// a future that completes with its result or error.
  Future<T> run<T>(Future<T> Function() operation) {
    final result = _tail.then((_) => operation());
    // The tail swallows the outcome so the next operation always runs
    // and a dropped [result] never becomes an unhandled error.
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  /// Completes when every operation enqueued so far has finished.
  ///
  /// Never completes with an error. Operations enqueued after this
  /// getter is read are not waited for.
  Future<void> get idle => _tail;

  /// Detaches the queue from operations enqueued so far.
  ///
  /// Pending operations still run to completion and their callers still
  /// observe their outcomes, but operations enqueued after the reset no
  /// longer wait for them. This exists for the two reset patterns the
  /// hand-copied chains had: test isolation of a singleton, and
  /// restarting a queue in the caller's zone (widget tests run in fake
  /// async, where a queue created in another zone would never drain).
  void reset() => _tail = Future<void>.value();
}
