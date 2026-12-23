import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/player/player_controls_config.dart';
import 'package:hutatsu/features/settings/player_controls_screen.dart';

// P0 RB4 isi ulang 20: _apply fire-and-forget setPlayerBar (UI
// optimistic, a throwing/hung save looked saved) and _reset
// awaited resetPlayerBar with no catch/deadline/busy.
void main() {
  PlayerControlsConfig custom() => const PlayerControlsConfig(
    top: ['info'],
    left: ['speed', 'tracks', 'quality', 'sources', 'more'],
    right: ['episodes', 'rotate', 'fit'],
  );

  Widget app({
    required Future<void> Function() reset,
    Future<void> Function(List<String>, List<String>, List<String>)? save,
  }) => MaterialApp(
    home: PlayerControlsScreen(
      actionTimeout: const Duration(milliseconds: 100),
      loadConfig: custom,
      resetBar: reset,
      saveBar: save ?? (_, _, _) async {},
    ),
  );

  testWidgets('reset hang hits deadline, error shown, retry resets',
      (tester) async {
    var calls = 0;
    Future<void> reset() {
      calls++;
      if (calls == 1) return Completer<void>().future;
      return Future<void>.value();
    }

    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(reset: reset));
    await tester.pumpAndSettle();
    expect(find.textContaining('1/5'), findsOneWidget);

    await tester.tap(find.text('Reset'));
    await tester.pump();
    expect(
      tester.widget<TextButton>(find.byType(TextButton)).onPressed,
      isNull,
    );

    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(find.textContaining('1/5'), findsOneWidget);
    expect(
      tester.widget<TextButton>(find.byType(TextButton)).onPressed,
      isNotNull,
    );

    await tester.tap(find.text('Reset'));
    await tester.pump();
    await tester.pump();
    expect(calls, 2);
    expect(find.textContaining('2/5'), findsOneWidget);
  });

  testWidgets('move save throw reverts layout, retry lands', (tester) async {
    var calls = 0;
    List<String>? savedTop;
    Future<void> save(
      List<String> top,
      List<String> left,
      List<String> right,
    ) async {
      calls++;
      if (calls == 1) throw StateError('box gone');
      savedTop = top;
    }

    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(reset: () async {}, save: save));
    await tester.pumpAndSettle();
    expect(find.textContaining('1/5'), findsOneWidget);

    // Move the only top-bar control to Hidden; save throws.
    await tester.tap(find.text('Move').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hidden').last);
    await tester.pump();
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(find.textContaining('1/5'), findsOneWidget);
    expect(savedTop, isNull);

    await tester.tap(find.text('Move').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hidden').last);
    await tester.pump();
    await tester.pump();
    expect(calls, 2);
    expect(savedTop, isEmpty);
    expect(find.textContaining('0/5'), findsOneWidget);
  });
}
