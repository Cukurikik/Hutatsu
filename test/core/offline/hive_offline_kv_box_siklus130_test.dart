import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/offline/hive_offline_kv_store.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('offline_kv_s130');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    await Hive.close();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  test('box tipe asing fail-closed, box asing utuh', () async {
    final foreign = await Hive.openBox<Map>(HiveOfflineKvStore.boxName);
    await foreign.put('sentinel', {'keep': true});
    final store = HiveOfflineKvStore();
    expect(await store.readAll('scope-a'), isEmpty);
    await store.write('scope-a', 'k', 'v');
    await store.delete('scope-a', 'k');
    await store.clearScope('scope-a');
    expect(foreign.length, 1);
    expect(foreign.get('sentinel'), {'keep': true});
  });

  test('box dynamic terbaca+tertulis, nilai bukan String dilewati',
      () async {
    final box = await Hive.openBox<dynamic>(HiveOfflineKvStore.boxName);
    await box.put('scope-a::good', 'v1');
    await box.put('scope-a::junk', 42);
    final store = HiveOfflineKvStore();
    expect(await store.readAll('scope-a'), {'good': 'v1'});
    await store.write('scope-a', 'k2', 'v2');
    expect(box.get('scope-a::k2'), 'v2');
    await store.delete('scope-a', 'good');
    expect(await store.readAll('scope-a'), {'k2': 'v2'});
    expect(box.get('scope-a::junk'), 42);
  });
}
