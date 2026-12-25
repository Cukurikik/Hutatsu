import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/features/watch_together/watch_presence_prefs.dart';
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('presence168');
    Hive.init(dir.path);
    WatchPresencePrefs.notifier.value = false;
  });
  tearDown(() async {
    WatchPresencePrefs.notifier.value = false;
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign int privacy_prefs fails closed zero-write', () async {
    final foreign = await Hive.openBox<int>(WatchPresencePrefs.boxName);
    await foreign.put('k', 7);
    WatchPresencePrefs.notifier.value = true;
    await WatchPresencePrefs.init();
    expect(WatchPresencePrefs.optedIn, isFalse);
    await WatchPresencePrefs.set(true);
    expect(WatchPresencePrefs.optedIn, isFalse);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
  });
  test('typed bool privacy_prefs sah terbaca (semantik siklus196)', () async {
    final foreign = await Hive.openBox<bool>(WatchPresencePrefs.boxName);
    await foreign.put('watch_presence_opt_in', true);
    await WatchPresencePrefs.init();
    expect(WatchPresencePrefs.optedIn, isTrue);
    await WatchPresencePrefs.set(false);
    expect(WatchPresencePrefs.optedIn, isFalse);
    expect(foreign.length, 1);
    expect(foreign.get('watch_presence_opt_in'), isFalse);
  });
  test('mistyped dynamic defaults, overwrite and re-read work', () async {
    final box = await Hive.openBox<dynamic>(WatchPresencePrefs.boxName);
    await box.put('watch_presence_opt_in', 'yes');
    WatchPresencePrefs.notifier.value = true;
    await WatchPresencePrefs.init();
    expect(WatchPresencePrefs.optedIn, isFalse);
    await WatchPresencePrefs.set(true);
    expect(WatchPresencePrefs.optedIn, isTrue);
    WatchPresencePrefs.notifier.value = false;
    await WatchPresencePrefs.init();
    expect(WatchPresencePrefs.optedIn, isTrue);
  });
  test('Object privacy_prefs read write round-trip', () async {
    await Hive.openBox<Object>(WatchPresencePrefs.boxName);
    await WatchPresencePrefs.set(true);
    expect(WatchPresencePrefs.optedIn, isTrue);
    WatchPresencePrefs.notifier.value = false;
    await WatchPresencePrefs.init();
    expect(WatchPresencePrefs.optedIn, isTrue);
  });
  test('Object? privacy_prefs read write round-trip', () async {
    await Hive.openBox<Object?>(WatchPresencePrefs.boxName);
    await WatchPresencePrefs.set(true);
    expect(WatchPresencePrefs.optedIn, isTrue);
    await WatchPresencePrefs.set(false);
    expect(WatchPresencePrefs.optedIn, isFalse);
  });
}
