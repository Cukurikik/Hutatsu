import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/home_rows_prefs.dart';
import 'package:hutatsu/features/home/because_you_prefs.dart';
void main() {
  late Directory dir;
  const a = ProfileId('profile-a');
  const b = ProfileId('profile-b');
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('because168');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign int home_rows_prefs fails closed zero-write', () async {
    final foreign = await Hive.openBox<int>(HomeRowsPrefs.boxName);
    await foreign.put('k', 7);
    final rev = HomeRowsPrefs.revision.value;
    expect(BecauseYouPrefs.enabledFor(a), isTrue);
    await BecauseYouPrefs.setEnabledFor(a, false);
    expect(BecauseYouPrefs.enabledFor(a), isTrue);
    expect(HomeRowsPrefs.revision.value, rev);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
  });
  test('foreign bool home_rows_prefs fails closed zero-write', () async {
    final foreign = await Hive.openBox<bool>(HomeRowsPrefs.boxName);
    await foreign.put(BecauseYouPrefs.keyFor(a), false);
    final rev = HomeRowsPrefs.revision.value;
    expect(BecauseYouPrefs.enabledFor(a), isTrue);
    await BecauseYouPrefs.setEnabledFor(a, false);
    expect(HomeRowsPrefs.revision.value, rev);
    expect(foreign.length, 1);
  });
  test('mistyped dynamic defaults, overwrite per profile works', () async {
    final box = await Hive.openBox<dynamic>(HomeRowsPrefs.boxName);
    await box.put(BecauseYouPrefs.keyFor(a), 'x');
    expect(BecauseYouPrefs.enabledFor(a), isTrue);
    await BecauseYouPrefs.setEnabledFor(a, false);
    expect(BecauseYouPrefs.enabledFor(a), isFalse);
    expect(BecauseYouPrefs.enabledFor(b), isTrue);
  });
  test('Object home_rows_prefs read write round-trip', () async {
    await Hive.openBox<Object>(HomeRowsPrefs.boxName);
    await BecauseYouPrefs.setEnabledFor(a, false);
    expect(BecauseYouPrefs.enabledFor(a), isFalse);
    expect(BecauseYouPrefs.enabledFor(b), isTrue);
  });
  test('Object? home_rows_prefs read write round-trip', () async {
    await Hive.openBox<Object?>(HomeRowsPrefs.boxName);
    await BecauseYouPrefs.setEnabledFor(a, false);
    expect(BecauseYouPrefs.enabledFor(a), isFalse);
    await BecauseYouPrefs.setEnabledFor(a, true);
    expect(BecauseYouPrefs.enabledFor(a), isTrue);
  });
}
