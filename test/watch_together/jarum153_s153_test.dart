// jarum153: WatchPresencePrefs atas box privacy_prefs yang
// terbuka tipe asing tidak boleh throw HiveError mentah.
// Doc: default OFF owner privacy gate, anything not exactly
// true reads as opted out. Tulis ke box asing zero-write,
// box asing utuh, notifier tidak dibalik tanpa persist.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:hutatsu/features/watch_together/watch_presence_prefs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum153');
    Hive.init(dir.path);
    WatchPresencePrefs.notifier.value = false;
  });

  tearDown(() async {
    WatchPresencePrefs.notifier.value = false;
    await Hive.close();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  group('jarum153 watch presence box tipe asing fail-closed', () {
    test('Box<String> asing: init opted-out, set zero-write utuh',
        () async {
      final foreign = await Hive.openBox<String>(WatchPresencePrefs.boxName);
      await foreign.put('foreign', 'keep');
      WatchPresencePrefs.notifier.value = true;

      await WatchPresencePrefs.init();
      expect(WatchPresencePrefs.optedIn, isFalse);

      await WatchPresencePrefs.set(true);
      expect(WatchPresencePrefs.optedIn, isFalse);
      expect(foreign.get('foreign'), 'keep');
      expect(foreign.length, 1);
    });

    test('Box<Object?> tersimpan true terbaca + tertulis', () async {
      final box = await Hive.openBox<Object?>(WatchPresencePrefs.boxName);
      await box.put('watch_presence_opt_in', true);

      await WatchPresencePrefs.init();
      expect(WatchPresencePrefs.optedIn, isTrue);

      await WatchPresencePrefs.set(false);
      expect(WatchPresencePrefs.optedIn, isFalse);
      expect(box.get('watch_presence_opt_in'), isFalse);
    });

    test('tertutup: init opted-out lalu set tertulis dynamic', () async {
      await WatchPresencePrefs.init();
      expect(WatchPresencePrefs.optedIn, isFalse);

      await WatchPresencePrefs.set(true);
      expect(WatchPresencePrefs.optedIn, isTrue);
      expect(
        Hive.box(WatchPresencePrefs.boxName).get('watch_presence_opt_in'),
        isTrue,
      );
    });

    test('Box<Object> tersimpan true terbaca + tertulis', () async {
      final box = await Hive.openBox<Object>(WatchPresencePrefs.boxName);
      await box.put('watch_presence_opt_in', true);

      await WatchPresencePrefs.init();
      expect(WatchPresencePrefs.optedIn, isTrue);

      await WatchPresencePrefs.set(false);
      expect(WatchPresencePrefs.optedIn, isFalse);
      expect(box.get('watch_presence_opt_in'), isFalse);
    });
  });
}
