import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/tracker/tracker_switch_prefs.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('rb5s214plum');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('pin214 box Object? sah terbaca-tertulis-terhapus', () async {
    final box = await Hive.openBox<Object?>(TrackerSwitchPrefs.boxName);
    await box.put('lastTracker', 'AniList');
    expect(TrackerSwitchPrefs.lastTracker(), 'AniList');
    await TrackerSwitchPrefs.saveLastTracker('MAL');
    expect(box.get('lastTracker'), 'MAL');
    await TrackerSwitchPrefs.saveLastTracker(null);
    expect(box.get('lastTracker'), isNull);
  });

  test('pin214 box Object sah terbaca-tertulis', () async {
    final box = await Hive.openBox<Object>(TrackerSwitchPrefs.boxName);
    await box.put('lastTracker', 'Simkl');
    expect(TrackerSwitchPrefs.lastTracker(), 'Simkl');
    await TrackerSwitchPrefs.saveLastTracker('AniList');
    expect(box.get('lastTracker'), 'AniList');
  });

  test('pin214 box asing int default zero-write utuh', () async {
    final box = await Hive.openBox<int>(TrackerSwitchPrefs.boxName);
    await box.put('sentinel', 7);
    expect(TrackerSwitchPrefs.lastTracker(), isNull);
    await TrackerSwitchPrefs.saveLastTracker('AniList');
    await TrackerSwitchPrefs.saveLastTracker(null);
    expect(box.get('sentinel'), 7);
    expect(box.length, 1);
  });

  test('pin214 mistyped default lalu tertimpa, tertutup default', () async {
    final box = await Hive.openBox(TrackerSwitchPrefs.boxName);
    await box.put('lastTracker', 42);
    expect(TrackerSwitchPrefs.lastTracker(), isNull);
    await TrackerSwitchPrefs.saveLastTracker('AniList');
    expect(TrackerSwitchPrefs.lastTracker(), 'AniList');
    await box.close();
    expect(TrackerSwitchPrefs.lastTracker(), isNull);
    await TrackerSwitchPrefs.saveLastTracker('MAL');
  });
}
