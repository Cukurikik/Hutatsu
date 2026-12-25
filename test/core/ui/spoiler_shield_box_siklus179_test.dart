import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/spoiler_shield.dart';

void main() {
  late Directory dir;
  const profile = ProfileId('profile-a');
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('spoiler179');
    Hive.init(dir.path);
    SpoilerShieldPrefs.debugResetSession();
  });
  tearDown(() async {
    SpoilerShieldPrefs.debugResetSession();
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign typed ui_prefs reads OFF and setEnabled zero-write',
      () async {
    final foreign = await Hive.openBox<String>('ui_prefs');
    await foreign.put('k', 'v');
    expect(SpoilerShieldPrefs.enabledFor(profile, incognito: false), isFalse);
    await SpoilerShieldPrefs.setEnabled(profile, true, incognito: false);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
    expect(
      foreign.containsKey(SpoilerShieldPrefs.keyFor(profile)),
      isFalse,
    );
    expect(SpoilerShieldPrefs.enabledFor(profile, incognito: false), isFalse);
  });
  test('Object ui_prefs stored value read and overwritten', () async {
    final box = await Hive.openBox<Object>('ui_prefs');
    await box.put(SpoilerShieldPrefs.keyFor(profile), true);
    expect(SpoilerShieldPrefs.enabledFor(profile, incognito: false), isTrue);
    await SpoilerShieldPrefs.setEnabled(profile, false, incognito: false);
    expect(box.get(SpoilerShieldPrefs.keyFor(profile)), isFalse);
  });
  test('Object? ui_prefs value written and read back', () async {
    final box = await Hive.openBox<Object?>('ui_prefs');
    await SpoilerShieldPrefs.setEnabled(profile, true, incognito: false);
    expect(box.get(SpoilerShieldPrefs.keyFor(profile)), isTrue);
    expect(SpoilerShieldPrefs.enabledFor(profile, incognito: false), isTrue);
  });
  test('mistyped dynamic value reads OFF then overwritten', () async {
    final box = await Hive.openBox<dynamic>('ui_prefs');
    await box.put(SpoilerShieldPrefs.keyFor(profile), 'yes');
    expect(SpoilerShieldPrefs.enabledFor(profile, incognito: false), isFalse);
    await SpoilerShieldPrefs.setEnabled(profile, true, incognito: false);
    expect(box.get(SpoilerShieldPrefs.keyFor(profile)), isTrue);
    expect(SpoilerShieldPrefs.enabledFor(profile, incognito: false), isTrue);
  });
  test('incognito session-only with foreign box untouched', () async {
    final foreign = await Hive.openBox<String>('ui_prefs');
    await SpoilerShieldPrefs.setEnabled(profile, true, incognito: true);
    expect(SpoilerShieldPrefs.enabledFor(profile, incognito: true), isTrue);
    expect(foreign.length, 0);
    SpoilerShieldPrefs.resetSession();
    expect(SpoilerShieldPrefs.enabledFor(profile, incognito: true), isFalse);
  });
}
