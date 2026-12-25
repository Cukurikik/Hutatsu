import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/tracker/tracker_switch_prefs.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('switch_box220');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('tertutup inert tanpa reopen', () async {
    expect(TrackerSwitchPrefs.lastTracker(), isNull);
    await TrackerSwitchPrefs.saveLastTracker('AniList');
    expect(TrackerSwitchPrefs.lastTracker(), isNull);
    expect(Hive.isBoxOpen(TrackerSwitchPrefs.boxName), isFalse);
  });

  for (final kind in ['dynamic', 'Object?', 'Object']) {
    test('box $kind sah terbaca-tertulis persisten', () async {
      if (kind == 'dynamic') {
        await Hive.openBox<dynamic>(TrackerSwitchPrefs.boxName);
      } else if (kind == 'Object?') {
        await Hive.openBox<Object?>(TrackerSwitchPrefs.boxName);
      } else {
        await Hive.openBox<Object>(TrackerSwitchPrefs.boxName);
      }
      await TrackerSwitchPrefs.saveLastTracker('AniList');
      expect(TrackerSwitchPrefs.lastTracker(), 'AniList');
      await TrackerSwitchPrefs.saveLastTracker(null);
      expect(TrackerSwitchPrefs.lastTracker(), isNull);
    });
  }

  test('box asing String inert zero-write utuh tanpa reopen', () async {
    final box = await Hive.openBox<String>(TrackerSwitchPrefs.boxName);
    await box.put('sentinel', 'keep');
    expect(TrackerSwitchPrefs.lastTracker(), isNull);
    await TrackerSwitchPrefs.saveLastTracker('AniList');
    await TrackerSwitchPrefs.saveLastTracker(null);
    expect(box.get('sentinel'), 'keep');
    expect(box.length, 1);
    expect(Hive.isBoxOpen(TrackerSwitchPrefs.boxName), isTrue);
  });

  test('mistyped default null lalu tertimpa sah', () async {
    await TrackerSwitchPrefs.init();
    await Hive.box<dynamic>(TrackerSwitchPrefs.boxName)
        .put('lastTracker', 42);
    expect(TrackerSwitchPrefs.lastTracker(), isNull);
    await TrackerSwitchPrefs.saveLastTracker('AniList');
    expect(TrackerSwitchPrefs.lastTracker(), 'AniList');
    await Hive.close();
    await TrackerSwitchPrefs.init();
    expect(TrackerSwitchPrefs.lastTracker(), 'AniList');
  });
}
