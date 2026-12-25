import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/ui/home_rows_prefs.dart';
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('homerows150');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign typed home_rows_prefs fails closed zero-write', () async {
    final foreign = await Hive.openBox<String>(HomeRowsPrefs.boxName);
    await foreign.put('k', 'v');
    final rev = HomeRowsPrefs.revision.value;
    expect(HomeRowsPrefs.savedFor('layout'), isNull);
    expect(await HomeRowsPrefs.save('layout', ['a']), isFalse);
    expect(await HomeRowsPrefs.resetFor('layout'), isFalse);
    expect(HomeRowsPrefs.revision.value, rev);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });
  test('closed home_rows_prefs fails closed', () async {
    final rev = HomeRowsPrefs.revision.value;
    expect(HomeRowsPrefs.savedFor('layout'), isNull);
    expect(await HomeRowsPrefs.save('layout', ['a']), isFalse);
    expect(await HomeRowsPrefs.resetFor('layout'), isFalse);
    expect(HomeRowsPrefs.revision.value, rev);
  });
  test('mistyped dynamic defaults, overwrite and reset work', () async {
    final box = await Hive.openBox<dynamic>(HomeRowsPrefs.boxName);
    await box.put(HomeRowsPrefs.keyFor(kDefaultProfileId, 'layout'), 123);
    expect(HomeRowsPrefs.savedFor('layout'), isNull);
    expect(await HomeRowsPrefs.save('layout', ['a', '!b']), isTrue);
    expect(HomeRowsPrefs.savedFor('layout'), ['a', '!b']);
    expect(await HomeRowsPrefs.resetFor('layout'), isTrue);
    expect(HomeRowsPrefs.savedFor('layout'), isNull);
  });
  test('Object home_rows_prefs read write delete', () async {
    await Hive.openBox<Object>(HomeRowsPrefs.boxName);
    expect(await HomeRowsPrefs.save('layout', ['x']), isTrue);
    expect(HomeRowsPrefs.savedFor('layout'), ['x']);
    expect(await HomeRowsPrefs.resetFor('layout'), isTrue);
    expect(HomeRowsPrefs.savedFor('layout'), isNull);
  });
}
