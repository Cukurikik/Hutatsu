import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/privacy/account_data.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('tombstone204');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign box type fail-closed zero-write', () async {
    final foreign =
        await Hive.openBox<String>(AccountTombstoneStore.boxName);
    await foreign.put('sentinel', 'keep');
    final store = AccountTombstoneStore();
    expect(store.isTombstoned('user-1'), isFalse);
    expect(store.all, isEmpty);
    await store.record('user-1', DateTime.utc(2026, 12, 24));
    expect(foreign.length, 1);
    expect(foreign.get('sentinel'), 'keep');
    expect(
      foreign.containsKey(accountTombstoneHash('user-1')),
      isFalse,
    );
  });

  test('Object? box readable writable', () async {
    await Hive.openBox<Object?>(AccountTombstoneStore.boxName);
    final store = AccountTombstoneStore();
    await store.record('user-1', DateTime.utc(2026, 12, 24));
    expect(store.isTombstoned('user-1'), isTrue);
    expect(store.isTombstoned('user-2'), isFalse);
    expect(store.all.single.accountHash,
        accountTombstoneHash('user-1'));
  });

  test('Object box readable writable', () async {
    await Hive.openBox<Object>(AccountTombstoneStore.boxName);
    final store = AccountTombstoneStore();
    await store.record('user-1', DateTime.utc(2026, 12, 24));
    expect(store.isTombstoned('user-1'), isTrue);
    expect(store.all, hasLength(1));
  });

  test('mistyped entry is not a tombstone, record overwrites',
      () async {
    final box =
        await Hive.openBox<dynamic>(AccountTombstoneStore.boxName);
    await box.put(accountTombstoneHash('user-1'), 'junk');
    final store = AccountTombstoneStore();
    expect(store.isTombstoned('user-1'), isFalse);
    expect(store.all, isEmpty);
    await store.record('user-1', DateTime.utc(2026, 12, 24));
    expect(store.isTombstoned('user-1'), isTrue);
  });

  test('closed box getters default, record reopens', () async {
    final store = AccountTombstoneStore();
    expect(store.isTombstoned('user-1'), isFalse);
    expect(store.all, isEmpty);
    await store.record('user-1', DateTime.utc(2026, 12, 24));
    expect(store.isTombstoned('user-1'), isTrue);
    expect(store.all, hasLength(1));
  });
}
