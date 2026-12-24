import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/prefs/list_sort.dart';

// Siklus120 lime: ListSortPrefs._box was a plain Hive.box call and the
// getters cast stored values directly — a foreign-typed ui_prefs box or
// junk-typed values from a bad write or hand-edited backup crashed
// HiveError/TypeError on read and save. Fail closed to the defaults
// (sortBy null, descending true), save inert zero-write, the foreign
// box untouched and never reopened.
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('list_sort120');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign-typed box: defaults, save inert, foreign untouched',
      () async {
    final foreign = await Hive.openBox<int>(ListSortPrefs.boxName);
    await foreign.put('keep', 7);
    expect(ListSortPrefs.sortBy, isNull);
    expect(ListSortPrefs.descending, isTrue);
    await ListSortPrefs.save(ListSort.title, false);
    expect(foreign.length, 1);
    expect(foreign.get('keep'), 7);
    expect(ListSortPrefs.sortBy, isNull);
    expect(ListSortPrefs.descending, isTrue);
  });

  test('junk-typed stored values read as defaults', () async {
    final box = await Hive.openBox(ListSortPrefs.boxName);
    await box.put('libSortBy', 42);
    await box.put('libSortDesc', 'yes');
    expect(ListSortPrefs.sortBy, isNull);
    expect(ListSortPrefs.descending, isTrue);
    await box.put('libSortBy', true);
    await box.put('libSortDesc', 0);
    expect(ListSortPrefs.sortBy, isNull);
    expect(ListSortPrefs.descending, isTrue);
  });

  test('unknown sort name still falls back to null', () async {
    final box = await Hive.openBox(ListSortPrefs.boxName);
    await box.put('libSortBy', 'bogus');
    await box.put('libSortDesc', false);
    expect(ListSortPrefs.sortBy, isNull);
    expect(ListSortPrefs.descending, isFalse);
  });

  test('valid values round-trip', () async {
    await Hive.openBox(ListSortPrefs.boxName);
    await ListSortPrefs.save(ListSort.score, false);
    expect(ListSortPrefs.sortBy, ListSort.score);
    expect(ListSortPrefs.descending, isFalse);
    await ListSortPrefs.save(ListSort.added, true);
    expect(ListSortPrefs.sortBy, ListSort.added);
    expect(ListSortPrefs.descending, isTrue);
  });
}
