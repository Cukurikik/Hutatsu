// Siklus255: SyncCollectionPrefs.hive() box bersama
// library_sync_meta asing/tertutup/junk harus fail-closed ke
// default enabled persis (doc: corrupt reads enabled), bukan
// throw HiveError yang melumpuhkan callback SyncEngine/UI.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/sync/sync_collection_prefs.dart';

void main() {
  late Directory tmp;
  late SyncCollectionPrefs prefs;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('sync255');
    Hive.init(tmp.path);
    prefs = SyncCollectionPrefs.hive();
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  test('box dynamic sah: opt-out round-trip + opt-in hapus flag',
      () async {
    final box = await Hive.openBox(SyncCollectionPrefs.boxName);
    await box.put('cursor:mylist', 'abc');
    expect(prefs.isEnabled('user-1', 'mylist'), isTrue);
    await prefs.setEnabled('user-1', 'mylist', enabled: false);
    expect(prefs.isEnabled('user-1', 'mylist'), isFalse);
    expect(prefs.isEnabled('user-2', 'mylist'), isTrue);
    await prefs.setEnabled('user-1', 'mylist', enabled: true);
    expect(prefs.isEnabled('user-1', 'mylist'), isTrue);
    expect(box.get('cursor:mylist'), 'abc');
  });

  test('Box<Object?> sah: round-trip', () async {
    await Hive.openBox<Object?>(SyncCollectionPrefs.boxName);
    await prefs.setEnabled('user-1', 'history', enabled: false);
    expect(prefs.isEnabled('user-1', 'history'), isFalse);
  });

  test('Box<bool> sah: round-trip', () async {
    await Hive.openBox<bool>(SyncCollectionPrefs.boxName);
    await prefs.setEnabled('user-1', 'history', enabled: false);
    expect(prefs.isEnabled('user-1', 'history'), isFalse);
    await prefs.setEnabled('user-1', 'history', enabled: true);
    expect(prefs.isEnabled('user-1', 'history'), isTrue);
  });

  test('Box<String> asing: default enabled, tulis zero-write utuh',
      () async {
    final box = await Hive.openBox<String>(SyncCollectionPrefs.boxName);
    await box.put('cursor:mylist', 'abc');
    expect(prefs.isEnabled('user-1', 'mylist'), isTrue);
    await prefs.setEnabled('user-1', 'mylist', enabled: false);
    expect(box.length, 1);
    expect(box.get('cursor:mylist'), 'abc');
    expect(prefs.isEnabled('user-1', 'mylist'), isTrue);
  });

  test('Box<int> asing: default enabled, tulis zero-write utuh',
      () async {
    final box = await Hive.openBox<int>(SyncCollectionPrefs.boxName);
    await box.put('cursorSeq', 42);
    expect(prefs.isEnabled('user-1', 'mylist'), isTrue);
    await prefs.setEnabled('user-1', 'mylist', enabled: false);
    expect(box.length, 1);
    expect(box.get('cursorSeq'), 42);
  });

  test('Box<List> asing: default enabled, tulis zero-write utuh',
      () async {
    final box = await Hive.openBox<List>(SyncCollectionPrefs.boxName);
    await box.put('k', [1, 2]);
    expect(prefs.isEnabled('user-1', 'mylist'), isTrue);
    await prefs.setEnabled('user-1', 'mylist', enabled: false);
    expect(box.length, 1);
  });

  test('junk salah-tipe di box dynamic: default enabled', () async {
    final box = await Hive.openBox(SyncCollectionPrefs.boxName);
    final key = SyncCollectionPrefs.keyFor('user-1', 'mylist');
    await box.put(key, 'yes');
    expect(prefs.isEnabled('user-1', 'mylist'), isTrue);
    await box.put(key, 1);
    expect(prefs.isEnabled('user-1', 'mylist'), isTrue);
  });

  test('box tertutup: read default, write reopen round-trip', () async {
    final box = await Hive.openBox(SyncCollectionPrefs.boxName);
    await prefs.setEnabled('user-1', 'mylist', enabled: false);
    await box.close();
    expect(prefs.isEnabled('user-1', 'mylist'), isTrue);
    await prefs.setEnabled('user-1', 'history', enabled: false);
    expect(prefs.isEnabled('user-1', 'history'), isFalse);
    expect(prefs.isEnabled('user-1', 'mylist'), isFalse);
  });
}
