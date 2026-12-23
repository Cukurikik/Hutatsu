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

// P0 RB4 isi ulang 25: Playback countdown/MegaSkip slider writes and
// the mpv preset apply awaited prefs with no catch/deadline/busy — a
// hung or throwing write was silent or unhandled, and other pickers
// stayed openable racing the write.
void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('playback_sliders25');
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
          actionTimeout: const Duration(milliseconds: 1000),
          loadCacheBytes: () async => 0,
          toggleWrite: toggleWrite,
        ),
      ),
    );
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('Next Episode countdown'),
      300,
    );
    await tester.pump();
  }

  Future<void> dragCountdown(WidgetTester tester) async {
    await tester.drag(find.byType(Slider).first, const Offset(120, 0));
    await tester.pump();
  }

  testWidgets('slider hang hits deadline, error shown, retry lands',
      (tester) async {
    var calls = 0;
    Future<void> toggleWrite(Future<void> Function() write) {
      calls++;
      if (calls == 1) return Completer<void>().future;
      return Future<void>.value();
    }

    await pumpScreen(tester, toggleWrite);
    await dragCountdown(tester);
    expect(calls, 1);
    // Busy: the mpv preset picker must not open while the write hangs.
    await tester.scrollUntilVisible(find.text('mpv quality preset'), -300);
    await tester.pump();
    await tester.tap(find.text('mpv quality preset').first);
    await tester.pump();
    expect(find.text('Default'), findsNothing);

    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Next Episode countdown'),
      300,
    );
    await tester.pump();
    await dragCountdown(tester);
    expect(calls, 2);
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('slider throw shows error, retry lands', (tester) async {
    var calls = 0;
    Future<void> toggleWrite(Future<void> Function() write) async {
      calls++;
      if (calls == 1) throw StateError('prefs gone');
    }

    await pumpScreen(tester, toggleWrite);
    await dragCountdown(tester);
    expect(find.text('Something went wrong'), findsOneWidget);

    await dragCountdown(tester);
    expect(calls, 2);
    await tester.pump(const Duration(milliseconds: 200));
  });
}
