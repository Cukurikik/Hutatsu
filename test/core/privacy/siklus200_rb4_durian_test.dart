// Siklus200 durian: SessionWipe.run awaited each wiper with no
// timeout. One hung wiper (a tracker/chat disconnect stuck on the
// network) blocked logout forever and every later wiper never
// ran, although run() documents that logout always completes
// locally and the caller states the local identity boundary must
// not depend on the network. Bound each wiper: a hung wiper is
// reported failed by name, later wipers still run, and run()
// returns. A slow wiper that lands after its timeout is not
// cancelled; the report honestly said failed at timeout time.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/privacy/session_wipe.dart';

void main() {
  test('hung wiper times out, later wipers still run', () async {
    final wiped = <String>[];
    final never = Completer<void>();
    final wipe = SessionWipe(
      [
        SessionWiper('hung', () => never.future),
        SessionWiper('after', () async => wiped.add('after')),
      ],
      wiperTimeout: const Duration(milliseconds: 50),
    );

    final report = await wipe.run().timeout(const Duration(seconds: 5));

    expect(wiped, ['after']);
    expect(report.failed, ['hung']);
    expect(report.clean, isFalse);
  });

  test('slow wiper inside the timeout still lands clean', () async {
    final wiped = <String>[];
    final wipe = SessionWipe(
      [
        SessionWiper('slow', () async {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          wiped.add('slow');
        }),
      ],
      wiperTimeout: const Duration(seconds: 5),
    );

    final report = await wipe.run();

    expect(wiped, ['slow']);
    expect(report.clean, isTrue);
  });

  test('throwing wiper still fails by name, rest still run', () async {
    final wiped = <String>[];
    final wipe = SessionWipe(
      [
        SessionWiper('broken', () async => throw StateError('gone')),
        SessionWiper('after', () async => wiped.add('after')),
      ],
      wiperTimeout: const Duration(seconds: 5),
    );

    final report = await wipe.run();

    expect(wiped, ['after']);
    expect(report.failed, ['broken']);
  });

  test('wiper landing after timeout is not cancelled', () async {
    final wiped = <String>[];
    final gate = Completer<void>();
    final wipe = SessionWipe(
      [
        SessionWiper('late', () async {
          await gate.future;
          wiped.add('late');
        }),
      ],
      wiperTimeout: const Duration(milliseconds: 50),
    );

    final report = await wipe.run().timeout(const Duration(seconds: 5));
    expect(report.failed, ['late']);
    expect(wiped, isEmpty);

    gate.complete();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(wiped, ['late']);
  });
}
