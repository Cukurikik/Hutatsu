import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/features/detail/detail_offline_cache.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('detail_offline_box243');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('siklus243 box dynamic/Object?/Object: String terbaca+tertulis+delete', () async {
    for (final open in <Future<void> Function()>[
      () async => Hive.openBox<dynamic>(HiveDetailOfflineStore.boxName),
      () async => Hive.openBox<Object?>(HiveDetailOfflineStore.boxName),
      () async => Hive.openBox<Object>(HiveDetailOfflineStore.boxName),
    ]) {
      await open();
      final store = HiveDetailOfflineStore();
      await store.write('k1', 'v1');
      expect(await store.read('k1'), 'v1');
      expect(await store.readAll(), {'k1': 'v1'});
      expect(await store.keys(), ['k1']);
      await store.delete('k1');
      expect(await store.read('k1'), isNull);
      await Hive.deleteFromDisk();
      Hive.init(dir.path);
    }
  });

  test('siklus243 box asing int inert zero-write utuh tanpa reopen', () async {
    final box = await Hive.openBox<int>(HiveDetailOfflineStore.boxName);
    await box.put('asing', 7);
    final store = HiveDetailOfflineStore();
    expect(await store.read('asing'), isNull);
    await store.write('k1', 'v1');
    await store.delete('asing');
    expect(await store.readAll(), isEmpty);
    expect(await store.keys(), isEmpty);
    expect(box.length, 1);
    expect(box.get('asing'), 7);
  });

  test('siklus243 junk non-String null/filter lalu tertimpa sah', () async {
    final box = await Hive.openBox<dynamic>(HiveDetailOfflineStore.boxName);
    await box.put('junk', 42);
    await box.put('sah', 'isi');
    final store = HiveDetailOfflineStore();
    expect(await store.read('junk'), isNull);
    expect(await store.readAll(), {'sah': 'isi'});
    await store.write('junk', 'baru');
    expect(await store.read('junk'), 'baru');
  });

  test('siklus243 box tertutup dibuka aman round-trip', () async {
    final store = HiveDetailOfflineStore();
    await store.write('k1', 'v1');
    expect(await store.read('k1'), 'v1');
    expect(Hive.isBoxOpen(HiveDetailOfflineStore.boxName), isTrue);
  });
}
