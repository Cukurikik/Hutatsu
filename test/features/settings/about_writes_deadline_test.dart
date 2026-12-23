import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/settings/settings_screen.dart';
import 'package:url_launcher/url_launcher.dart';

// P0 RB4 isi ulang 23: About awaited the beta opt-in write and
// launchUrl with no catch/deadline/busy — a hung or throwing store
// or launcher was silent or unhandled, and a link that opened in
// neither mode was a dead tap with no explanation.
void main() {
  Future<void> pumpScreen(
    WidgetTester tester, {
    Future<void> Function(bool value)? setBetaOptIn,
    Future<bool> Function(Uri uri, LaunchMode mode)? openUrl,
  }) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: AboutSettingsScreen(
          actionTimeout: const Duration(milliseconds: 100),
          betaOptIn: () async => true,
          setBetaOptIn: setBetaOptIn,
          openUrl: openUrl,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Switch betaSwitch(WidgetTester tester) =>
      tester.widget<Switch>(find.byType(Switch));

  testWidgets('beta write hang hits deadline, error shown, retry lands',
      (tester) async {
    var calls = 0;
    Future<void> setBeta(bool v) {
      calls++;
      if (calls == 1) return Completer<void>().future;
      return Future<void>.value();
    }

    await pumpScreen(tester, setBetaOptIn: setBeta);
    expect(betaSwitch(tester).value, isTrue);
    await tester.tap(find.byType(Switch));
    await tester.pump();
    // Busy: switch disabled, a second tap must not race the write.
    expect(betaSwitch(tester).onChanged, isNull);
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(calls, 1);

    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(betaSwitch(tester).value, isTrue);

    await tester.tap(find.byType(Switch));
    await tester.pump();
    await tester.pump();
    expect(calls, 2);
    expect(betaSwitch(tester).value, isFalse);
  });

  testWidgets('beta write throw shows error, value unchanged, retry lands',
      (tester) async {
    var calls = 0;
    Future<void> setBeta(bool v) async {
      calls++;
      if (calls == 1) throw StateError('store gone');
    }

    await pumpScreen(tester, setBetaOptIn: setBeta);
    await tester.tap(find.byType(Switch));
    await tester.pump();
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(betaSwitch(tester).value, isTrue);

    await tester.tap(find.byType(Switch));
    await tester.pump();
    await tester.pump();
    expect(calls, 2);
    expect(betaSwitch(tester).value, isFalse);
  });

  testWidgets('link opening in neither mode shows honest error',
      (tester) async {
    var calls = 0;
    Future<bool> open(Uri uri, LaunchMode mode) async {
      calls++;
      return false;
    }

    await pumpScreen(tester, openUrl: open);
    await tester.tap(find.text('Website'));
    await tester.pump();
    await tester.pump();
    expect(calls, 2);
    expect(find.text('Something went wrong'), findsOneWidget);
  });
}
