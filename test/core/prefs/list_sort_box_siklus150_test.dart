import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/prefs/list_sort.dart';
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('listsort150');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign typed ui_prefs fails closed zero-write', () async {
    final foreign = await Hive.openBox<String>(ListSortPrefs.boxName);
    await foreign.put('k', 'v');
    expect(ListSortPrefs.sortBy, isNull);
    expect(ListSortPrefs.descending, isTrue);
    await ListSortPrefs.save(ListSort.title, false);
    expect(ListSortPrefs.sortBy, isNull);
    expect(ListSortPrefs.descending, isTrue);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });
  test('closed ui_prefs fails closed', () async {
    expect(ListSortPrefs.sortBy, isNull);
    expect(ListSortPrefs.descending, isTrue);
    await ListSortPrefs.save(ListSort.title, false);
    expect(ListSortPrefs.sortBy, isNull);
  });
  test('mistyped dynamic defaults, overwrite works', () async {
    final box = await Hive.openBox<dynamic>(ListSortPrefs.boxName);
    await box.put('libSortBy', 123);
    await box.put('libSortDesc', 'x');
    expect(ListSortPrefs.sortBy, isNull);
    expect(ListSortPrefs.descending, isTrue);
    await ListSortPrefs.save(ListSort.title, false);
    expect(ListSortPrefs.sortBy, ListSort.title);
    expect(ListSortPrefs.descending, isFalse);
  });
  test('Object ui_prefs read write', () async {
    await Hive.openBox<Object>(ListSortPrefs.boxName);
    await ListSortPrefs.save(ListSort.score, true);
    expect(ListSortPrefs.sortBy, ListSort.score);
    expect(ListSortPrefs.descending, isTrue);
  });
}
