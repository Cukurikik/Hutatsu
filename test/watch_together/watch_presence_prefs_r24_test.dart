// R24 karakterisasi WatchPresencePrefs: opt-in presence
// watch-party sebelumnya nol test langsung. Dipin: default
// OFF, nilai tersimpan bukan persis `true` = OFF (fail-closed
// privasi), set() persisten lintas init, set nilai sama
// tidak notify.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/features/watch_together/watch_presence_prefs.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('watch_presence_r24');
    Hive.init(dir.path);
    WatchPresencePrefs.notifier.value = false;
  });

  tearDown(() async {
    WatchPresencePrefs.notifier.value = false;
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('fresh install defaults opted out', () async {
    await WatchPresencePrefs.init();
    expect(WatchPresencePrefs.optedIn, isFalse);
  });

  test('stored non-true values read as opted out', () async {
    final box = await Hive.openBox(WatchPresencePrefs.boxName);
    for (final junk in <Object>['yes', 1, 'true']) {
      await box.put('watch_presence_opt_in', junk);
      WatchPresencePrefs.notifier.value = true;
      await WatchPresencePrefs.init();
      expect(WatchPresencePrefs.optedIn, isFalse, reason: '$junk');
    }
  });

  test('set persists across re-init; same value does not notify', () async {
    await WatchPresencePrefs.init();
    var notifications = 0;
    void listener() => notifications++;
    WatchPresencePrefs.notifier.addListener(listener);
    addTearDown(
      () => WatchPresencePrefs.notifier.removeListener(listener),
    );

    await WatchPresencePrefs.set(true);
    expect(WatchPresencePrefs.optedIn, isTrue);
    expect(notifications, 1);

    await WatchPresencePrefs.set(true);
    expect(notifications, 1, reason: 'nilai sama = no-op');

    // Bukti persisten: notifier direset, init membaca box lagi.
    WatchPresencePrefs.notifier.value = false;
    await WatchPresencePrefs.init();
    expect(WatchPresencePrefs.optedIn, isTrue);

    await WatchPresencePrefs.set(false);
    WatchPresencePrefs.notifier.value = true;
    await WatchPresencePrefs.init();
    expect(WatchPresencePrefs.optedIn, isFalse);
  });
}
