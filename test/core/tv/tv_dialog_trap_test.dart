import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/tv/tv_alert_dialog.dart';

void main() {
  setUp(() {
    sl.registerSingleton<AppMode>(const AppMode(isTv: true));
  });
  tearDown(sl.reset);

  Future<FocusNode> pumpDialog(WidgetTester tester) async {
    final outside = FocusNode(debugLabel: 'outside-tile');
    addTearDown(outside.dispose);
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Focus(
            focusNode: outside,
            child: Builder(
              builder: (context) => TextButton(
                onPressed: () => showTvAlertDialog<void>(
                  context,
                  title: 'Delete?',
                  body: const Text('Sure?'),
                  actions: [
                    TvAlertAction(
                      label: 'Cancel',
                      autofocus: true,
                      onTap: () {},
                    ),
                    TvAlertAction(label: 'Delete', primary: true, onTap: () {}),
                  ],
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return outside;
  }

  String? focusedLabel() =>
      FocusManager.instance.primaryFocus?.debugLabel;

  testWidgets('arrow traversal wraps inside dialog, never escapes',
      (tester) async {
    await pumpDialog(tester);
    expect(focusedLabel(), 'tv-alert-Cancel');
    for (var i = 0; i < 4; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(
        focusedLabel(),
        startsWith('tv-alert-'),
        reason: 'press $i escaped the dialog',
      );
    }
  });

  testWidgets('reclaim restores last focused action, not autofocus',
      (tester) async {
    final outside = await pumpDialog(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(focusedLabel(), 'tv-alert-Delete');
    // Something underneath steals focus; the trap must pull it back to
    // where the viewer was (Delete), not reset to Cancel.
    outside.requestFocus();
    await tester.pumpAndSettle();
    expect(focusedLabel(), 'tv-alert-Delete');
  });
}
