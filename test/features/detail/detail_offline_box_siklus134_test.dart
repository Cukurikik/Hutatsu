import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/features/detail/detail_offline_cache.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('detail134');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed box fails closed, box intact', () async {
    final foreign =
        await Hive.openBox<int>(HiveDetailOfflineStore.boxName);
    await foreign.put('k1', 7);
    final store = HiveDetailOfflineStore();
    expect(await store.read('k1'), isNull);
    await store.write('k2', 'payload');
    await store.delete('k1');
    expect(await store.readAll(), isEmpty);
    expect(await store.keys(), isEmpty);
    expect(foreign.get('k1'), 7);
    expect(foreign.containsKey('k2'), isFalse);
  });

  test('Object box readable and writable, string values only', () async {
    final box = await Hive.openBox<Object>(HiveDetailOfflineStore.boxName);
    await box.put('k1', 'payload-1');
    await box.put('kNum', 42);
    final store = HiveDetailOfflineStore();
    expect(await store.read('k1'), 'payload-1');
    expect(await store.read('kNum'), isNull);
    await store.write('k2', 'payload-2');
    expect(box.get('k2'), 'payload-2');
    expect(await store.readAll(), {'k1': 'payload-1', 'k2': 'payload-2'});
    expect(await store.keys(), containsAll(<String>['k1', 'k2']));
    await store.delete('k1');
    expect(box.containsKey('k1'), isFalse);
  });
}
