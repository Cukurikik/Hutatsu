import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/ui/home_rows_prefs.dart';
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('rows167');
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
    await HomeRowsPrefs.init();
    expect(HomeRowsPrefs.savedFor('layout'), isNull);
    expect(await HomeRowsPrefs.save('layout', ['a']), isFalse);
    expect(await HomeRowsPrefs.resetFor('layout'), isFalse);
    expect(HomeRowsPrefs.revision.value, rev);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
  });
  test('foreign bool home_rows_prefs fails closed zero-write', () async {
    final foreign = await Hive.openBox<bool>(HomeRowsPrefs.boxName);
    await foreign.put('k', true);
    final rev = HomeRowsPrefs.revision.value;
    await HomeRowsPrefs.init();
    expect(HomeRowsPrefs.savedFor('layout'), isNull);
    expect(await HomeRowsPrefs.save('layout', ['a']), isFalse);
    expect(await HomeRowsPrefs.resetFor('layout'), isFalse);
    expect(HomeRowsPrefs.revision.value, rev);
    expect(foreign.length, 1);
    expect(foreign.get('k'), isTrue);
  });
  test('mistyped dynamic defaults, save reset and re-read work', () async {
    final box = await Hive.openBox<dynamic>(HomeRowsPrefs.boxName);
    await box.put('layout', 42);
    expect(HomeRowsPrefs.savedFor('layout'), isNull);
    expect(await HomeRowsPrefs.save('layout', ['a', '!b']), isTrue);
    expect(HomeRowsPrefs.savedFor('layout'), ['a', '!b']);
    expect(await HomeRowsPrefs.resetFor('layout'), isTrue);
    expect(HomeRowsPrefs.savedFor('layout'), isNull);
  });
  test('Object home_rows_prefs read write reset round-trip', () async {
    await Hive.openBox<Object>(HomeRowsPrefs.boxName);
    expect(await HomeRowsPrefs.save('layout', ['x']), isTrue);
    expect(HomeRowsPrefs.savedFor('layout'), ['x']);
    expect(await HomeRowsPrefs.resetFor('layout'), isTrue);
    expect(HomeRowsPrefs.savedFor('layout'), isNull);
  });
  test('Object? home_rows_prefs read write reset round-trip', () async {
    await Hive.openBox<Object?>(HomeRowsPrefs.boxName);
    expect(await HomeRowsPrefs.save('layout', ['y', '!z']), isTrue);
    expect(HomeRowsPrefs.savedFor('layout'), ['y', '!z']);
    expect(await HomeRowsPrefs.resetFor('layout'), isTrue);
    expect(HomeRowsPrefs.savedFor('layout'), isNull);
  });
}
