// Siklus197 durian: CrashlyticsOptOut read/wrote its shared
// privacy_prefs box with plain Hive.box calls. When the box was
// already open typed compatibly with the bool value (Box<bool>,
// Box<Object?> or Box<Object>), Hive.box<dynamic> threw
// HiveError: init ignored a stored explicit opt-in (fail-closed
// opted out forever) and an explicit opt-out set(true) never
// landed on disk, so a later dynamic launch resumed crash
// collection despite the user's opt-out; an incompatible
// foreign box burned bounded persist retries writing nothing.
// Whitelist the bool-compatible box types for read+write, keep
// a foreign box fail-closed opted out and untouched, and keep
// valid dynamic boxes exactly as before.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/logging/crash_reports.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('siklus197_durian');
    Hive.init(dir.path);
    hiveBoxDir = dir.path;
    quarantinedBoxes.clear();
    CrashlyticsOptOut.resetForTest();
    CrashlyticsOptOut.persistRetryDelay = const Duration(milliseconds: 1);
  });
  tearDown(() async {
    CrashlyticsOptOut.resetForTest();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('bool box: stored opt-in honoured, opt-out durable', () async {
    final box = await Hive.openBox<bool>(CrashlyticsOptOut.boxName);
    await box.put('crashlytics_opt_out', false);

    await CrashlyticsOptOut.init();
    expect(CrashlyticsOptOut.optedOut, isFalse);

    await CrashlyticsOptOut.set(true);
    expect(CrashlyticsOptOut.optedOut, isTrue);
    expect(box.get('crashlytics_opt_out'), isTrue);
  });

  test('Object? box: stored opt-out honoured, opt-in durable', () async {
    final box = await Hive.openBox<Object?>(CrashlyticsOptOut.boxName);
    await box.put('crashlytics_opt_out', true);
    CrashlyticsOptOut.notifier.value = false;

    await CrashlyticsOptOut.init();
    expect(CrashlyticsOptOut.optedOut, isTrue);

    await CrashlyticsOptOut.set(false);
    expect(CrashlyticsOptOut.optedOut, isFalse);
    expect(box.get('crashlytics_opt_out'), isFalse);
  });

  test('foreign String box: fail closed opted out, untouched', () async {
    final box = await Hive.openBox<String>(CrashlyticsOptOut.boxName);
    await box.put('keep', 'mine');

    await CrashlyticsOptOut.init();
    expect(CrashlyticsOptOut.optedOut, isTrue);

    await CrashlyticsOptOut.set(false);
    expect(CrashlyticsOptOut.optedOut, isFalse);
    expect(box.get('keep'), 'mine');
    expect(box.containsKey('crashlytics_opt_out'), isFalse);
  });

  test('dynamic box: stored opt-in honoured, opt-out durable', () async {
    final box = await Hive.openBox(CrashlyticsOptOut.boxName);
    await box.put('crashlytics_opt_out', false);

    await CrashlyticsOptOut.init();
    expect(CrashlyticsOptOut.optedOut, isFalse);

    await CrashlyticsOptOut.set(true);
    expect(box.get('crashlytics_opt_out'), isTrue);
  });
}
