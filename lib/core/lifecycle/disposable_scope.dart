import 'dart:async';

import 'package:flutter/foundation.dart';

/// The order in which a [DisposableScope] runs its cleanups.
///
/// The order is chosen explicitly per scope because dispose order is
/// behaviour at the migrated sites: some remove listeners in registration
/// order (the app-level preference listeners have done so since the
/// HutatsuApp controller extraction), others tear down in reverse. A scope
/// must reproduce the sequence its site had before, never impose a global
/// one.
enum DisposableOrder {
  /// Cleanups run in the order they were registered.
  fifo,

  /// Cleanups run in reverse registration order.
  lifo,
}

/// Ownership scope for the resources a class registers and must release
/// together: stream subscriptions, timers, listeners on borrowed
/// [Listenable]s, and owned controllers/notifiers via [addDisposable].
///
/// Registration and cleanup are written at the same place, so the pair
/// cannot drift apart the way a hand-written `dispose()` list can when a
/// registration is added later. The scope only releases what was handed
/// to it:
///
/// * [addListener] removes exactly that listener from the borrowed
///   listenable; the listenable itself is never disposed.
/// * [addSubscription] cancels the subscription without awaiting the
///   cancel future, matching the fire-and-forget `cancel()` the call
///   sites had before.
/// * [addTimer] cancels the timer. A timer that is cancelled and
///   recreated during the owner's life is not handed over per instance;
///   register a field-reading closure with [addDisposable] instead, so
///   the scope always cancels the current one without accumulating dead
///   timers. The same applies to any resource swapped mid-life.
/// * Resources that live as long as the app are simply never added.
///
/// [dispose] is idempotent: a second call is a no-op, including after a
/// cleanup threw. If a cleanup throws, the remaining cleanups still run
/// and the first error (in dispose order) is rethrown afterwards, so one
/// broken teardown cannot leak the rest. That is a deliberate difference
/// from a hand-written list, where the first throw skipped everything
/// after it; it only matters when a cleanup actually throws.
///
/// Adding to an already-disposed scope cleans the resource up
/// immediately instead of storing it: a disposable callback runs at
/// once, a subscription/timer is cancelled at once, and a listener is
/// never left registered. Nothing added late can leak silently. The
/// same applies to resources added from inside a cleanup while
/// [dispose] is running.
final class DisposableScope {
  DisposableScope({DisposableOrder order = DisposableOrder.fifo})
    : _order = order;

  final DisposableOrder _order;
  final List<void Function()> _cleanups = [];
  bool _disposed = false;

  /// The cleanup order this scope was created with.
  DisposableOrder get order => _order;

  /// Whether [dispose] has run. Adding after this is true cleans the
  /// resource up immediately (see the class doc).
  bool get isDisposed => _disposed;

  /// Hands [cleanup] to the scope, to run on [dispose] in the scope's
  /// [order]. Use for owned controllers/notifiers
  /// (`scope.addDisposable(_controller.dispose)`) and for field-reading
  /// closures over resources recreated during the owner's life
  /// (`scope.addDisposable(() => _timer?.cancel())`).
  ///
  /// If the scope is already disposed, [cleanup] runs immediately.
  void addDisposable(void Function() cleanup) {
    if (_disposed) {
      cleanup();
      return;
    }
    _cleanups.add(cleanup);
  }

  /// Hands [subscription] to the scope and returns it, so the call site
  /// can keep its field assignment:
  /// `_sub = scope.addSubscription(stream.listen(...))`.
  ///
  /// The subscription is cancelled on [dispose]; the cancel future is
  /// not awaited. If the scope is already disposed, the subscription is
  /// cancelled immediately.
  StreamSubscription<T> addSubscription<T>(StreamSubscription<T> subscription) {
    addDisposable(() {
      subscription.cancel();
    });
    return subscription;
  }

  /// Hands [timer] to the scope and returns it, so the call site can
  /// keep its field assignment:
  /// `_tick = scope.addTimer(Timer.periodic(...))`.
  ///
  /// The timer is cancelled on [dispose]. If the scope is already
  /// disposed, the timer is cancelled immediately.
  Timer addTimer(Timer timer) {
    addDisposable(timer.cancel);
    return timer;
  }

  /// Registers [listener] on the borrowed [listenable] now and removes
  /// exactly that pair on [dispose]. The listenable is not owned and is
  /// never disposed by the scope.
  ///
  /// If the scope is already disposed, the listener is not registered.
  void addListener(Listenable listenable, VoidCallback listener) {
    if (_disposed) return;
    listenable.addListener(listener);
    _cleanups.add(() => listenable.removeListener(listener));
  }

  /// Runs every cleanup in the scope's [order], exactly once.
  ///
  /// A cleanup that throws does not stop the rest; the first error is
  /// rethrown with its original stack trace after all cleanups ran.
  /// Calling [dispose] again — including from inside a cleanup — is a
  /// no-op.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    final cleanups = List<void Function()>.of(_cleanups);
    _cleanups.clear();
    final ordered = _order == DisposableOrder.fifo
        ? cleanups
        : cleanups.reversed;
    Object? firstError;
    StackTrace? firstStackTrace;
    for (final cleanup in ordered) {
      try {
        cleanup();
      } catch (error, stackTrace) {
        firstError ??= error;
        firstStackTrace ??= stackTrace;
      }
    }
    if (firstError != null) {
      Error.throwWithStackTrace(firstError, firstStackTrace!);
    }
  }
}
