import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/sync/sync_collection_prefs.dart';
import 'package:hutatsu/core/sync/sync_types.dart';
void main() {
  late Directory dir;
  setUp(() async { dir = await Directory.systemTemp.createTemp('scp188'); Hive.init(dir.path); });
  tearDown(() async { await Hive.close(); await dir.delete(recursive: true); });
  test('foreign typed library_sync_meta fails closed zero-write', () async {
    final foreign = await Hive.openBox<String>(SyncCollectionPrefs.boxName);
    final key = SyncCollectionPrefs.keyFor('user-1', 'mylist');
    await foreign.put(key, 'x');
    final prefs = SyncCollectionPrefs.hive();
    expect(prefs.isEnabled('user-1', 'mylist'), isTrue);
    // Semantik main jarum139 menang: opt-out yang tidak tersimpan
    // error eksplisit sync_unavailable, bukan dikira berhasil.
    await expectLater(
      prefs.setEnabled('user-1', 'mylist', enabled: false),
      throwsA(isA<SyncException>().having((e) => e.code, 'code', 'sync_unavailable')),
    );
    await expectLater(
      prefs.setEnabled('user-1', 'mylist', enabled: true),
      throwsA(isA<SyncException>()),
    );
    expect(foreign.length, 1);
    expect(foreign.get(key), 'x');
  });
  test('mistyped opt-out default then overwritten', () async {
    final box = await Hive.openBox<dynamic>(SyncCollectionPrefs.boxName);
    await box.put(SyncCollectionPrefs.keyFor('user-1', 'mylist'), 'yes');
    final prefs = SyncCollectionPrefs.hive();
    expect(prefs.isEnabled('user-1', 'mylist'), isTrue);
    await prefs.setEnabled('user-1', 'mylist', enabled: false);
    expect(prefs.isEnabled('user-1', 'mylist'), isFalse);
    expect(prefs.isEnabled('user-2', 'mylist'), isTrue);
    await prefs.setEnabled('user-1', 'mylist', enabled: true);
    expect(prefs.isEnabled('user-1', 'mylist'), isTrue);
    expect(box.containsKey(SyncCollectionPrefs.keyFor('user-1', 'mylist')), isFalse);
  });
  test('Object library_sync_meta write read delete', () async {
    await Hive.openBox<Object>(SyncCollectionPrefs.boxName);
    final prefs = SyncCollectionPrefs.hive();
    await prefs.setEnabled('user-1', 'history', enabled: false);
    expect(prefs.isEnabled('user-1', 'history'), isFalse);
    await prefs.setEnabled('user-1', 'history', enabled: true);
    expect(prefs.isEnabled('user-1', 'history'), isTrue);
  });
  test('Object? library_sync_meta write read delete', () async {
    await Hive.openBox<Object?>(SyncCollectionPrefs.boxName);
    final prefs = SyncCollectionPrefs.hive();
    await prefs.setEnabled('user-1', 'history', enabled: false);
    expect(prefs.isOptedOut('user-1', 'history'), isTrue);
    await prefs.setEnabled('user-1', 'history', enabled: true);
    expect(prefs.isEnabled('user-1', 'history'), isTrue);
  });
  test('closed library_sync_meta read default write opens as before', () async {
    final prefs = SyncCollectionPrefs.hive();
    expect(prefs.isEnabled('user-1', 'mylist'), isTrue);
    await prefs.setEnabled('user-1', 'mylist', enabled: false);
    expect(prefs.isEnabled('user-1', 'mylist'), isFalse);
  });
}
