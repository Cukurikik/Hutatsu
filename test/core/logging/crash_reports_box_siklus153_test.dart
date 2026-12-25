import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/logging/crash_reports.dart';
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('crash153');
    Hive.init(dir.path);
    CrashlyticsOptOut.resetForTest();
  });
  tearDown(() async {
    CrashlyticsOptOut.resetForTest();
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign typed privacy_prefs init opted out zero-write', () async {
    final foreign = await Hive.openBox<String>(CrashlyticsOptOut.boxName);
    await foreign.put('k', 'v');
    await CrashlyticsOptOut.init();
    expect(CrashlyticsOptOut.optedOut, isTrue);
    await CrashlyticsOptOut.set(false);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });
  test('Object privacy_prefs stored false read, write round-trip', () async {
    final box = await Hive.openBox<Object>(CrashlyticsOptOut.boxName);
    await box.put('crashlytics_opt_out', false);
    await CrashlyticsOptOut.init();
    expect(CrashlyticsOptOut.optedOut, isFalse);
    await CrashlyticsOptOut.set(true);
    expect(box.get('crashlytics_opt_out'), isTrue);
    CrashlyticsOptOut.resetForTest();
    await CrashlyticsOptOut.init();
    expect(CrashlyticsOptOut.optedOut, isTrue);
  });
  test('mistyped dynamic fails closed opted out, overwrite works', () async {
    final box = await Hive.openBox<dynamic>(CrashlyticsOptOut.boxName);
    await box.put('crashlytics_opt_out', 'yes');
    await CrashlyticsOptOut.init();
    expect(CrashlyticsOptOut.optedOut, isTrue);
    await CrashlyticsOptOut.set(false);
    expect(box.get('crashlytics_opt_out'), isFalse);
  });
}
