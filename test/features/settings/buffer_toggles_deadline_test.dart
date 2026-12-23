import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/features/settings/buffer_cache_screen.dart';

// P0 RB4 isi ulang 24: Buffer & Cache toggle/reset writes awaited
// prefs with no catch/deadline/busy — a hung or throwing write was
// silent or unhandled, and every switch stayed tappable racing it.
class _Prefs extends PlaybackPrefs {
  @override
  bool get customBufferEnabled => false;
  @override
  int get customBufMinSecs => 50;
  @override
  int get customBufMaxSecs => 60;
  @override
  int get customBufStartSecs => 3;
  @override
  int get customBufRebufferSecs => 5;
  @override
  int get customBufBackSecs => 30;
  @override
  int get customBufMemoryMb => 128;
  @override
  bool get cacheNextEpisodeEarly => false;
}

void main() {
  setUp(() async {
    sl.registerSingleton<PlaybackPrefs>(_Prefs());
  });
  tearDown(() async => sl.reset());

  Future<void> pumpScreen(
    WidgetTester tester,
    Future<void> Function(Future<void> Function() write) toggleWrite,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: BufferCacheScreen(
          showCaches: false,
          actionTimeout: const Duration(milliseconds: 100),
          toggleWrite: toggleWrite,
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

    await pumpScreen(tester, toggleWrite);
    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    expect(calls, 1);
    // Busy: switches are disabled while the write hangs.
    final switches = tester.widgetList<Switch>(find.byType(Switch));
    expect(switches.every((w) => w.onChanged == null), isTrue);
    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    expect(calls, 1);

    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);

    await tester.tap(find.byType(Switch).first);
    await tester.pump();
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

    await pumpScreen(tester, toggleWrite);
    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);

    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    await tester.pump();
    expect(calls, 2);
    await tester.pump(const Duration(milliseconds: 200));
  });
}
