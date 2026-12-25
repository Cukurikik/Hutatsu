import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/spoiler_shield.dart';
void main() {
  late Directory dir;
  const profile = ProfileId('profile-a');
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('spoiler172');
    Hive.init(dir.path);
    SpoilerShieldPrefs.debugResetSession();
  });
  tearDown(() async {
    SpoilerShieldPrefs.debugResetSession();
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign int ui box defaults zero-write', () async {
    final foreign = await Hive.openBox<int>(SpoilerShieldPrefs.boxName);
    await foreign.put('k', 7);
    expect(SpoilerShieldPrefs.enabledFor(profile, incognito: false), isFalse);
    await SpoilerShieldPrefs.setEnabled(profile, true, incognito: false);
    expect(SpoilerShieldPrefs.enabledFor(profile, incognito: false), isFalse);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
  });
  test('foreign bool ui box defaults zero-write', () async {
    final foreign = await Hive.openBox<bool>(SpoilerShieldPrefs.boxName);
    await foreign.put(SpoilerShieldPrefs.keyFor(profile), true);
    expect(SpoilerShieldPrefs.enabledFor(profile, incognito: false), isFalse);
    await SpoilerShieldPrefs.setEnabled(profile, false, incognito: false);
    expect(foreign.length, 1);
    expect(foreign.get(SpoilerShieldPrefs.keyFor(profile)), isTrue);
  });
  test('mistyped dynamic defaults, overwrite works', () async {
    final box = await Hive.openBox<dynamic>(SpoilerShieldPrefs.boxName);
    await box.put(SpoilerShieldPrefs.keyFor(profile), 'yes');
    expect(SpoilerShieldPrefs.enabledFor(profile, incognito: false), isFalse);
    await SpoilerShieldPrefs.setEnabled(profile, true, incognito: false);
    expect(SpoilerShieldPrefs.enabledFor(profile, incognito: false), isTrue);
    await SpoilerShieldPrefs.setEnabled(profile, false, incognito: false);
    expect(SpoilerShieldPrefs.enabledFor(profile, incognito: false), isFalse);
  });
  test('Object ui box read write round-trip', () async {
    await Hive.openBox<Object>(SpoilerShieldPrefs.boxName);
    await SpoilerShieldPrefs.setEnabled(profile, true, incognito: false);
    expect(SpoilerShieldPrefs.enabledFor(profile, incognito: false), isTrue);
  });
  test('Object? ui box read write, incognito session only', () async {
    final box = await Hive.openBox<Object?>(SpoilerShieldPrefs.boxName);
    await box.put(SpoilerShieldPrefs.keyFor(profile), true);
    expect(SpoilerShieldPrefs.enabledFor(profile, incognito: false), isTrue);
    await SpoilerShieldPrefs.setEnabled(profile, false, incognito: true);
    expect(SpoilerShieldPrefs.enabledFor(profile, incognito: true), isFalse);
    expect(box.get(SpoilerShieldPrefs.keyFor(profile)), isTrue);
  });
}
