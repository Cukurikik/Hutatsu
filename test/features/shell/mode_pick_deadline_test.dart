import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/zmode/zmode_prefs.dart';
import 'package:hutatsu/features/shell/mode_bar.dart';
import 'package:hutatsu/features/shell/root_shell.dart';

void main() {
  test('hanging mode write hits deadline and reports error', () async {
    var errors = 0;
    final landed = await runGuardedModePick(
      write: () => Completer<void>().future,
      timeout: const Duration(milliseconds: 50),
      onError: () => errors++,
    );
    expect(landed, isFalse);
    expect(errors, 1);
  });

  test('throwing mode write reports error, success lands', () async {
    var errors = 0;
    final failed = await runGuardedModePick(
      write: () async => throw StateError('box closed'),
      timeout: const Duration(seconds: 1),
      onError: () => errors++,
    );
    expect(failed, isFalse);
    expect(errors, 1);
    final landed = await runGuardedModePick(
      write: () async {},
      timeout: const Duration(seconds: 1),
      onError: () => errors++,
    );
    expect(landed, isTrue);
    expect(errors, 1);
  });

  testWidgets('mode pick hang shows honest snackbar, retry lands',
      (t) async {
    var calls = 0;
    var busy = false;
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => ModeBar(
            open: true,
            current: (ContentMode.anime, StreamKind.anime),
            onPicked: (m, k) async {
              if (busy) return;
              busy = true;
              await runGuardedModePick(
                write: () {
                  calls++;
                  return calls == 1
                      ? Completer<void>().future
                      : Future<void>.value();
                },
                timeout: const Duration(milliseconds: 100),
                onError: () => ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Something went wrong')),
                ),
              );
              busy = false;
            },
          ),
        ),
      ),
    ));
    await t.tap(find.text('Manga'));
    await t.pump();
    // Second pick while busy is refused.
    await t.tap(find.text('Novel'));
    await t.pump();
    expect(calls, 1);
    await t.pump(const Duration(milliseconds: 150));
    await t.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
    // Retry after deadline lands.
    await t.tap(find.text('Manga'));
    await t.pump();
    expect(calls, 2);
  });
}
