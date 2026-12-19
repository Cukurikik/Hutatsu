// UR15: D-pad focus memory per rail/dialog/sheet, back to the exact
// position after Detail. TvFocusRestore captures the leaf that opened
// an excursion and restores it when the excursion completes, gated to
// TV and fail-closed for stale/hidden/covered nodes.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/tv/tv_alert_dialog.dart';
import 'package:hutatsu/core/tv/tv_focus_restore.dart';

Widget _card(FocusNode node, String label, {VoidCallback? onTap}) {
  return Focus(
    focusNode: node,
    child: GestureDetector(onTap: onTap, child: Text(label)),
  );
}

String? _focusedLabel(WidgetTester tester) =>
    tester.binding.focusManager.primaryFocus?.debugLabel;

void main() {
  setUp(() {
    sl.registerSingleton<AppMode>(const AppMode(isTv: true));
  });
  tearDown(sl.reset);

  testWidgets('returning from a pushed page lands back on the same card',
      (tester) async {
    final cards = [
      for (var i = 0; i < 3; i++) FocusNode(debugLabel: 'card-$i'),
    ];
    addTearDown(() {
      for (final n in cards) {
        n.dispose();
      }
    });
    final detailNode = FocusNode(debugLabel: 'detail-play');
    addTearDown(detailNode.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Row(
              children: [
                for (var i = 0; i < 3; i++)
                  _card(cards[i], 'Card $i', onTap: () {
                    runWithTvFocusRestore<void>(
                      () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => Scaffold(
                            body: Focus(
                              focusNode: detailNode,
                              autofocus: true,
                              child: const Text('Detail'),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
      ),
    );
    cards[2].requestFocus();
    await tester.pump();
    expect(_focusedLabel(tester), 'card-2');

    await tester.tap(find.text('Card 2'));
    await tester.pumpAndSettle();
    expect(find.text('Detail'), findsOneWidget);
    expect(_focusedLabel(tester), 'detail-play');

    // A rail refresh underneath re-seeds focus to the first card while
    // Detail is open (the shell/content-scope behaviour that breaks
    // Flutter's own scope memory in the real app).
    cards[0].requestFocus();
    await tester.pump();
    detailNode.requestFocus();
    await tester.pump();

    Navigator.of(tester.element(find.text('Detail'))).pop();
    await tester.pumpAndSettle();
    expect(find.text('Detail'), findsNothing);
    expect(_focusedLabel(tester), 'card-2');
  });

  testWidgets('closing a TV alert dialog returns focus to its opener',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final opener = FocusNode(debugLabel: 'opener-tile');
    final other = FocusNode(debugLabel: 'other-tile');
    addTearDown(opener.dispose);
    addTearDown(other.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Column(
              children: [
                _card(opener, 'Open dialog', onTap: () {
                  showTvAlertDialog<void>(
                    context,
                    title: 'Heads up',
                    body: const Text('Body'),
                    actions: [
                      TvAlertAction(
                        label: 'OK',
                        primary: true,
                        autofocus: true,
                        onTap: () => Navigator.of(
                          context,
                          rootNavigator: true,
                        ).pop(),
                      ),
                    ],
                  );
                }),
                _card(other, 'Other tile'),
              ],
            ),
          ),
        ),
      ),
    );
    opener.requestFocus();
    await tester.pump();
    await tester.tap(find.text('Open dialog'));
    await tester.pumpAndSettle();
    expect(find.text('Heads up'), findsOneWidget);
    expect(_focusedLabel(tester), 'tv-alert-OK');

    // Underlying scope re-seeds to the other tile; the dialog claim
    // pulls focus back, but Flutter would now restore to that tile.
    other.requestFocus();
    await tester.pump();
    await tester.pump();
    expect(_focusedLabel(tester), 'tv-alert-OK');

    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Heads up'), findsNothing);
    expect(_focusedLabel(tester), 'opener-tile');
  });

  testWidgets('closing a bottom sheet returns focus to its opener',
      (tester) async {
    final opener = FocusNode(debugLabel: 'sheet-opener');
    final sheetNode = FocusNode(debugLabel: 'sheet-first');
    addTearDown(opener.dispose);
    addTearDown(sheetNode.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: _card(opener, 'Open sheet', onTap: () {
              runWithTvFocusRestore<void>(
                () => showModalBottomSheet<void>(
                  context: context,
                  builder: (_) => Focus(
                    focusNode: sheetNode,
                    autofocus: true,
                    child: const Text('Sheet body'),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
    opener.requestFocus();
    await tester.pump();
    await tester.tap(find.text('Open sheet'));
    await tester.pumpAndSettle();
    expect(_focusedLabel(tester), 'sheet-first');

    Navigator.of(tester.element(find.text('Sheet body'))).pop();
    await tester.pumpAndSettle();
    expect(_focusedLabel(tester), 'sheet-opener');
  });

  testWidgets('phone capture is inert: no restore, no keyboard trap',
      (tester) async {
    sl.unregister<AppMode>();
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    final node = FocusNode(debugLabel: 'phone-field');
    addTearDown(node.dispose);
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: _card(node, 'Field'))),
    );
    node.requestFocus();
    await tester.pump();
    final memory = TvFocusRestore.capture();
    expect(memory.hasMemory, isFalse);
    expect(tvFocusMemoryEnabled, isFalse);
  });

  testWidgets('scope focus is never remembered', (tester) async {
    final scope = FocusScopeNode(debugLabel: 'bare-scope');
    addTearDown(scope.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: FocusScope(node: scope, child: const Scaffold(body: Text('x'))),
      ),
    );
    scope.requestFocus();
    await tester.pump();
    expect(TvFocusRestore.capture().hasMemory, isFalse);
  });

  testWidgets('stale opener removed while away: restore is a quiet no-op',
      (tester) async {
    final opener = FocusNode(debugLabel: 'doomed-card');
    final survivor = FocusNode(debugLabel: 'survivor');
    addTearDown(opener.dispose);
    addTearDown(survivor.dispose);
    var showOpener = true;
    late StateSetter rebuild;

    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            rebuild = setState;
            return Scaffold(
              body: Column(
                children: [
                  if (showOpener) _card(opener, 'Doomed'),
                  _card(survivor, 'Survivor'),
                ],
              ),
            );
          },
        ),
      ),
    );
    opener.requestFocus();
    await tester.pump();
    final memory = TvFocusRestore.capture();
    expect(memory.hasMemory, isTrue);

    rebuild(() => showOpener = false);
    await tester.pump();
    survivor.requestFocus();
    await tester.pump();
    memory.restore();
    await tester.pumpAndSettle();
    expect(_focusedLabel(tester), 'survivor');
  });

  testWidgets('restore under a still-open popup does not steal focus',
      (tester) async {
    final opener = FocusNode(debugLabel: 'covered-opener');
    final popupNode = FocusNode(debugLabel: 'popup-first');
    addTearDown(opener.dispose);
    addTearDown(popupNode.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: _card(opener, 'Opener', onTap: () {
              showDialog<void>(
                context: context,
                builder: (_) => AlertDialog(
                  content: Focus(
                    focusNode: popupNode,
                    autofocus: true,
                    child: const Text('Popup'),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
    opener.requestFocus();
    await tester.pump();
    final memory = TvFocusRestore.capture();
    await tester.tap(find.text('Opener'));
    await tester.pumpAndSettle();
    expect(_focusedLabel(tester), 'popup-first');

    memory.restore();
    await tester.pumpAndSettle();
    expect(_focusedLabel(tester), 'popup-first');
  });

  testWidgets('error from the excursion passes through and still restores',
      (tester) async {
    final opener = FocusNode(debugLabel: 'error-opener');
    final elsewhere = FocusNode(debugLabel: 'elsewhere');
    addTearDown(opener.dispose);
    addTearDown(elsewhere.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [_card(opener, 'A'), _card(elsewhere, 'B')],
          ),
        ),
      ),
    );
    opener.requestFocus();
    await tester.pump();
    final gate = Completer<void>();
    final future = runWithTvFocusRestore<void>(() => gate.future);
    elsewhere.requestFocus();
    await tester.pump();
    expect(_focusedLabel(tester), 'elsewhere');
    gate.completeError(StateError('boom'));
    await expectLater(future, throwsStateError);
    await tester.pumpAndSettle();
    expect(_focusedLabel(tester), 'error-opener');
  });
}
