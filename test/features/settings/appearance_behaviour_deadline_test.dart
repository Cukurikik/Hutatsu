import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/features/settings/appearance_screen.dart';

// P0 RB4 isi ulang 21: Appearance Behaviour toggles (reverse
// episodes / haptics / coach marks) awaited their prefs write with
// no catch/deadline/busy — a hung or throwing write was silent or
// unhandled, and the switches stayed tappable racing the write.
void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('appearance21');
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
    Future<void> Function(bool) setHaptics,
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
          setHaptics: setHaptics,
          setCoachMarks: (_) async {},
          setReverseEpisodes: (_) async {},
        ),
      ),
    );
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('Haptic feedback'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
  }

  testWidgets('haptics hang hits deadline, error shown, retry lands',
      (tester) async {
    var calls = 0;
    bool? saved;
    Future<void> setHaptics(bool v) {
      calls++;
      if (calls == 1) return Completer<void>().future;
      saved = v;
      return Future<void>.value();
    }

    await pumpScreen(tester, setHaptics);
    await tester.tap(find.text('Haptic feedback'));
    await tester.pump();
    // Busy: a second tap must not race the hung write.
    await tester.tap(find.text('Haptic feedback'));
    await tester.pump();
    expect(calls, 1);

    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(saved, isNull);

    await tester.tap(find.text('Haptic feedback'));
    await tester.pump();
    await tester.pump();
    expect(calls, 2);
    expect(saved, isNotNull);
  });

  testWidgets('haptics throw shows error, no false claim, retry lands',
      (tester) async {
    var calls = 0;
    bool? saved;
    Future<void> setHaptics(bool v) async {
      calls++;
      if (calls == 1) throw StateError('box gone');
      saved = v;
    }

    await pumpScreen(tester, setHaptics);
    await tester.tap(find.text('Haptic feedback'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(saved, isNull);

    await tester.tap(find.text('Haptic feedback'));
    await tester.pump();
    await tester.pump();
    expect(calls, 2);
    expect(saved, isNotNull);
  });
}
