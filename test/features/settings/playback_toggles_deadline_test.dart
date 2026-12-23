import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/features/settings/settings_screen.dart';

// P0 RB4 isi ulang 23: every Playback toggle awaited its prefs write
// with no catch/deadline/busy — a hung or throwing write was silent
// or unhandled, and all switches stayed tappable racing the write.
void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('playback_toggles23');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => dir.path,
    );
    Hive.init(dir.path);
    await Hive.openBox<dynamic>(PlaybackPrefs.boxName);
    if (!sl.isRegistered<PlaybackPrefs>()) {
      sl.registerSingleton<PlaybackPrefs>(PlaybackPrefs());
    }
    if (!sl.isRegistered<AppMode>()) {
      sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    }
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<void> pumpScreen(
    WidgetTester tester,
    Future<void> Function(Future<void> Function() write) toggleWrite,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: PlaybackSettingsScreen(
          actionTimeout: const Duration(milliseconds: 100),
          loadCacheBytes: () async => 0,
          toggleWrite: toggleWrite,
        ),
      ),
    );
    await tester.pump();
    await tester.scrollUntilVisible(find.text('Resume playback'), 300);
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

    await pumpScreen(tester, toggleWrite);
    expect(sl<PlaybackPrefs>().autoResume, isTrue);
    await tester.tap(find.text('Resume playback'));
    await tester.pump();
    // Busy: a second tap must not race the hung write.
    await tester.tap(find.text('Resume playback'));
    await tester.pump();
    expect(calls, 1);

    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(sl<PlaybackPrefs>().autoResume, isTrue);

    await tester.tap(find.text('Resume playback'));
    await tester.pump();
    await tester.pump();
    expect(calls, 2);
    // Retry landed through the runner and controls are live again.
    final switches = tester.widgetList<Switch>(find.byType(Switch));
    expect(switches.any((w) => w.onChanged != null), isTrue);
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('toggle throw shows error, value unchanged, retry lands',
      (tester) async {
    var calls = 0;
    Future<void> toggleWrite(Future<void> Function() write) async {
      calls++;
      if (calls == 1) throw StateError('prefs gone');
    }

    await pumpScreen(tester, toggleWrite);
    await tester.tap(find.text('Resume playback'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(sl<PlaybackPrefs>().autoResume, isTrue);

    await tester.tap(find.text('Resume playback'));
    await tester.pump();
    await tester.pump();
    expect(calls, 2);
    // Retry landed through the runner and controls are live again.
    final switches = tester.widgetList<Switch>(find.byType(Switch));
    expect(switches.any((w) => w.onChanged != null), isTrue);
    await tester.pump(const Duration(milliseconds: 200));
  });
}
