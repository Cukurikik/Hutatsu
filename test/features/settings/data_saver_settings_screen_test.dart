import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/ui/data_saver_prefs.dart';
import 'package:hutatsu/features/settings/data_saver_settings_screen.dart';

// P0 RB4 isi ulang 18: the Data Saver switch awaited the prefs write
// with no catch/deadline/busy — a hung or throwing write left the
// switch dead with no explanation, and the prefs layer's silent
// no-op (box unavailable) looked like a tap that did nothing.
void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('data_saver_screen_test');
    Hive.init(dir.path);
    await DataSaverPrefs.init();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  testWidgets('hung write hits deadline, error shown, retry lands',
      (tester) async {
    var calls = 0;
    Future<bool> seam(bool value) {
      calls++;
      if (calls == 1) return Completer<bool>().future;
      return DataSaverPrefs.setEnabled(value).then((_) => true);
    }

    await tester.pumpWidget(
      MaterialApp(
        home: DataSaverSettingsScreen(
          setEnabled: seam,
          actionTimeout: const Duration(milliseconds: 100),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(DataSaverPrefs.enabled, isFalse);

    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNull);

    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(DataSaverPrefs.enabled, isFalse);
    expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNotNull);

    await tester.runAsync(() async {
      await tester.tap(find.byType(Switch));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    expect(calls, 2);
    expect(DataSaverPrefs.enabled, isTrue);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
  });
}
