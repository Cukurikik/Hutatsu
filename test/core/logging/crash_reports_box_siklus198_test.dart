import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/logging/crash_reports.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('crash198');
    Hive.init(dir.path);
    hiveBoxDir = dir.path;
    quarantinedBoxes.clear();
    CrashlyticsOptOut.resetForTest();
    CrashlyticsOptOut.persistRetryDelay = const Duration(hours: 1);
  });

  tearDown(() async {
    CrashlyticsOptOut.resetForTest();
    await Hive.deleteFromDisk();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('foreign typed privacy_prefs fails closed zero-write', () async {
    final box = await Hive.openBox<int>(CrashlyticsOptOut.boxName);
    await box.put('other', 7);
    await CrashlyticsOptOut.init();
    expect(CrashlyticsOptOut.optedOut, isTrue);
    await CrashlyticsOptOut.set(false);
    expect(box.length, 1);
    expect(box.get('other'), 7);
  });

  test('mistyped entry fails closed then overwritten', () async {
    final box = await Hive.openBox<dynamic>(CrashlyticsOptOut.boxName);
    await box.put('crashlytics_opt_out', 'yes-please');
    await CrashlyticsOptOut.init();
    expect(CrashlyticsOptOut.optedOut, isTrue);
    await CrashlyticsOptOut.set(false);
    expect(box.get('crashlytics_opt_out'), isFalse);
    await CrashlyticsOptOut.init();
    expect(CrashlyticsOptOut.optedOut, isFalse);
  });

  test('Object privacy_prefs honoured and written', () async {
    final box = await Hive.openBox<Object>(CrashlyticsOptOut.boxName);
    await box.put('crashlytics_opt_out', false);
    await CrashlyticsOptOut.init();
    expect(CrashlyticsOptOut.optedOut, isFalse);
    await CrashlyticsOptOut.set(true);
    expect(box.get('crashlytics_opt_out'), isTrue);
  });

  test('Object? privacy_prefs honoured and written', () async {
    final box = await Hive.openBox<Object?>(CrashlyticsOptOut.boxName);
    await box.put('crashlytics_opt_out', false);
    await CrashlyticsOptOut.init();
    expect(CrashlyticsOptOut.optedOut, isFalse);
    await CrashlyticsOptOut.set(true);
    expect(box.get('crashlytics_opt_out'), isTrue);
  });

  test('closed privacy_prefs opened as before', () async {
    await CrashlyticsOptOut.init();
    expect(CrashlyticsOptOut.optedOut, isFalse);
    await CrashlyticsOptOut.set(true);
    expect(
      Hive.box<dynamic>(CrashlyticsOptOut.boxName)
          .get('crashlytics_opt_out'),
      isTrue,
    );
  });
}
