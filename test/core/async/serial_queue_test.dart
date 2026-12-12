import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/async/serial_queue.dart';

void main() {
  group('SerialQueue', () {
    test('runs operations one at a time in FIFO order', () async {
      final queue = SerialQueue();
      final gate = Completer<void>();
      final events = <String>[];

      final first = queue.run(() async {
        events.add('first-start');
        await gate.future;
        events.add('first-end');
        return 1;
      });
      final second = queue.run(() async {
        events.add('second');
        return 2;
      });
      final third = queue.run(() async {
        events.add('third');
        return 3;
      });

      // Let the first operation start; the rest must still be waiting.
      await pumpEventQueue();
      expect(events, ['first-start']);

      gate.complete();
      expect(await Future.wait([first, second, third]), [1, 2, 3]);
      expect(events, ['first-start', 'first-end', 'second', 'third']);
    });

    test('does not run an operation synchronously on enqueue', () async {
      final queue = SerialQueue();
      var ran = false;
      final result = queue.run(() async => ran = true);
      expect(ran, isFalse);
      await result;
      expect(ran, isTrue);
    });

    test('each caller receives its own result', () async {
      final queue = SerialQueue();
      final a = queue.run(() async => 'a');
      final b = queue.run(() async => 42);
      expect(await a, 'a');
      expect(await b, 42);
    });

    test('an error reaches its caller and does not break the queue',
        () async {
      final queue = SerialQueue();
      final events = <String>[];
      final boom = StateError('boom');

      final first = queue.run(() async => events.add('first'));
      final failing = queue.run<void>(() async {
        events.add('failing');
        throw boom;
      });
      final last = queue.run(() async => events.add('last'));

      await first;
      await expectLater(failing, throwsA(same(boom)));
      await last;
      expect(events, ['first', 'failing', 'last']);
    });

    test('a synchronous throw becomes a future error, queue continues',
        () async {
      final queue = SerialQueue();
      final failing = queue.run<void>(() => throw StateError('sync'));
      var ran = false;
      final next = queue.run(() async => ran = true);

      await expectLater(failing, throwsStateError);
      await next;
      expect(ran, isTrue);
    });

    test('dropping a failing result is not an unhandled error', () async {
      final unhandled = <Object>[];
      await runZonedGuarded(() async {
        final queue = SerialQueue();
        unawaited(queue.run<void>(() async => throw StateError('dropped')));
        var ran = false;
        await queue.run(() async => ran = true);
        expect(ran, isTrue);
        await pumpEventQueue();
      }, (error, stack) => unhandled.add(error));
      expect(unhandled, isEmpty);
    });

    test('idle waits for everything queued so far and never errors',
        () async {
      final queue = SerialQueue();
      final gate = Completer<void>();
      var idleDone = false;

      unawaited(queue.run(() async {
        await gate.future;
        throw StateError('fails after the gate');
      }));
      final idle = queue.idle.then((_) => idleDone = true);

      await pumpEventQueue();
      expect(idleDone, isFalse);
      gate.complete();
      await idle; // Must complete normally despite the failing operation.
      expect(idleDone, isTrue);
    });

    test('idle does not wait for operations enqueued after it is read',
        () async {
      final queue = SerialQueue();
      final gate = Completer<void>();
      final idle = queue.idle;
      final blocked = queue.run(() => gate.future);

      await idle; // Already complete; the blocked operation is not awaited.
      gate.complete();
      await blocked;
    });

    test('enqueueing from inside an operation runs after queued work',
        () async {
      final queue = SerialQueue();
      final events = <String>[];

      final outer = queue.run(() async {
        events.add('outer');
        unawaited(queue.run(() async => events.add('inner')));
      });
      final queued = queue.run(() async => events.add('queued'));

      await Future.wait([outer, queued]);
      await queue.idle;
      expect(events, ['outer', 'queued', 'inner']);
    });

    test('reset detaches new work from pending operations', () async {
      final queue = SerialQueue();
      final gate = Completer<void>();
      final events = <String>[];

      final pending = queue.run(() async {
        await gate.future;
        events.add('pending');
      });
      await pumpEventQueue();

      queue.reset();
      // New work must not wait for the gated pending operation.
      await queue.run(() async => events.add('after-reset'));
      expect(events, ['after-reset']);

      // The pending operation still runs to completion for its caller.
      gate.complete();
      await pending;
      expect(events, ['after-reset', 'pending']);
    });

    test('many operations keep their enqueue order', () async {
      final queue = SerialQueue();
      final order = <int>[];
      final futures = <Future<void>>[
        for (var i = 0; i < 50; i++)
          queue.run(() async {
            // Yield so a non-serial queue would interleave these.
            await Future<void>.value();
            order.add(i);
          }),
      ];
      await Future.wait(futures);
      expect(order, [for (var i = 0; i < 50; i++) i]);
    });
  });
}
