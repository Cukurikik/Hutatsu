import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/cache/profile_cache_purge.dart';

void main() {
  test('gate blocks synchronously and unblocks only when clean', () async {
    final gate = ProfileCachePurgeGate();
    expect(gate.readsAllowed, isTrue);
    final token = gate.begin();
    expect(gate.readsAllowed, isFalse);
    gate.complete(token, clean: false);
    expect(gate.readsAllowed, isFalse, reason: 'failed purge stays blocked');
    final retry = gate.begin();
    gate.complete(retry, clean: true);
    expect(gate.readsAllowed, isTrue);
  });

  test('older purge landing late cannot unblock a newer purge', () {
    final gate = ProfileCachePurgeGate();
    final first = gate.begin();
    final second = gate.begin();
    gate.complete(first, clean: true);
    expect(gate.readsAllowed, isFalse);
    gate.complete(second, clean: true);
    expect(gate.readsAllowed, isTrue);
  });

  test('every step runs and failures are named, never clean', () async {
    final ran = <String>[];
    final purge = ProfileCachePurge(
      steps: {
        'images': () async => ran.add('images'),
        'index': () async => throw StateError('disk'),
        'home': () async => ran.add('home'),
      },
    );
    final future = purge.purge(ProfileCachePurgeReason.profileSwitch);
    expect(purge.gate.readsAllowed, isFalse, reason: 'blocked synchronously');
    final result = await future;
    expect(ran, ['images', 'home']);
    expect(result.clean, isFalse);
    expect(result.failures, ['index']);
    expect(purge.gate.readsAllowed, isFalse);
    expect(purge.lastResult?.clean, isFalse);
  });

  test('clean purge unblocks and records the result', () async {
    final purge = ProfileCachePurge(
      steps: {'home': () async {}},
    );
    final result = await purge.purge(ProfileCachePurgeReason.logout);
    expect(result.clean, isTrue);
    expect(purge.gate.readsAllowed, isTrue);
  });

  test('concurrent purges serialise; reads wait for the latest', () async {
    final order = <String>[];
    final hold = Completer<void>();
    var calls = 0;
    final purge = ProfileCachePurge(
      steps: {
        'step': () async {
          calls++;
          order.add('start$calls');
          if (calls == 1) await hold.future;
          order.add('end$calls');
        },
      },
    );
    final first = purge.purge(ProfileCachePurgeReason.profileSwitch);
    final second = purge.purge(ProfileCachePurgeReason.kidsOrIncognito);
    await Future<void>.delayed(Duration.zero);
    expect(order, ['start1']);
    hold.complete();
    await first;
    expect(purge.gate.readsAllowed, isFalse, reason: 'second still pending');
    final secondResult = await second;
    expect(secondResult.clean, isTrue);
    expect(order, ['start1', 'end1', 'start2', 'end2']);
    expect(purge.gate.readsAllowed, isTrue);
  });
}
