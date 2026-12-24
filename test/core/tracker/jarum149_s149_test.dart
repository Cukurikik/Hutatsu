// jarum149: TrackerSwitchPrefs atas box tracker_switch_prefs
// yang terbuka tipe asing/tertutup tidak boleh throw
// HiveError mentah. Doc siklus123: normalisasi fail-closed
// kosong = own list; remembering optional, selecting a
// list must still work. Tulis ke box asing zero-write,
// box asing utuh.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/tracker/tracker_switch_prefs.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum149');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  group('jarum149 tracker_switch_prefs box tipe asing fail-closed', () {
    test('Box<String> asing: own list, zero-write, box utuh', () async {
      final foreign =
          await Hive.openBox<String>(TrackerSwitchPrefs.boxName);
      await foreign.put('foreign', 'keep');

      expect(TrackerSwitchPrefs.lastTracker(), isNull);
      await TrackerSwitchPrefs.saveLastTracker('AniList');
      await TrackerSwitchPrefs.saveLastTracker(null);

      expect(TrackerSwitchPrefs.lastTracker(), isNull);
      expect(foreign.get('foreign'), 'keep');
      expect(foreign.length, 1);
    });

    test('Box<Object?> terbaca-tertulis-terhapus', () async {
      final box =
          await Hive.openBox<Object?>(TrackerSwitchPrefs.boxName);
      await TrackerSwitchPrefs.saveLastTracker('AniList');
      expect(TrackerSwitchPrefs.lastTracker(), 'AniList');
      expect(box.get('lastTracker'), 'AniList');
      await TrackerSwitchPrefs.saveLastTracker(null);
      expect(TrackerSwitchPrefs.lastTracker(), isNull);
      expect(box.get('lastTracker'), isNull);
    });

    test('tertutup: own list, tulis degradasi tanpa throw', () async {
      expect(TrackerSwitchPrefs.lastTracker(), isNull);
      await TrackerSwitchPrefs.saveLastTracker('AniList');
      await TrackerSwitchPrefs.saveLastTracker(null);
      expect(TrackerSwitchPrefs.lastTracker(), isNull);
      expect(Hive.isBoxOpen(TrackerSwitchPrefs.boxName), isFalse);
    });

    test('dynamic dan Box<Object> sah terbaca-tertulis', () async {
      await Hive.openBox(TrackerSwitchPrefs.boxName);
      await TrackerSwitchPrefs.saveLastTracker('  MyAnimeList  ');
      expect(TrackerSwitchPrefs.lastTracker(), 'MyAnimeList');
      await Hive.close();
      Hive.init(dir.path);

      final box =
          await Hive.openBox<Object>(TrackerSwitchPrefs.boxName);
      expect(TrackerSwitchPrefs.lastTracker(), 'MyAnimeList');
      await TrackerSwitchPrefs.saveLastTracker('AniList');
      expect(box.get('lastTracker'), 'AniList');
      await TrackerSwitchPrefs.saveLastTracker('   ');
      expect(TrackerSwitchPrefs.lastTracker(), isNull);
      expect(box.get('lastTracker'), isNull);
    });
  });
}
