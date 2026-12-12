import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/lifecycle/disposable_scope.dart';

/// A subscription whose cancel future never completes, to prove the
/// scope does not await cancellation.
class _NeverCancellingSubscription implements StreamSubscription<int> {
  bool cancelCalled = false;

  @override
  Future<void> cancel() {
    cancelCalled = true;
    return Completer<void>().future;
  }

  @override
  void onData(void Function(int data)? handleData) {}

  @override
  void onError(Function? handleError) {}

  @override
  void onDone(void Function()? handleDone) {}

  @override
  void pause([Future<void>? resumeSignal]) {}

  @override
  void resume() {}

  @override
  bool get isPaused => false;

  @override
  Future<E> asFuture<E>([E? futureValue]) => Completer<E>().future;
}

void main() {
  group('DisposableScope order', () {
    test('fifo runs cleanups in registration order by default', () {
      final scope = DisposableScope();
      expect(scope.order, DisposableOrder.fifo);
      final ran = <String>[];
      scope.addDisposable(() => ran.add('first'));
      scope.addDisposable(() => ran.add('second'));
      scope.addDisposable(() => ran.add('third'));
      scope.dispose();
      expect(ran, ['first', 'second', 'third']);
    });

    test('lifo runs cleanups in reverse registration order', () {
      final scope = DisposableScope(order: DisposableOrder.lifo);
      final ran = <String>[];
      scope.addDisposable(() => ran.add('first'));
      scope.addDisposable(() => ran.add('second'));
      scope.addDisposable(() => ran.add('third'));
      scope.dispose();
      expect(ran, ['third', 'second', 'first']);
    });

    test('mixed resource kinds keep the declared order', () async {
      final scope = DisposableScope(order: DisposableOrder.fifo);
      final ran = <String>[];
      final notifier = ValueNotifier<int>(0);
      addTearDown(notifier.dispose);
      final controller = StreamController<int>(
        onCancel: () => ran.add('subscription'),
      );
      addTearDown(controller.close);
      scope.addDisposable(() => ran.add('disposable'));
      scope.addListener(notifier, () {});
      scope.addSubscription(controller.stream.listen((_) {}));
      scope.addTimer(Timer(const Duration(days: 1), () {}));
      // The listener removal and timer cancel are silent; the two
      // observable cleanups must keep their relative order.
      scope.dispose();
      await pumpEventQueue();
      expect(ran, ['disposable', 'subscription']);
    });
  });

  group('DisposableScope dispose', () {
    test('is idempotent: second dispose runs nothing again', () {
      final scope = DisposableScope();
      var runs = 0;
      scope.addDisposable(() => runs++);
      scope.dispose();
      scope.dispose();
      expect(runs, 1);
      expect(scope.isDisposed, isTrue);
    });

    test('empty scope disposes cleanly', () {
      final scope = DisposableScope();
      expect(scope.isDisposed, isFalse);
      scope.dispose();
      expect(scope.isDisposed, isTrue);
    });

    test('reentrant dispose from a cleanup is a no-op, rest still run', () {
      final scope = DisposableScope();
      final ran = <String>[];
      scope.addDisposable(() {
        ran.add('first');
        scope.dispose();
      });
      scope.addDisposable(() => ran.add('second'));
      scope.dispose();
      expect(ran, ['first', 'second']);
    });

    test('a throwing cleanup does not stop the rest; first error wins', () {
      final scope = DisposableScope();
      final ran = <String>[];
      scope.addDisposable(() => ran.add('before'));
      scope.addDisposable(() => throw StateError('middle'));
      scope.addDisposable(() => ran.add('after'));
      scope.addDisposable(() => throw StateError('last'));
      expect(
        scope.dispose,
        throwsA(
          isA<StateError>().having((e) => e.message, 'message', 'middle'),
        ),
      );
      expect(ran, ['before', 'after']);
      // Idempotent even after a throw: no cleanup runs again, no rethrow.
      scope.dispose();
      expect(ran, ['before', 'after']);
    });

    test('lifo rethrows the first error in dispose order', () {
      final scope = DisposableScope(order: DisposableOrder.lifo);
      scope.addDisposable(() => throw StateError('registered-first'));
      scope.addDisposable(() => throw StateError('registered-last'));
      expect(
        scope.dispose,
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'registered-last',
          ),
        ),
      );
    });
  });

  group('DisposableScope add after dispose', () {
    test('addDisposable runs the cleanup immediately', () {
      final scope = DisposableScope()..dispose();
      var runs = 0;
      scope.addDisposable(() => runs++);
      expect(runs, 1);
    });

    test('addTimer cancels the timer immediately', () async {
      final scope = DisposableScope()..dispose();
      var fired = false;
      final timer = scope.addTimer(
        Timer(const Duration(milliseconds: 5), () => fired = true),
      );
      expect(timer.isActive, isFalse);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(fired, isFalse);
    });

    test('addSubscription cancels the subscription immediately', () async {
      final scope = DisposableScope()..dispose();
      var cancelled = false;
      final controller = StreamController<int>(onCancel: () {
        cancelled = true;
      });
      addTearDown(controller.close);
      final events = <int>[];
      scope.addSubscription(controller.stream.listen(events.add));
      controller.add(1);
      await pumpEventQueue();
      expect(cancelled, isTrue);
      expect(events, isEmpty);
    });

    test('addListener never leaves the listener registered', () {
      final scope = DisposableScope()..dispose();
      final notifier = ValueNotifier<int>(0);
      addTearDown(notifier.dispose);
      var calls = 0;
      scope.addListener(notifier, () => calls++);
      notifier.value = 1;
      expect(calls, 0);
    });

    test('adding from inside a cleanup cleans up immediately', () {
      final scope = DisposableScope();
      final ran = <String>[];
      scope.addDisposable(() {
        ran.add('outer');
        scope.addDisposable(() => ran.add('inner'));
      });
      scope.addDisposable(() => ran.add('last'));
      scope.dispose();
      expect(ran, ['outer', 'inner', 'last']);
    });
  });

  group('DisposableScope resources', () {
    test('listener is removed on dispose; borrowed notifier stays alive', () {
      final scope = DisposableScope();
      final notifier = ValueNotifier<int>(0);
      var scopedCalls = 0;
      var otherCalls = 0;
      scope.addListener(notifier, () => scopedCalls++);
      notifier.addListener(() => otherCalls++);
      notifier.value = 1;
      expect(scopedCalls, 1);
      scope.dispose();
      // The scope released only its listener: the notifier is borrowed,
      // so it must still work for its owner and other listeners.
      notifier.value = 2;
      expect(scopedCalls, 1);
      expect(otherCalls, 2);
      notifier.dispose();
    });

    test('the same listener added twice is removed twice', () {
      final scope = DisposableScope();
      final notifier = ValueNotifier<int>(0);
      addTearDown(notifier.dispose);
      var calls = 0;
      void listener() => calls++;
      scope.addListener(notifier, listener);
      scope.addListener(notifier, listener);
      notifier.value = 1;
      expect(calls, 2);
      scope.dispose();
      notifier.value = 2;
      expect(calls, 2);
    });

    test('subscription stops delivering and is cancelled on dispose',
        () async {
      final scope = DisposableScope();
      var cancelled = false;
      final controller = StreamController<int>(onCancel: () {
        cancelled = true;
      });
      addTearDown(controller.close);
      final events = <int>[];
      final subscription = scope.addSubscription(
        controller.stream.listen(events.add),
      );
      controller.add(1);
      await pumpEventQueue();
      expect(events, [1]);
      scope.dispose();
      controller.add(2);
      await pumpEventQueue();
      expect(events, [1]);
      expect(cancelled, isTrue);
      expect(subscription, isNotNull);
    });

    test('dispose does not await a subscription cancel future', () {
      final scope = DisposableScope();
      final subscription = _NeverCancellingSubscription();
      scope.addSubscription(subscription);
      // Returns synchronously even though cancel() never completes.
      scope.dispose();
      expect(subscription.cancelCalled, isTrue);
    });

    test('timer is cancelled on dispose and never fires', () async {
      final scope = DisposableScope();
      var fired = false;
      final timer = scope.addTimer(
        Timer(const Duration(milliseconds: 5), () => fired = true),
      );
      expect(timer.isActive, isTrue);
      scope.dispose();
      expect(timer.isActive, isFalse);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(fired, isFalse);
    });

    test('periodic timer stops on dispose', () async {
      final scope = DisposableScope();
      var ticks = 0;
      scope.addTimer(
        Timer.periodic(const Duration(milliseconds: 5), (_) => ticks++),
      );
      await Future<void>.delayed(const Duration(milliseconds: 18));
      scope.dispose();
      final stoppedAt = ticks;
      expect(stoppedAt, greaterThan(0));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(ticks, stoppedAt);
    });

    test('owned disposable runs exactly once across double dispose', () {
      final scope = DisposableScope();
      final notifier = ValueNotifier<int>(0);
      scope.addDisposable(notifier.dispose);
      scope.dispose();
      scope.dispose();
      // A disposed ChangeNotifier throws on use in debug; reaching this
      // proves dispose ran, and the double scope dispose above did not
      // throw the double-dispose assertion.
      expect(() => notifier.addListener(() {}), throwsFlutterError);
    });
  });

  group('DisposableScope in a widget', () {
    testWidgets('unmount removes the listener and cancels the timer',
        (tester) async {
      final notifier = ValueNotifier<int>(0);
      addTearDown(notifier.dispose);
      var listenerCalls = 0;
      var timerFired = false;
      await tester.pumpWidget(
        MaterialApp(
          home: _ScopedWidget(
            notifier: notifier,
            onNotify: () => listenerCalls++,
            onTimer: () => timerFired = true,
          ),
        ),
      );
      notifier.value = 1;
      expect(listenerCalls, 1);
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      notifier.value = 2;
      expect(listenerCalls, 1);
      // Advancing past the timer period must not fire it, and no timer
      // may be left pending at test end.
      await tester.pump(const Duration(seconds: 2));
      expect(timerFired, isFalse);
      expect(tester.takeException(), isNull);
    });
  });
}

class _ScopedWidget extends StatefulWidget {
  const _ScopedWidget({
    required this.notifier,
    required this.onNotify,
    required this.onTimer,
  });

  final ValueNotifier<int> notifier;
  final VoidCallback onNotify;
  final VoidCallback onTimer;

  @override
  State<_ScopedWidget> createState() => _ScopedWidgetState();
}

class _ScopedWidgetState extends State<_ScopedWidget> {
  final _scope = DisposableScope(order: DisposableOrder.fifo);

  @override
  void initState() {
    super.initState();
    _scope.addListener(widget.notifier, widget.onNotify);
    _scope.addTimer(Timer(const Duration(seconds: 1), widget.onTimer));
  }

  @override
  void dispose() {
    _scope.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}
