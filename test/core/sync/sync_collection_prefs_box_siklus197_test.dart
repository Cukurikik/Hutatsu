import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/sync/sync_collection_prefs.dart';
import 'package:hutatsu/core/sync/sync_types.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('synccoll197');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed library_sync_meta fails closed zero-write', () async {
    final box = await Hive.openBox<int>(SyncCollectionPrefs.boxName);
    await box.put('other', 7);
    final prefs = SyncCollectionPrefs.hive();
    expect(prefs.isEnabled('user1', 'mylist'), isTrue);
    expect(prefs.isOptedOut('user1', 'mylist'), isFalse);
    await expectLater(prefs.setEnabled('user1', 'mylist', enabled: false), throwsA(isA<SyncException>()));
    await expectLater(prefs.setEnabled('user1', 'mylist', enabled: true), throwsA(isA<SyncException>()));
    expect(box.length, 1);
    expect(box.get('other'), 7);
  });

  test('mistyped entry defaults then overwritten', () async {
    final box = await Hive.openBox<dynamic>(SyncCollectionPrefs.boxName);
    final prefs = SyncCollectionPrefs.hive();
    await prefs.setEnabled('user1', 'mylist', enabled: false);
    expect(prefs.isOptedOut('user1', 'mylist'), isTrue);
    await box.put(
      SyncCollectionPrefs.keyFor('user1', 'mylist'),
      'yes',
    );
    expect(prefs.isEnabled('user1', 'mylist'), isTrue);
    await prefs.setEnabled('user1', 'mylist', enabled: false);
    expect(prefs.isOptedOut('user1', 'mylist'), isTrue);
    await prefs.setEnabled('user1', 'mylist', enabled: true);
    expect(prefs.isEnabled('user1', 'mylist'), isTrue);
    expect(
      box.containsKey(SyncCollectionPrefs.keyFor('user1', 'mylist')),
      isFalse,
    );
  });

  test('Object library_sync_meta read write delete', () async {
    await Hive.openBox<Object>(SyncCollectionPrefs.boxName);
    final prefs = SyncCollectionPrefs.hive();
    await prefs.setEnabled('user1', 'history', enabled: false);
    expect(prefs.isOptedOut('user1', 'history'), isTrue);
    await prefs.setEnabled('user1', 'history', enabled: true);
    expect(prefs.isEnabled('user1', 'history'), isTrue);
    expect(
      Hive.box<Object>(SyncCollectionPrefs.boxName).length,
      0,
    );
  });

  test('Object? library_sync_meta read write', () async {
    await Hive.openBox<Object?>(SyncCollectionPrefs.boxName);
    final prefs = SyncCollectionPrefs.hive();
    await prefs.setEnabled('user1', 'history', enabled: false);
    expect(prefs.isOptedOut('user1', 'history'), isTrue);
  });

  test('closed library_sync_meta opens as before and persists', () async {
    final prefs = SyncCollectionPrefs.hive();
    expect(prefs.isEnabled('user1', 'mylist'), isTrue);
    await prefs.setEnabled('user1', 'mylist', enabled: false);
    expect(prefs.isOptedOut('user1', 'mylist'), isTrue);
    await Hive.box<dynamic>(SyncCollectionPrefs.boxName).close();
    expect(prefs.isEnabled('user1', 'mylist'), isTrue);
    await prefs.setEnabled('user1', 'mylist', enabled: true);
    expect(prefs.isEnabled('user1', 'mylist'), isTrue);
  });
}
