import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/ui/detail_prefs.dart';

// Siklus127 lime: DetailPrefs used a plain Hive.box('ui_prefs')
// call in _open (init/setReverseEpisodesDefault) — a foreign-typed
// shared box crashed HiveError, and init cast the stored value
// `as bool` so a junk value crashed too. Fail closed: default
// off, writes inert zero-write, foreign box untouched, never
// reopened, in-memory session value still applies.
void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('detail127');
    Hive.init(dir.path);
    DetailPrefs.reverseEpisodesDefault = false;
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign-typed box: init defaults, write inert zero-write',
      () async {
    final foreign = await Hive.openBox<int>(DetailPrefs.boxName);
    await foreign.put('keep', 7);
    DetailPrefs.reverseEpisodesDefault = true;
    await DetailPrefs.init();
    expect(DetailPrefs.reverseEpisodesDefault, isFalse);
    await DetailPrefs.setReverseEpisodesDefault(true);
    expect(DetailPrefs.reverseEpisodesDefault, isFalse);
    expect(foreign.length, 1);
    expect(foreign.get('keep'), 7);
  });

  test('junk value defaults off, valid state round-trips', () async {
    final box = await Hive.openBox(DetailPrefs.boxName);
    await box.put('reverseEpisodesDefault', 42);
    DetailPrefs.reverseEpisodesDefault = true;
    await DetailPrefs.init();
    expect(DetailPrefs.reverseEpisodesDefault, isFalse);
    await DetailPrefs.setReverseEpisodesDefault(true);
    DetailPrefs.reverseEpisodesDefault = false;
    await DetailPrefs.init();
    expect(DetailPrefs.reverseEpisodesDefault, isTrue);
  });

  test('closed box init opens safely, setting survives re-init', () async {
    await DetailPrefs.init();
    expect(DetailPrefs.reverseEpisodesDefault, isFalse);
    await DetailPrefs.setReverseEpisodesDefault(true);
    DetailPrefs.reverseEpisodesDefault = false;
    await DetailPrefs.init();
    expect(DetailPrefs.reverseEpisodesDefault, isTrue);
  });
}
