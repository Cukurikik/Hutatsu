import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/privacy/session_wipe.dart';

// Siklus259: one slow wiper (a network revoke after the local delete)
// must not delay the credential wipes queued behind it. Every wiper
// starts at once; failures still report in registration order and
// run() still never throws.
void main() {
  test('a blocked wiper does not delay the wipes behind it', () async {
    final gate = Completer<void>();
    final wiped = <String>[];
    final wipe = SessionWipe([
      SessionWiper('slow', () async {
        await gate.future;
        wiped.add('slow');
      }),
      SessionWiper('after', () async => wiped.add('after')),
    ]);
    final running = wipe.run();
    await Future<void>.delayed(Duration.zero);
    expect(wiped, ['after']);
    gate.complete();
    final report = await running;
    expect(wiped, ['after', 'slow']);
    expect(report.clean, isTrue);
  });

  test('failures report in registration order, not completion order',
      () async {
    final gate = Completer<void>();
    final wipe = SessionWipe([
      SessionWiper('slow-broken', () async {
        await gate.future;
        throw StateError('store gone');
      }),
      SessionWiper('fast-broken', () async => throw StateError('gone too')),
      SessionWiper('fine', () async {}),
    ]);
    final running = wipe.run();
    await Future<void>.delayed(Duration.zero);
    gate.complete();
    final report = await running;
    expect(report.failed, ['slow-broken', 'fast-broken']);
    expect(report.clean, isFalse);
  });

  test('every wiper still runs and names stay in order', () async {
    final wiped = <String>[];
    final wipe = SessionWipe([
      SessionWiper('a', () async => wiped.add('a')),
      SessionWiper('b', () async => wiped.add('b')),
    ]);
    final report = await wipe.run();
    expect(wiped.toSet(), {'a', 'b'});
    expect(wipe.names, ['a', 'b']);
    expect(report.clean, isTrue);
  });
}
