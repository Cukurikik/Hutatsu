import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/features/settings/settings_screen.dart';

// P0 RB4 isi ulang 21: Playback "Clear image & video cache" awaited
// MediaCache.clear() with no catch/deadline/busy — a hung or throwing
// clear was silent or unhandled, and the tile stayed tappable racing
// the clear, with no honest error path before the cleared claim.
void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('playback_cache21');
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
    Future<void> Function() clear,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: PlaybackSettingsScreen(
          actionTimeout: const Duration(milliseconds: 100),
          clearCache: clear,
          loadCacheBytes: () async => 1234567,
        ),
      ),
    );
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('Clear image & video cache'),
      300,
    );
    await tester.pump();
  }

  testWidgets('clear hang hits deadline, error shown, retry claims cleared',
      (tester) async {
    var calls = 0;
    Future<void> clear() {
      calls++;
      if (calls == 1) return Completer<void>().future;
      return Future<void>.value();
    }

    await pumpScreen(tester, clear);
    await tester.tap(find.text('Clear image & video cache'));
    await tester.pump();
    // Busy: a second tap must not race the hung clear.
    await tester.tap(find.text('Clear image & video cache'));
    await tester.pump();
    expect(calls, 1);

    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(find.text('Cache cleared'), findsNothing);

    await tester.tap(find.text('Clear image & video cache'));
    await tester.pump();
    await tester.pump();
    expect(calls, 2);
    expect(find.text('Cache cleared'), findsOneWidget);
  });

  testWidgets('clear throw shows error, no false cleared claim, retry lands',
      (tester) async {
    var calls = 0;
    Future<void> clear() async {
      calls++;
      if (calls == 1) throw StateError('cache gone');
    }

    await pumpScreen(tester, clear);
    await tester.tap(find.text('Clear image & video cache'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(find.text('Cache cleared'), findsNothing);

    await tester.tap(find.text('Clear image & video cache'));
    await tester.pump();
    await tester.pump();
    expect(calls, 2);
    expect(find.text('Cache cleared'), findsOneWidget);
  });
}
