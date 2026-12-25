import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/offline/hive_offline_kv_store.dart';
void main() {
  late Directory dir;
  setUp(() async { dir = await Directory.systemTemp.createTemp('okv184'); Hive.init(dir.path); });
  tearDown(() async { await Hive.close(); await dir.delete(recursive: true); });
  test('foreign typed offline box fails closed zero-write', () async {
    final foreign = await Hive.openBox<int>(HiveOfflineKvStore.boxName);
    await foreign.put('scope-a::k', 7);
    final store = HiveOfflineKvStore();
    expect(await store.readAll('scope-a'), isEmpty);
    await store.write('scope-a', 'k', 'v');
    await store.delete('scope-a', 'k');
    await store.clearScope('scope-a');
    expect(foreign.length, 1); expect(foreign.get('scope-a::k'), 7);
  });
  test('mistyped offline value excluded then overwritten', () async {
    final box = await Hive.openBox<dynamic>(HiveOfflineKvStore.boxName);
    await box.put('scope-a::bad', 42);
    await box.put('scope-a::good', 'g');
    await box.put('scope-b::other', 'b');
    final store = HiveOfflineKvStore();
    expect(await store.readAll('scope-a'), {'good': 'g'});
    await store.write('scope-a', 'bad', 'fixed');
    expect(await store.readAll('scope-a'), {'bad': 'fixed', 'good': 'g'});
    await store.delete('scope-a', 'good');
    expect(await store.readAll('scope-a'), {'bad': 'fixed'});
  });
  test('Object offline box write read delete', () async {
    await Hive.openBox<Object>(HiveOfflineKvStore.boxName);
    final store = HiveOfflineKvStore();
    await store.write('s', 'k', 'v');
    expect(await store.readAll('s'), {'k': 'v'});
    await store.delete('s', 'k');
    expect(await store.readAll('s'), isEmpty);
  });
  test('Object? offline box write read clearScope', () async {
    await Hive.openBox<Object?>(HiveOfflineKvStore.boxName);
    final store = HiveOfflineKvStore();
    await store.write('s', 'k', 'v');
    await store.write('t', 'k', 'w');
    expect(await store.readAll('s'), {'k': 'v'});
    await store.clearScope('s');
    expect(await store.readAll('s'), isEmpty);
    expect(await store.readAll('t'), {'k': 'w'});
  });
  test('closed offline box reopened as before', () async {
    final store = HiveOfflineKvStore();
    await store.write('s', 'k', 'v');
    expect(await store.readAll('s'), {'k': 'v'});
    await Hive.box<dynamic>(HiveOfflineKvStore.boxName).close();
    expect(await store.readAll('s'), {'k': 'v'});
  });
}
