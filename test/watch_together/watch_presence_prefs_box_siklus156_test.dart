import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/features/watch_together/watch_presence_prefs.dart';
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('wpp156');
    Hive.init(dir.path);
    WatchPresencePrefs.notifier.value = false;
  });
  tearDown(() async {
    WatchPresencePrefs.notifier.value = false;
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign typed privacy_prefs init opted out, set zero-write', () async {
    final foreign = await Hive.openBox<String>('privacy_prefs');
    await foreign.put('k', 'v');
    WatchPresencePrefs.notifier.value = true;
    await WatchPresencePrefs.init();
    expect(WatchPresencePrefs.optedIn, isFalse);
    await WatchPresencePrefs.set(true);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });
  test('Object privacy_prefs stored true read, set round-trip', () async {
    final box = await Hive.openBox<Object>('privacy_prefs');
    await box.put('watch_presence_opt_in', true);
    await WatchPresencePrefs.init();
    expect(WatchPresencePrefs.optedIn, isTrue);
    await WatchPresencePrefs.set(false);
    expect(box.get('watch_presence_opt_in'), isFalse);
  });
  test('mistyped dynamic init opted out, set overwrites', () async {
    final box = await Hive.openBox<dynamic>('privacy_prefs');
    await box.put('watch_presence_opt_in', 'yes');
    WatchPresencePrefs.notifier.value = true;
    await WatchPresencePrefs.init();
    expect(WatchPresencePrefs.optedIn, isFalse);
    await WatchPresencePrefs.set(true);
    expect(box.get('watch_presence_opt_in'), isTrue);
  });
}
