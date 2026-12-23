import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/collections/smart_collection.dart';
import 'package:hutatsu/core/collections/smart_collection_store.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('smart_box108');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test(
      'siklus108 list_categories Box<Object>: id manual tidak dipakai ulang',
      () async {
    // Jalur lain membuka list_categories bertipe Object: box itu
    // bisa membawa List kategori manual bentuk alami, tapi reader
    // siklus94 hanya mencoba dynamic/List/Map/String sehingga
    // {} senyap dan smart collection memakai ulang id manual
    // (kontrak id segar dilanggar, pola provider_settings
    // Box<Object> siklus107).
    await Hive.openBox<dynamic>(SmartCollectionStore.boxName);
    final categories = await Hive.openBox<Object>('list_categories');
    await categories.put('__categories__', [
      {'id': 'manual-1', 'name': 'Manual'},
    ]);
    final store = SmartCollectionStore(currentProfileId: () => 'default');
    final saved = await store.save(
      SmartCollection(
        id: 'manual-1',
        name: 'Aksi',
        position: 0,
        kind: 'anime',
        operator: SmartOperator.all,
        rules: [SmartRule(kind: SmartRuleKind.genre, values: ['Action'])],
      ),
    );
    expect(saved, isNotNull);
    expect(saved!.id, isNot('manual-1'));
    expect(store.all().map((c) => c.id), [saved.id]);
  });
}
