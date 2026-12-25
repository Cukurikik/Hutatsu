import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/home/library_filter.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('libtab180');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign typed ui_prefs reads default and save zero-write', () async {
    final foreign = await Hive.openBox<String>('ui_prefs');
    await foreign.put('k', 'v');
    expect(LibraryTabPrefs.order(), defaultLibraryTabIds);
    await LibraryTabPrefs.save([EntityId('all')]);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
    expect(LibraryTabPrefs.order(), defaultLibraryTabIds);
  });
  test('Object ui_prefs stored order read and overwritten', () async {
    final box = await Hive.openBox<Object>('ui_prefs');
    await box.put('libTabOrder', ['all', 'status:watching']);
    expect(LibraryTabPrefs.order().take(2), ['all', 'status:watching']);
    await LibraryTabPrefs.save([EntityId('status:watching'), EntityId('all')]);
    expect(LibraryTabPrefs.order().take(2), ['status:watching', 'all']);
  });
  test('Object? ui_prefs order written and read back', () async {
    final box = await Hive.openBox<Object?>('ui_prefs');
    await LibraryTabPrefs.save([EntityId('all'), EntityId('status:watching')]);
    expect(box.get('libTabOrder'), isA<List>());
    expect(LibraryTabPrefs.order().take(2), ['all', 'status:watching']);
  });
  test('mistyped dynamic value reads default then overwritten', () async {
    final box = await Hive.openBox<dynamic>('ui_prefs');
    await box.put('libTabOrder', 'oops');
    expect(LibraryTabPrefs.order(), defaultLibraryTabIds);
    await LibraryTabPrefs.save([EntityId('all'), EntityId('status:watching')]);
    expect(LibraryTabPrefs.order().take(2), ['all', 'status:watching']);
  });
  test('closed ui_prefs reads default and save is no-op', () async {
    expect(LibraryTabPrefs.order(), defaultLibraryTabIds);
    await LibraryTabPrefs.save([EntityId('all')]);
    expect(LibraryTabPrefs.order(), defaultLibraryTabIds);
  });
}
