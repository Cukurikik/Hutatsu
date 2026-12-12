import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/async/latest_only.dart';

void main() {
  group('LatestOnly', () {
    test('next token is current until a newer next supersedes it', () {
      final latest = LatestOnly();
      final first = latest.next();
      expect(latest.isCurrent(first), isTrue);

      final second = latest.next();
      expect(latest.isCurrent(first), isFalse);
      expect(latest.isCurrent(second), isTrue);
    });

    test('current captures without superseding earlier work', () {
      final latest = LatestOnly();
      final started = latest.next();
      final captured = latest.current;

      // Capturing the generation in effect must not orphan the work
      // that started it, and repeated captures are the same token.
      expect(latest.isCurrent(started), isTrue);
      expect(latest.isCurrent(captured), isTrue);
      expect(captured, started);
      expect(captured.hashCode, started.hashCode);
    });

    test('current before any next is superseded by the first next', () {
      final latest = LatestOnly();
      final captured = latest.current;
      expect(latest.isCurrent(captured), isTrue);

      latest.next();
      expect(latest.isCurrent(captured), isFalse);
    });

    test('invalidate supersedes every outstanding token', () {
      final latest = LatestOnly();
      final captured = latest.current;
      final started = latest.next();

      latest.invalidate();

      expect(latest.isCurrent(captured), isFalse);
      expect(latest.isCurrent(started), isFalse);
    });

    test('work captured after invalidate is current, old stays stale', () {
      final latest = LatestOnly();
      final old = latest.next();
      latest.invalidate();

      final fresh = latest.current;
      expect(latest.isCurrent(fresh), isTrue);
      expect(fresh, isNot(old));

      final newer = latest.next();
      expect(latest.isCurrent(fresh), isFalse);
      expect(latest.isCurrent(newer), isTrue);
      expect(latest.isCurrent(old), isFalse);
    });

    test('only the last of many sequential generations is current', () {
      final latest = LatestOnly();
      final tokens = [for (var i = 0; i < 50; i++) latest.next()];

      for (final token in tokens.take(49)) {
        expect(latest.isCurrent(token), isFalse);
      }
      expect(latest.isCurrent(tokens.last), isTrue);
      expect(tokens.toSet(), hasLength(50));
    });

    test('a token from another guard is never current here', () {
      final a = LatestOnly();
      final b = LatestOnly();
      final tokenA = a.next();
      final tokenB = b.next();

      expect(a.isCurrent(tokenB), isFalse);
      expect(b.isCurrent(tokenA), isFalse);
      expect(tokenA, isNot(tokenB));
    });

    test('tokens key a per-generation map like the integer did', () {
      final latest = LatestOnly();
      final inFlight = <LatestOnlyToken, String>{};
      final generation = latest.current;
      inFlight[generation] = 'request';

      // A second capture of the same generation finds the same entry;
      // after invalidation the new generation does not.
      expect(inFlight[latest.current], 'request');
      latest.invalidate();
      expect(inFlight[latest.current], isNull);
      expect(inFlight.remove(generation), 'request');
    });

    test('older work finishing after newer work is discarded', () async {
      final latest = LatestOnly();
      final applied = <String>[];
      final oldGate = Completer<String>();
      final newGate = Completer<String>();

      Future<void> run(LatestOnlyToken token, Future<String> work) async {
        final result = await work;
        if (latest.isCurrent(token)) applied.add(result);
      }

      final oldRun = run(latest.next(), oldGate.future);
      final newRun = run(latest.next(), newGate.future);

      newGate.complete('new');
      await newRun;
      oldGate.complete('old');
      await oldRun;

      expect(applied, ['new']);
    });

    test('invalidate mid-flight discards the pending result', () async {
      final latest = LatestOnly();
      final gate = Completer<String>();
      String? applied;

      final token = latest.next();
      final run = () async {
        final result = await gate.future;
        if (latest.isCurrent(token)) applied = result;
      }();

      latest.invalidate();
      gate.complete('late');
      await run;

      expect(applied, isNull);
    });

    test('progress callbacks stop once superseded', () async {
      final latest = LatestOnly();
      final progress = <int>[];
      final token = latest.next();
      bool isCurrent() => latest.isCurrent(token);

      void report(int value) {
        if (isCurrent()) progress.add(value);
      }

      report(1);
      await pumpEventQueue();
      report(2);
      latest.next();
      report(3);

      expect(progress, [1, 2]);
    });

    test('stale check can return null instead of applying', () async {
      final latest = LatestOnly();
      final gate = Completer<String>();

      Future<String?> run(LatestOnlyToken token) async {
        final result = await gate.future;
        if (!latest.isCurrent(token)) return null;
        return result;
      }

      final pending = run(latest.current);
      latest.invalidate();
      gate.complete('translated');

      expect(await pending, isNull);
    });

    test('repeated isCurrent checks have no side effect', () {
      final latest = LatestOnly();
      final token = latest.next();
      expect(latest.isCurrent(token), isTrue);
      expect(latest.isCurrent(token), isTrue);
      expect(latest.isCurrent(token), isTrue);
    });

    test('invalidate before first next and twice does not throw', () {
      final latest = LatestOnly();
      latest.invalidate();
      final first = latest.next();
      expect(latest.isCurrent(first), isTrue);
      latest.invalidate();
      latest.invalidate();
      expect(latest.isCurrent(first), isFalse);
      expect(latest.isCurrent(latest.next()), isTrue);
    });

    test('stale completing first is rejected while new is pending',
        () async {
      final latest = LatestOnly();
      final applied = <String>[];
      final oldGate = Completer<String>();
      final newGate = Completer<String>();
      Future<void> run(LatestOnlyToken token, Future<String> work) async {
        final result = await work;
        if (latest.isCurrent(token)) applied.add(result);
      }

      final oldRun = run(latest.next(), oldGate.future);
      final newRun = run(latest.next(), newGate.future);
      oldGate.complete('old');
      await oldRun;
      expect(applied, isEmpty);
      newGate.complete('new');
      await newRun;
      expect(applied, ['new']);
    });

    test('progress callbacks stop after invalidate', () {
      final latest = LatestOnly();
      final progress = <int>[];
      final token = latest.next();
      void report(int value) {
        if (latest.isCurrent(token)) progress.add(value);
      }

      report(1);
      latest.invalidate();
      report(2);
      expect(progress, [1]);
    });

    test('independent instances do not cross-invalidate', () async {
      final a = LatestOnly();
      final b = LatestOnly();
      final applied = <String>[];
      final gates = [
        Completer<String>(),
        Completer<String>(),
        Completer<String>(),
      ];
      Future<void> run(
        LatestOnly guard,
        LatestOnlyToken token,
        Future<String> work,
      ) async {
        final result = await work;
        if (guard.isCurrent(token)) applied.add(result);
      }

      final runs = [
        run(a, a.next(), gates[0].future),
        run(b, b.next(), gates[1].future),
        run(a, a.next(), gates[2].future),
      ];
      gates[0].complete('a1');
      gates[1].complete('b1');
      gates[2].complete('a2');
      await Future.wait(runs);
      expect(applied, ['b1', 'a2']);
    });

    test('stale error is not applied and new result still lands', () async {
      final latest = LatestOnly();
      final applied = <String>[];
      final errors = <Object>[];
      final oldGate = Completer<String>();
      final newGate = Completer<String>();
      Future<void> run(LatestOnlyToken token, Future<String> work) async {
        try {
          final result = await work;
          if (latest.isCurrent(token)) applied.add(result);
        } on Object catch (error) {
          if (latest.isCurrent(token)) errors.add(error);
        }
      }

      final oldRun = run(latest.next(), oldGate.future);
      final newRun = run(latest.next(), newGate.future);
      oldGate.completeError(StateError('stale'));
      newGate.complete('new');
      await Future.wait([oldRun, newRun]);
      expect(errors, isEmpty);
      expect(applied, ['new']);
    });

    test('error from the current token remains current in catch', () async {
      final latest = LatestOnly();
      final gate = Completer<String>();
      final token = latest.next();
      var currentInCatch = false;
      final run = () async {
        try {
          await gate.future;
        } on Object {
          currentInCatch = latest.isCurrent(token);
        }
      }();

      gate.completeError(StateError('current'));
      await run;
      expect(currentInCatch, isTrue);
    });

    test('reentrant next from progress invalidates the rest', () async {
      final latest = LatestOnly();
      final applied = <String>[];
      final token = latest.next();
      LatestOnlyToken? newer;
      void report(String value) {
        if (!latest.isCurrent(token)) return;
        applied.add(value);
        newer = latest.next();
      }

      report('progress');
      report('late-progress');
      if (latest.isCurrent(token)) applied.add('result');

      expect(applied, ['progress']);
      expect(latest.isCurrent(newer!), isTrue);
    });

    test('reverse-order completion applies only the last generation',
        () async {
      final latest = LatestOnly();
      final applied = <int>[];
      final gates = [for (var i = 0; i < 4; i++) Completer<int>()];
      Future<void> run(LatestOnlyToken token, Future<int> work) async {
        final result = await work;
        if (latest.isCurrent(token)) applied.add(result);
      }

      final runs = [
        for (var i = 0; i < 4; i++) run(latest.next(), gates[i].future),
      ];
      for (var i = 3; i >= 0; i--) {
        gates[i].complete(i);
      }
      await Future.wait(runs);
      expect(applied, [3]);
    });

    test('two captured works share a generation until invalidated',
        () async {
      final latest = LatestOnly();
      final applied = <String>[];
      final gates = [Completer<String>(), Completer<String>()];
      Future<void> run(Future<String> work) async {
        final token = latest.current;
        final result = await work;
        if (latest.isCurrent(token)) applied.add(result);
      }

      final runs = [run(gates[0].future), run(gates[1].future)];
      gates[0].complete('a');
      gates[1].complete('b');
      await Future.wait(runs);
      expect(applied, ['a', 'b']);

      final stale = latest.current;
      latest.invalidate();
      expect(latest.isCurrent(stale), isFalse);
      final staleAfterNext = latest.current;
      latest.next();
      expect(latest.isCurrent(staleAfterNext), isFalse);
    });

    test('result applied while current is not retroactively undone',
        () async {
      final latest = LatestOnly();
      final applied = <String>[];
      final gate = Completer<String>();
      final token = latest.next();
      final run = () async {
        final result = await gate.future;
        if (latest.isCurrent(token)) applied.add(result);
      }();

      gate.complete('first');
      await run;
      latest.next();
      expect(applied, ['first']);
    });
  });
}
