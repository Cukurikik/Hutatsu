import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/torrent/torrent_prefs.dart';
import 'package:hutatsu/core/torrent/torrent_privacy.dart';
import 'package:hutatsu/core/torrent/torrent_service.dart';
import 'package:hutatsu/features/settings/torrent_settings_screen.dart';

class _Prefs extends TorrentPrefs {
  bool value = false;
  int calls = 0;
  bool hangOnce = false;
  @override
  bool get allowMobileData => value;
  @override
  Future<void> setAllowMobileData(bool v) {
    calls++;
    if (hangOnce && calls == 1) return Completer<void>().future;
    value = v;
    return Future<void>.value();
  }
}

class _Privacy extends TorrentPrivacy {
  @override
  bool get consented => false;
}

class _Service extends TorrentService {
  _Service(TorrentPrivacy privacy) : super(privacy: privacy);
  int clearCalls = 0;
  bool throwOnce = false;
  @override
  Future<void> clearCache() {
    clearCalls++;
    if (throwOnce && clearCalls == 1) {
      return Future<void>.error(StateError('cache unavailable'));
    }
    return Future<void>.value();
  }
}

// P0 RB4 isi ulang 19: every torrent settings action awaited its
// layer with no catch/deadline/busy — a hang left the switch dead
// with no explanation, a throw was unhandled, and clear-cache
// could not honestly report failure.
void main() {
  late _Prefs prefs;
  late _Service service;

  setUp(() async {
    await sl.reset();
    prefs = _Prefs();
    final privacy = _Privacy();
    service = _Service(privacy);
    sl.registerSingleton<TorrentPrefs>(prefs);
    sl.registerSingleton<TorrentPrivacy>(privacy);
    sl.registerSingleton<TorrentService>(service);
  });
  tearDown(() => sl.reset());

  testWidgets('hung mobile-data write hits deadline, error, retry lands',
      (tester) async {
    prefs.hangOnce = true;
    await tester.pumpWidget(
      const MaterialApp(
        home: TorrentSettingsScreen(
          actionTimeout: Duration(milliseconds: 100),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    expect(
      tester.widget<Switch>(find.byType(Switch).first).onChanged,
      isNull,
    );
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(prefs.value, isFalse);
    expect(
      tester.widget<Switch>(find.byType(Switch).first).onChanged,
      isNotNull,
    );
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(prefs.calls, 2);
    expect(prefs.value, isTrue);
  });

  testWidgets('clear cache throw shows error, no cleared claim, retry ok',
      (tester) async {
    service.throwOnce = true;
    await tester.pumpWidget(
      const MaterialApp(home: TorrentSettingsScreen()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear torrent cache'));
    await tester.pumpAndSettle();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(find.text('Torrent cache cleared'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear torrent cache'));
    await tester.pumpAndSettle();
    expect(service.clearCalls, 2);
    expect(find.text('Torrent cache cleared'), findsOneWidget);
  });
}
