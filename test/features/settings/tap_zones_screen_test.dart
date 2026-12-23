import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/reading/tap_zones.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/settings/tap_zones_screen.dart';

// P0 RB4 isi ulang 20: assign/reset awaited the prefs write with no
// catch/deadline/busy — a hung or throwing write was silent or
// unhandled, and zones/mode/Reset stayed tappable racing the write.
void main() {
  TapZoneLayout load(TapLayoutId id) =>
      TapZoneLayout.defaultFor(EntityId(id));

  Widget app({
    required Future<void> Function() reset,
    Future<void> Function(TapZoneLayout)? save,
  }) => MaterialApp(
    home: TapZonesScreen(
      actionTimeout: const Duration(milliseconds: 100),
      loadLayout: load,
      resetLayout: reset,
      saveLayout: save ?? (_) async {},
    ),
  );

  testWidgets('reset hang hits deadline, error shown, retry claims reset',
      (tester) async {
    var calls = 0;
    Future<void> reset() {
      calls++;
      if (calls == 1) return Completer<void>().future;
      return Future<void>.value();
    }

    await tester.pumpWidget(app(reset: reset));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Reset'));
    await tester.pump();
    expect(
      tester.widget<TextButton>(find.byType(TextButton)).onPressed,
      isNull,
    );

    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(find.text('Tap zones reset'), findsNothing);
    expect(
      tester.widget<TextButton>(find.byType(TextButton)).onPressed,
      isNotNull,
    );

    await tester.tap(find.text('Reset'));
    await tester.pump();
    await tester.pump();
    expect(calls, 2);
    expect(find.text('Tap zones reset'), findsOneWidget);
  });

  testWidgets('assign throw shows error, no false saved claim, retry lands',
      (tester) async {
    var calls = 0;
    TapZoneLayout? saved;
    Future<void> save(TapZoneLayout layout) async {
      calls++;
      if (calls == 1) throw StateError('box gone');
      saved = layout;
    }

    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(reset: () async {}, save: save));
    await tester.pumpAndSettle();

    // Tap middle zone, pick a different action in the sheet.
    await tester.tap(find.text('Show/hide controls').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next chapter').last);
    await tester.pump();
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(saved, isNull);

    await tester.tap(find.text('Show/hide controls').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next chapter').last);
    await tester.pump();
    await tester.pump();
    expect(calls, 2);
    expect(saved, isNotNull);
    expect(saved!.zones[1].action, ReaderAction.nextChapter);
  });
}
