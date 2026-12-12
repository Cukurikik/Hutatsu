import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/async/single_flight.dart';

enum _Kind { anime, movie }

/// Equal by [id] only; every instance stringifies identically, so a
/// primitive that stringified keys would wrongly merge distinct ids.
final class _Key {
  const _Key(this.id);
  final int id;
  @override
  bool operator ==(Object other) => other is _Key && other.id == id;
  @override
  int get hashCode => id.hashCode;
  @override
  String toString() => 'same-string';
}

void main() {
  group('SingleFlight', () {
    test('concurrent callers share one task and the identical future',
        () async {
      final flight = SingleFlight<String, int>();
      final gate = Completer<int>();
      var calls = 0;

      final first = flight.run('k', () {
        calls++;
        return gate.future;
      });
      final second = flight.run('k', () {
        calls++;
        return Future.value(99);
      });

      expect(calls, 1);
      expect(second, same(first));
      gate.complete(7);
      expect(await first, 7);
      expect(await second, 7);
    });

    test('different keys run in parallel', () async {
      final flight = SingleFlight<String, String>();
      final gateA = Completer<String>();
      final started = <String>[];

      final a = flight.run('a', () {
        started.add('a');
        return gateA.future;
      });
      final b = flight.run('b', () {
        started.add('b');
        return Future.value('B');
      });

      // b starts (and finishes) while a is still gated: no queueing.
      expect(started, ['a', 'b']);
      expect(await b, 'B');
      gateA.complete('A');
      expect(await a, 'A');
    });

    test('after success the next caller starts fresh work (no result cache)',
        () async {
      final flight = SingleFlight<String, int>();
      var calls = 0;
      Future<int> task() async => ++calls;

      expect(await flight.run('k', task), 1);
      expect(await flight.run('k', task), 2);
      expect(calls, 2);
    });

    test('the same error reaches owner and joiner, then a retry runs',
        () async {
      final flight = SingleFlight<String, int>();
      final gate = Completer<int>();
      final boom = StateError('boom');
      var calls = 0;

      final first = flight.run('k', () {
        calls++;
        return gate.future;
      });
      final second = flight.run('k', () {
        calls++;
        return Future.value(1);
      });
      gate.completeError(boom);

      Object? firstError;
      Object? secondError;
      try {
        await first;
      } catch (e) {
        firstError = e;
      }
      try {
        await second;
      } catch (e) {
        secondError = e;
      }
      expect(firstError, same(boom));
      expect(secondError, same(boom));
      expect(flight.length, 0);

      // The failure is not retained: the next caller retries.
      expect(await flight.run('k', () async => ++calls), 2);
    });

    test('a synchronous throw propagates synchronously and leaves no entry',
        () async {
      final flight = SingleFlight<String, int>();
      final boom = StateError('sync');

      expect(
        () => flight.run('k', () => throw boom),
        throwsA(same(boom)),
      );
      expect(flight.length, 0);
      expect(await flight.run('k', () async => 3), 3);
    });

    test('remove forgets without cancelling; stale completion keeps the '
        'new entry', () async {
      final flight = SingleFlight<String, int>();
      final gateOld = Completer<int>();
      final gateNew = Completer<int>();
      var calls = 0;

      final old = flight.run('k', () {
        calls++;
        return gateOld.future;
      });
      expect(flight.remove('k'), same(old));
      expect(flight.remove('k'), isNull);

      final fresh = flight.run('k', () {
        calls++;
        return gateNew.future;
      });
      expect(calls, 2);
      expect(fresh, isNot(same(old)));

      // The forgotten operation still completes for its own awaiter, and
      // its cleanup must not delete the newer entry.
      gateOld.complete(1);
      expect(await old, 1);
      await pumpEventQueue();
      expect(flight.peek('k'), same(fresh));

      gateNew.complete(2);
      expect(await fresh, 2);
      expect(flight.length, 0);
    });

    test('clear forgets everything; stale completions keep new entries',
        () async {
      final flight = SingleFlight<String, int>();
      final gateOld = Completer<int>();
      final gateNew = Completer<int>();

      final oldA = flight.run('a', () => gateOld.future);
      final oldB = flight.run('b', () => gateOld.future);
      flight.clear();
      expect(flight.length, 0);

      final fresh = flight.run('a', () => gateNew.future);
      gateOld.complete(1);
      expect(await Future.wait([oldA, oldB]), [1, 1]);
      await pumpEventQueue();
      expect(flight.peek('a'), same(fresh));
      expect(flight.containsKey('b'), isFalse);

      gateNew.complete(2);
      expect(await fresh, 2);
    });

    test('removeWhere forgets only matches; stale completion is harmless',
        () async {
      final flight = SingleFlight<String, int>();
      final gateOld = Completer<int>();
      final gateKeep = Completer<int>();
      final gateNew = Completer<int>();

      final dropped = flight.run('drop:1', () => gateOld.future);
      final kept = flight.run('keep:1', () => gateKeep.future);
      flight.removeWhere((key, _) => key.startsWith('drop:'));
      expect(flight.keys, ['keep:1']);

      final fresh = flight.run('drop:1', () => gateNew.future);
      gateOld.complete(1);
      expect(await dropped, 1);
      await pumpEventQueue();
      expect(flight.peek('drop:1'), same(fresh));
      expect(flight.peek('keep:1'), same(kept));

      gateKeep.complete(2);
      gateNew.complete(3);
      expect(await Future.wait([kept, fresh]), [2, 3]);
      expect(flight.length, 0);
    });

    test('dropping a failing future is not an unhandled error', () async {
      final unhandled = <Object>[];
      await runZonedGuarded(() async {
        final flight = SingleFlight<String, int>();
        unawaited(
          flight.run('k', () async => throw StateError('dropped')),
        );
        await pumpEventQueue();
        expect(flight.length, 0);
        // And the key is free to retry afterwards.
        expect(await flight.run('k', () async => 5), 5);
      }, (error, stack) => unhandled.add(error));
      expect(unhandled, isEmpty);
    });

    test('synchronous re-entry for the same key starts a second task, '
        'like the hand-copied maps', () async {
      final flight = SingleFlight<String, int>();
      final gate = Completer<int>();
      var calls = 0;
      late Future<int> inner;

      final outer = flight.run('k', () {
        calls++;
        // The outer task is not registered yet at this point, so this
        // inner call cannot join it — the exact behaviour of the old
        // putIfAbsent/??=/check-then-register sites.
        inner = flight.run('k', () {
          calls++;
          return gate.future;
        });
        return inner;
      });

      expect(calls, 2);
      gate.complete(9);
      expect(await outer, 9);
      expect(await inner, 9);
      await pumpEventQueue();
      expect(flight.length, 0);
    });

    test('peek/containsKey/keys/length reflect only running work', () async {
      final flight = SingleFlight<String, int>();
      final gate = Completer<int>();

      expect(flight.peek('k'), isNull);
      expect(flight.containsKey('k'), isFalse);
      expect(flight.keys, isEmpty);
      expect(flight.length, 0);

      final running = flight.run('k', () => gate.future);
      expect(flight.peek('k'), same(running));
      expect(flight.containsKey('k'), isTrue);
      expect(flight.keys, ['k']);
      expect(flight.length, 1);

      gate.complete(1);
      expect(await running, 1);
      await pumpEventQueue();
      expect(flight.peek('k'), isNull);
      expect(flight.length, 0);
    });

    test('equal record and enum keys join; different keys do not', () async {
      final flight = SingleFlight<(String, int), int>();
      final gate = Completer<int>();
      var calls = 0;

      final first = flight.run(('id', 1), () {
        calls++;
        return gate.future;
      });
      final joined = flight.run(('id', 1), () {
        calls++;
        return Future.value(0);
      });
      final other = flight.run(('id', 2), () {
        calls++;
        return Future.value(2);
      });
      expect(calls, 2);
      expect(joined, same(first));
      gate.complete(1);
      expect(await Future.wait([first, other]), [1, 2]);

      final byKind = SingleFlight<_Kind, int>();
      final kindGate = Completer<int>();
      var kindCalls = 0;
      final a = byKind.run(_Kind.anime, () {
        kindCalls++;
        return kindGate.future;
      });
      final b = byKind.run(_Kind.anime, () {
        kindCalls++;
        return Future.value(0);
      });
      expect(kindCalls, 1);
      expect(b, same(a));
      final otherKind = byKind.run(_Kind.movie, () async {
        kindCalls++;
        return 6;
      });
      expect(kindCalls, 2);
      kindGate.complete(4);
      expect(await a, 4);
      expect(await otherKind, 6);
    });

    test('task starts synchronously; peek during the task body sees no '
        'entry yet (start-before-register)', () async {
      final flight = SingleFlight<String, int>();
      final gate = Completer<int>();
      var started = false;
      Object? peeked = 'unset';
      var contained = true;
      var lengthDuring = -1;

      final running = flight.run('k', () {
        started = true;
        peeked = flight.peek('k');
        contained = flight.containsKey('k');
        lengthDuring = flight.length;
        return gate.future;
      });

      expect(started, isTrue);
      expect(peeked, isNull);
      expect(contained, isFalse);
      expect(lengthDuring, 0);
      expect(flight.peek('k'), same(running));
      gate.complete(1);
      expect(await running, 1);
    });

    test('joiner in the completed-before-cleanup window still joins',
        () async {
      final flight = SingleFlight<String, int>();
      final gate = Completer<int>();
      var calls = 0;
      final first = flight.run('k', () {
        calls++;
        return gate.future;
      });
      gate.complete(7);
      // Synchronously after completion, before the cleanup microtask:
      // the entry is still registered and a caller still joins it.
      final late = flight.run('k', () {
        calls++;
        return Future.value(99);
      });
      expect(calls, 1);
      expect(late, same(first));
      expect(flight.peek('k'), same(first));
      expect(await first, 7);
      await pumpEventQueue();
      expect(flight.length, 0);
      expect(await flight.run('k', () async => ++calls), 2);
    });

    test('already-completed task future is registered synchronously',
        () async {
      final flight = SingleFlight<String, int>();
      var calls = 0;
      final first = flight.run('k', () {
        calls++;
        return Future.value(3);
      });
      expect(flight.peek('k'), same(first));
      final joined = flight.run('k', () {
        calls++;
        return Future.value(4);
      });
      expect(calls, 1);
      expect(joined, same(first));
      expect(await first, 3);
      await pumpEventQueue();
      expect(flight.length, 0);
    });

    test('null is a successful value and is not retained', () async {
      final flight = SingleFlight<String, Object?>();
      var calls = 0;
      final first = flight.run('k', () async {
        calls++;
        return null;
      });
      final joined = flight.run('k', () async {
        calls++;
        return Object();
      });
      expect(await first, isNull);
      expect(await joined, isNull);
      await pumpEventQueue();
      expect(flight.length, 0);
      expect(await flight.run('k', () async => ++calls), 2);
    });

    test('separate instances do not share entries', () async {
      final a = SingleFlight<String, int>();
      final b = SingleFlight<String, int>();
      final gateA = Completer<int>();
      final gateB = Completer<int>();
      var calls = 0;
      final fa = a.run('k', () {
        calls++;
        return gateA.future;
      });
      final fb = b.run('k', () {
        calls++;
        return gateB.future;
      });
      expect(calls, 2);
      gateA.complete(1);
      expect(await fa, 1);
      await pumpEventQueue();
      expect(a.length, 0);
      expect(b.peek('k'), same(fb));
      gateB.complete(2);
      expect(await fb, 2);
    });

    test('cleanup runs before awaiter continuations', () async {
      final flight = SingleFlight<String, int>();
      final gate = Completer<int>();
      final first = flight.run('k', () => gate.future);
      var calls = 0;
      final observed = first.then((value) {
        // Inside the awaiter continuation the old entry is already
        // gone, so a run here starts fresh work instead of joining.
        expect(flight.peek('k'), isNull);
        return flight.run('k', () async => ++calls);
      });
      gate.complete(1);
      expect(await observed, 1);
      expect(calls, 1);
    });

    test('error stack trace is the identical object for every awaiter',
        () async {
      final flight = SingleFlight<String, int>();
      final gate = Completer<int>();
      final boom = StateError('boom');
      final stack = StackTrace.current;
      final first = flight.run('k', () => gate.future);
      final second = flight.run('k', () => Future.value(0));
      gate.completeError(boom, stack);

      final stacks = <StackTrace>[];
      for (final future in [first, second]) {
        try {
          await future;
          fail('expected error');
        } catch (e, st) {
          expect(e, same(boom));
          stacks.add(st);
        }
      }
      expect(stacks[0], same(stack));
      expect(stacks[1], same(stack));
    });

    test('joiner in the failed-before-cleanup window gets the same error',
        () async {
      final flight = SingleFlight<String, int>();
      final gate = Completer<int>();
      final boom = StateError('boom');
      var calls = 0;
      final first = flight.run('k', () {
        calls++;
        return gate.future;
      });
      gate.completeError(boom);
      final late = flight.run('k', () {
        calls++;
        return Future.value(1);
      });
      expect(calls, 1);
      expect(late, same(first));
      await expectLater(first, throwsA(same(boom)));
      await pumpEventQueue();
      expect(flight.length, 0);
      expect(await flight.run('k', () async => ++calls), 2);
    });

    test('re-entrancy: outer registration overwrites inner; inner '
        'completion keeps outer entry', () async {
      final flight = SingleFlight<String, int>();
      final gateInner = Completer<int>();
      final gateOuter = Completer<int>();
      var calls = 0;
      late Future<int> inner;

      final outer = flight.run('k', () {
        calls++;
        inner = flight.run('k', () {
          calls++;
          return gateInner.future;
        });
        return gateOuter.future;
      });

      expect(calls, 2);
      expect(flight.peek('k'), same(outer));
      final joined = flight.run('k', () {
        calls++;
        return Future.value(0);
      });
      expect(calls, 2);
      expect(joined, same(outer));

      gateInner.complete(1);
      expect(await inner, 1);
      await pumpEventQueue();
      expect(flight.peek('k'), same(outer));

      gateOuter.complete(2);
      expect(await outer, 2);
      await pumpEventQueue();
      expect(flight.length, 0);
    });

    test('re-entrancy: outer completes first, inner becomes unregistered, '
        'third caller starts fresh', () async {
      final flight = SingleFlight<String, int>();
      final gateInner = Completer<int>();
      final gateOuter = Completer<int>();
      final gateThird = Completer<int>();
      var calls = 0;
      late Future<int> inner;

      final outer = flight.run('k', () {
        calls++;
        inner = flight.run('k', () {
          calls++;
          return gateInner.future;
        });
        return gateOuter.future;
      });
      gateOuter.complete(2);
      expect(await outer, 2);
      await pumpEventQueue();
      // The inner work still runs but is no longer registered.
      expect(flight.length, 0);

      final third = flight.run('k', () {
        calls++;
        return gateThird.future;
      });
      expect(calls, 3);
      gateInner.complete(1);
      expect(await inner, 1);
      await pumpEventQueue();
      expect(flight.peek('k'), same(third));
      gateThird.complete(3);
      expect(await third, 3);
    });

    test('re-entrancy after an await joins its own operation', () async {
      final flight = SingleFlight<String, int>();
      final gate = Completer<void>();
      var calls = 0;
      late Future<int> inner;

      final outer = flight.run('k', () async {
        calls++;
        await gate.future;
        // By now the outer entry is registered, so this joins itself;
        // awaiting [inner] here would deadlock (documented).
        inner = flight.run('k', () async {
          calls++;
          return 99;
        });
        return 5;
      });
      gate.complete();
      expect(await outer, 5);
      expect(inner, same(outer));
      expect(calls, 1);
    });

    test('abandoned error after remove is not unhandled; stale error '
        'keeps new entry', () async {
      final unhandled = <Object>[];
      await runZonedGuarded(() async {
        final flight = SingleFlight<String, int>();
        final gateOld = Completer<int>();
        final gateNew = Completer<int>();
        final old = flight.run('k', () => gateOld.future);
        expect(flight.remove('k'), same(old));
        final fresh = flight.run('k', () => gateNew.future);
        // Nobody awaits [old]; its cleanup branch must swallow the error
        // and must not delete the fresh entry.
        gateOld.completeError(StateError('stale'));
        await pumpEventQueue();
        expect(flight.peek('k'), same(fresh));
        gateNew.complete(2);
        expect(await fresh, 2);
      }, (error, stack) => unhandled.add(error));
      expect(unhandled, isEmpty);
    });

    test('remove + rerun synchronously after completion: stale cleanup '
        'keeps the new entry', () async {
      final flight = SingleFlight<String, int>();
      final gateOld = Completer<int>();
      final gateNew = Completer<int>();
      final old = flight.run('k', () => gateOld.future);
      gateOld.complete(1);
      // Before the cleanup microtask runs, invalidate and restart.
      expect(flight.remove('k'), same(old));
      final fresh = flight.run('k', () => gateNew.future);
      expect(await old, 1);
      await pumpEventQueue();
      expect(flight.peek('k'), same(fresh));
      gateNew.complete(2);
      expect(await fresh, 2);
    });

    test('ABA: two stale generations never delete the current entry',
        () async {
      final flight = SingleFlight<String, int>();
      final gates = [Completer<int>(), Completer<int>(), Completer<int>()];
      final a = flight.run('k', () => gates[0].future);
      flight.remove('k');
      final b = flight.run('k', () => gates[1].future);
      flight.remove('k');
      final c = flight.run('k', () => gates[2].future);

      gates[0].complete(1);
      gates[1].complete(2);
      expect(await Future.wait([a, b]), [1, 2]);
      await pumpEventQueue();
      expect(flight.peek('k'), same(c));
      final joined = flight.run('k', () => Future.value(99));
      expect(joined, same(c));
      gates[2].complete(3);
      expect(await c, 3);
      expect(flight.length, 0);
    });

    test('keys is a snapshot, safe to iterate while removing', () async {
      final flight = SingleFlight<String, int>();
      final gate = Completer<int>();
      final a = flight.run('a', () => gate.future);
      final b = flight.run('b', () => gate.future);
      final snapshot = flight.keys;
      expect(snapshot, ['a', 'b']);

      // Mutating the flight does not change the snapshot, and iterating
      // it while removing does not throw.
      for (final key in snapshot) {
        flight.remove(key);
      }
      expect(snapshot, ['a', 'b']);
      expect(flight.length, 0);
      final c = flight.run('c', () => gate.future);
      expect(snapshot, ['a', 'b']);
      expect(flight.keys, ['c']);
      gate.complete(1);
      expect(await Future.wait([a, b, c]), [1, 1, 1]);
    });

    test('keys are not stringified: equal toString, distinct keys stay '
        'independent', () async {
      final flight = SingleFlight<_Key, int>();
      final gate = Completer<int>();
      var calls = 0;
      final first = flight.run(const _Key(1), () {
        calls++;
        return gate.future;
      });
      final joined = flight.run(const _Key(1), () {
        calls++;
        return Future.value(0);
      });
      final other = flight.run(const _Key(2), () {
        calls++;
        return Future.value(2);
      });
      expect(calls, 2);
      expect(joined, same(first));
      gate.complete(1);
      expect(await Future.wait([first, other]), [1, 2]);
    });
  });
}
