import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/home/library_filter.dart';
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ltp155');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign typed ui_prefs default order zero-write', () async {
    final foreign = await Hive.openBox<String>('ui_prefs');
    await foreign.put('k', 'v');
    expect(LibraryTabPrefs.order(), defaultLibraryTabIds);
    await LibraryTabPrefs.save(const [EntityId('all'), EntityId('status:watching')]);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });
  test('Object ui_prefs stored order read, save round-trip', () async {
    final box = await Hive.openBox<Object>('ui_prefs');
    await box.put('libTabOrder', ['all', 'status:watching']);
    expect(LibraryTabPrefs.order().take(2), ['all', 'status:watching']);
    await LibraryTabPrefs.save(const [EntityId('status:completed'), EntityId('all')]);
    expect(LibraryTabPrefs.order().take(2), ['status:completed', 'status:watching']);
  });
  test('mistyped dynamic default, overwrite; closed default', () async {
    final box = await Hive.openBox<dynamic>('ui_prefs');
    await box.put('libTabOrder', 'oops');
    expect(LibraryTabPrefs.order(), defaultLibraryTabIds);
    await LibraryTabPrefs.save(const [EntityId('all')]);
    expect(LibraryTabPrefs.order().take(2), ['status:watching', 'all']);
    await box.close();
    expect(LibraryTabPrefs.order(), defaultLibraryTabIds);
    await LibraryTabPrefs.save(const [EntityId('all')]);
  });
}
