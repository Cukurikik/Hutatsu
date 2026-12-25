// Siklus196 durian: WatchPresencePrefs read/wrote its shared
// privacy_prefs box with plain Hive.box calls. When the box was
// already open typed compatibly with the bool value (Box<bool>,
// Box<Object?> or Box<Object>), Hive.box<dynamic> threw
// HiveError: init threw (blocking its boot stage) and ignored a
// stored explicit opt-in, set(false) early-returned as a no-op
// so the stored true survived and a later dynamic launch
// resumed broadcasting presence; an incompatible foreign box
// made init and set throw. Whitelist the bool-compatible box
// types for read+write, keep a foreign box fail-closed OFF and
// untouched, and keep valid dynamic boxes exactly as before.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/features/watch_together/watch_presence_prefs.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('siklus196_durian');
    Hive.init(dir.path);
    hiveBoxDir = dir.path;
    quarantinedBoxes.clear();
    WatchPresencePrefs.notifier.value = false;
  });
  tearDown(() async {
    WatchPresencePrefs.notifier.value = false;
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('bool box: stored opt-in honoured, opt-out durable', () async {
    final box = await Hive.openBox<bool>(WatchPresencePrefs.boxName);
    await box.put('watch_presence_opt_in', true);

    await WatchPresencePrefs.init();
    expect(WatchPresencePrefs.optedIn, isTrue);

    await WatchPresencePrefs.set(false);
    expect(WatchPresencePrefs.optedIn, isFalse);
    expect(box.get('watch_presence_opt_in'), isFalse);
  });

  test('Object? box: stored opt-out honoured, opt-in durable', () async {
    final box = await Hive.openBox<Object?>(WatchPresencePrefs.boxName);
    await box.put('watch_presence_opt_in', false);
    WatchPresencePrefs.notifier.value = true;

    await WatchPresencePrefs.init();
    expect(WatchPresencePrefs.optedIn, isFalse);

    await WatchPresencePrefs.set(true);
    expect(WatchPresencePrefs.optedIn, isTrue);
    expect(box.get('watch_presence_opt_in'), isTrue);
  });

  test('foreign String box: fail closed off, untouched', () async {
    final box = await Hive.openBox<String>(WatchPresencePrefs.boxName);
    await box.put('keep', 'mine');
    WatchPresencePrefs.notifier.value = true;

    await WatchPresencePrefs.init();
    expect(WatchPresencePrefs.optedIn, isFalse);

    await WatchPresencePrefs.set(true);
    // Main jarum153 semantics: foreign box zero-write and the
    // notifier does not flip without a successful persist.
    expect(WatchPresencePrefs.optedIn, isFalse);
    expect(box.get('keep'), 'mine');
    expect(box.containsKey('watch_presence_opt_in'), isFalse);
  });

  test('dynamic box: stored opt-in honoured, opt-out durable', () async {
    final box = await Hive.openBox(WatchPresencePrefs.boxName);
    await box.put('watch_presence_opt_in', true);

    await WatchPresencePrefs.init();
    expect(WatchPresencePrefs.optedIn, isTrue);

    await WatchPresencePrefs.set(false);
    expect(box.get('watch_presence_opt_in'), isFalse);
  });
}
