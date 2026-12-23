import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/settings/settings_entries.dart';
import 'package:hutatsu/l10n/l10n.dart';

// P0 RB4 isi ulang 25: settings-entry toggles (notify / auto-update /
// choose-link) awaited their write with no catch/deadline/busy — a
// hung or throwing write was silent or unhandled and the switch
// stayed tappable racing it.
void main() {
  Future<void> pumpSwitch(
    WidgetTester tester,
    Future<void> Function(Future<void> Function() write) toggleWrite,
  ) async {
    var value = false;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setLocal) => ListTile(
              title: const Text('Auto-update extensions'),
              trailing: GuardedSettingsSwitch(
                value: value,
                actionTimeout: const Duration(milliseconds: 1000),
                toggleWrite: toggleWrite,
                onWrite: (v) async => value = v,
                onRefresh: () => setLocal(() {}),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('toggle hang hits deadline, error shown, retry lands',
      (tester) async {
    var calls = 0;
    Future<void> toggleWrite(Future<void> Function() write) {
      calls++;
      if (calls == 1) return Completer<void>().future;
      return Future<void>.value();
    }

    await pumpSwitch(tester, toggleWrite);
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(calls, 1);
    // Busy: the switch is disabled while the write hangs.
    expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNull);
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(calls, 1);

    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNotNull);

    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(calls, 2);
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('toggle throw shows error, retry lands', (tester) async {
    var calls = 0;
    Future<void> toggleWrite(Future<void> Function() write) async {
      calls++;
      if (calls == 1) throw StateError('prefs gone');
    }

    await pumpSwitch(tester, toggleWrite);
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);

    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(calls, 2);
    await tester.pump(const Duration(milliseconds: 200));
  });
}
