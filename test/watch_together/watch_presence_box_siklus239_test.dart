// Pin239 RB6: WatchPresencePrefs box privacy_prefs terbuka
// di bawah tipe nilai sah lain (bool/Object?) tidak boleh
// crash Hive.box polos; box asing fail-closed privasi:
// init opted-out, set(true) tidak opt-in tanpa persist,
// set(false) selalu berlaku, box asing utuh zero-write.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/features/watch_together/watch_presence_prefs.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('watch_presence_239');
    Hive.init(dir.path);
    WatchPresencePrefs.notifier.value = false;
  });

  tearDown(() async {
    WatchPresencePrefs.notifier.value = false;
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('Box<bool> sah: init membaca opt-in, set round-trip', () async {
    final box = await Hive.openBox<bool>(WatchPresencePrefs.boxName);
    await box.put('watch_presence_opt_in', true);
    await WatchPresencePrefs.init();
    expect(WatchPresencePrefs.optedIn, isTrue);
    await WatchPresencePrefs.set(false);
    expect(WatchPresencePrefs.optedIn, isFalse);
    expect(box.get('watch_presence_opt_in'), isFalse);
    await WatchPresencePrefs.set(true);
    expect(WatchPresencePrefs.optedIn, isTrue);
    expect(box.get('watch_presence_opt_in'), isTrue);
  });

  test('Box<Object?> sah: init membaca opt-in, set round-trip', () async {
    final box = await Hive.openBox<Object?>(WatchPresencePrefs.boxName);
    await box.put('watch_presence_opt_in', true);
    await WatchPresencePrefs.init();
    expect(WatchPresencePrefs.optedIn, isTrue);
    await WatchPresencePrefs.set(false);
    expect(WatchPresencePrefs.optedIn, isFalse);
    expect(box.get('watch_presence_opt_in'), isFalse);
  });

  test('box asing String fail-closed, utuh, opt-out selalu berlaku',
      () async {
    final box = await Hive.openBox<String>(WatchPresencePrefs.boxName);
    await box.put('watch_presence_opt_in', 'foreign');
    WatchPresencePrefs.notifier.value = true;
    await WatchPresencePrefs.init();
    expect(WatchPresencePrefs.optedIn, isFalse);
    await WatchPresencePrefs.set(true);
    expect(WatchPresencePrefs.optedIn, isFalse,
        reason: 'opt-in tanpa persist tidak boleh broadcast');
    expect(box.get('watch_presence_opt_in'), 'foreign');
    WatchPresencePrefs.notifier.value = true;
    await WatchPresencePrefs.set(false);
    expect(WatchPresencePrefs.optedIn, isFalse);
    expect(box.get('watch_presence_opt_in'), 'foreign');
    expect(box.length, 1);
  });
}
