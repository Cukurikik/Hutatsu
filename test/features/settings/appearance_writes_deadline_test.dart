import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/features/settings/appearance_screen.dart';

// P0 RB4 isi ulang 22: the remaining Appearance writes outside the
// Behaviour toggles (isi ulang 21) — profile theme (accent /
// Material You / AMOLED), spoiler shield, background colour,
// animation style and the theme/display switches — awaited their
// write with no catch/deadline/busy. A hung spoiler write stuck its
// busy flag forever; the rest were silent or unhandled and stayed
// tappable racing the write.
void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('appearance22');
    Hive.init(dir.path);
    await Hive.openBox<dynamic>('theme_prefs');
    await Hive.openBox<dynamic>('ui_prefs');
    await Hive.openBox<dynamic>('playback_prefs');
    await Hive.openBox<dynamic>('app_font_prefs');
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<void> pumpScreen(
    WidgetTester tester,
    Future<void> Function() writeTheme,
  ) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(0.8)),
          child: child!,
        ),
        home: AppearanceScreen(
          actionTimeout: const Duration(milliseconds: 100),
          setHaptics: (_) async {},
          setCoachMarks: (_) async {},
          setReverseEpisodes: (_) async {},
          writeProfileTheme: writeTheme,
        ),
      ),
    );
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('Pure black background'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
  }

  testWidgets('theme write hang hits deadline, error shown, retry lands',
      (tester) async {
    var calls = 0;
    Future<void> writeTheme() {
      calls++;
      if (calls == 1) return Completer<void>().future;
      return Future<void>.value();
    }

    await pumpScreen(tester, writeTheme);
    await tester.tap(find.text('Pure black background'));
    await tester.pump();
    // Busy: a second tap must not race the hung write.
    await tester.tap(find.text('Pure black background'));
    await tester.pump();
    expect(calls, 1);

    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);

    await tester.tap(find.text('Pure black background'));
    await tester.pump();
    await tester.pump();
    expect(calls, 2);
  });

  testWidgets('theme write throw shows error, retry lands', (tester) async {
    var calls = 0;
    Future<void> writeTheme() async {
      calls++;
      if (calls == 1) throw StateError('profile gone');
    }

    await pumpScreen(tester, writeTheme);
    await tester.tap(find.text('Pure black background'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);

    await tester.tap(find.text('Pure black background'));
    await tester.pump();
    await tester.pump();
    expect(calls, 2);
  });
}
