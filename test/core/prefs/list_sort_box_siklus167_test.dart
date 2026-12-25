import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/prefs/list_sort.dart';
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('sort167');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign int ui_prefs fails closed zero-write', () async {
    final foreign = await Hive.openBox<int>(ListSortPrefs.boxName);
    await foreign.put('k', 7);
    expect(ListSortPrefs.sortBy, isNull);
    expect(ListSortPrefs.descending, isTrue);
    await ListSortPrefs.save(ListSort.title, false);
    expect(ListSortPrefs.sortBy, isNull);
    expect(ListSortPrefs.descending, isTrue);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
  });
  test('foreign bool ui_prefs fails closed zero-write', () async {
    final foreign = await Hive.openBox<bool>(ListSortPrefs.boxName);
    await foreign.put('k', true);
    expect(ListSortPrefs.sortBy, isNull);
    expect(ListSortPrefs.descending, isTrue);
    await ListSortPrefs.save(ListSort.title, false);
    expect(foreign.length, 1);
    expect(foreign.get('k'), isTrue);
  });
  test('mistyped dynamic defaults, overwrite and re-read work', () async {
    final box = await Hive.openBox<dynamic>(ListSortPrefs.boxName);
    await box.put('libSortBy', 42);
    await box.put('libSortDesc', 'x');
    expect(ListSortPrefs.sortBy, isNull);
    expect(ListSortPrefs.descending, isTrue);
    await ListSortPrefs.save(ListSort.title, false);
    expect(ListSortPrefs.sortBy, ListSort.title);
    expect(ListSortPrefs.descending, isFalse);
  });
  test('Object ui_prefs read write round-trip', () async {
    await Hive.openBox<Object>(ListSortPrefs.boxName);
    await ListSortPrefs.save(ListSort.added, false);
    expect(ListSortPrefs.sortBy, ListSort.added);
    expect(ListSortPrefs.descending, isFalse);
  });
  test('Object? ui_prefs read write round-trip', () async {
    await Hive.openBox<Object?>(ListSortPrefs.boxName);
    await ListSortPrefs.save(ListSort.score, true);
    expect(ListSortPrefs.sortBy, ListSort.score);
    expect(ListSortPrefs.descending, isTrue);
  });
}
