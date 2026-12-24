import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/spoiler_shield.dart';

// Siklus130 lime: SpoilerShieldPrefs used a plain Hive.box call in
// _open/enabledFor — a foreign-typed open ui_prefs box crashed
// HiveError on the synchronous read used during list building and
// in setEnabled. Fail closed like nav_prefs (siklus129): reads
// default OFF, writes stay inert zero-write, foreign box untouched,
// never reopened.
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('spoiler130');
    Hive.init(dir.path);
    SpoilerShieldPrefs.debugResetSession();
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign-typed box: reads OFF, writes inert zero-write', () async {
    final foreign = await Hive.openBox<int>(SpoilerShieldPrefs.boxName);
    await foreign.put('keep', 7);
    const profile = ProfileId('profile-a');
    expect(
      SpoilerShieldPrefs.enabledFor(profile, incognito: false),
      isFalse,
    );
    await SpoilerShieldPrefs.setEnabled(profile, true, incognito: false);
    expect(
      SpoilerShieldPrefs.enabledFor(profile, incognito: false),
      isFalse,
    );
    expect(foreign.length, 1);
    expect(foreign.get('keep'), 7);
  });

  test('junk value reads OFF, valid state round-trips', () async {
    final box = await Hive.openBox(SpoilerShieldPrefs.boxName);
    const profile = ProfileId('profile-a');
    await box.put(SpoilerShieldPrefs.keyFor(profile), 42);
    expect(
      SpoilerShieldPrefs.enabledFor(profile, incognito: false),
      isFalse,
    );
    await SpoilerShieldPrefs.setEnabled(profile, true, incognito: false);
    expect(
      SpoilerShieldPrefs.enabledFor(profile, incognito: false),
      isTrue,
    );
    await SpoilerShieldPrefs.setEnabled(profile, false, incognito: false);
    expect(
      SpoilerShieldPrefs.enabledFor(profile, incognito: false),
      isFalse,
    );
  });

  test('closed box reads OFF; incognito stays session-only', () async {
    const profile = ProfileId('profile-a');
    expect(
      SpoilerShieldPrefs.enabledFor(profile, incognito: false),
      isFalse,
    );
    await SpoilerShieldPrefs.setEnabled(profile, true, incognito: true);
    expect(
      SpoilerShieldPrefs.enabledFor(profile, incognito: true),
      isTrue,
    );
    expect(Hive.isBoxOpen(SpoilerShieldPrefs.boxName), isFalse);
  });
}
