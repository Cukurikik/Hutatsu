import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/privacy/account_data.dart';
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('at192');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign typed tombstone box fails closed zero-write', () async {
    final foreign = await Hive.openBox<String>(AccountTombstoneStore.boxName);
    await foreign.put('other', 'x');
    final s = AccountTombstoneStore();
    expect(s.isTombstoned('user-1'), isFalse);
    expect(s.all, isEmpty);
    await s.record('user-1', DateTime.utc(2026, 12, 24));
    expect(foreign.length, 1);
    expect(foreign.get('other'), 'x');
  });
  test('mistyped tombstone value defaults then overwritten', () async {
    final box = await Hive.openBox<dynamic>(AccountTombstoneStore.boxName);
    await box.put(accountTombstoneHash('user-1'), 'bukan-map');
    final s = AccountTombstoneStore();
    expect(s.isTombstoned('user-1'), isFalse);
    expect(s.all, isEmpty);
    await s.record('user-1', DateTime.utc(2026, 12, 24));
    expect(s.isTombstoned('user-1'), isTrue);
    expect(s.all.single.accountHash, accountTombstoneHash('user-1'));
  });
  test('Object tombstone box write read', () async {
    final box = await Hive.openBox<Object>(AccountTombstoneStore.boxName);
    final s = AccountTombstoneStore();
    await s.record('user-1', DateTime.utc(2026, 12, 24));
    expect(s.isTombstoned('user-1'), isTrue);
    expect(s.isTombstoned('user-2'), isFalse);
    expect(box.length, 1);
    expect(s.all.single.deletedAt, DateTime.utc(2026, 12, 24));
  });
  test('Object? tombstone box write read separate account', () async {
    await Hive.openBox<Object?>(AccountTombstoneStore.boxName);
    final s = AccountTombstoneStore();
    expect(s.isTombstoned('user-1'), isFalse);
    await s.record('user-1', DateTime.utc(2026, 12, 24));
    expect(s.isTombstoned('user-1'), isTrue);
    expect(s.isTombstoned('user-2'), isFalse);
  });
  test('closed tombstone box defaults and record opens as before', () async {
    final s = AccountTombstoneStore();
    expect(Hive.isBoxOpen(AccountTombstoneStore.boxName), isFalse);
    expect(s.isTombstoned('user-1'), isFalse);
    expect(s.all, isEmpty);
    await s.record('user-1', DateTime.utc(2026, 12, 24));
    expect(Hive.isBoxOpen(AccountTombstoneStore.boxName), isTrue);
    expect(s.isTombstoned('user-1'), isTrue);
  });
}
