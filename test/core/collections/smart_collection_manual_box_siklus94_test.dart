import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/collections/smart_collection.dart';
import 'package:hutatsu/core/collections/smart_collection_store.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('smart_box94');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('siklus94 list_categories Box<List>: id manual tidak dipakai ulang',
      () async {
    // Jalur lain membuka list_categories bertipe List: Hive.box polos
    // lama throw, catch senyap mengembalikan {} dan smart collection
    // memakai ulang id kategori manual (kontrak id segar dilanggar).
    await Hive.openBox<dynamic>(SmartCollectionStore.boxName);
    final categories = await Hive.openBox<List>('list_categories');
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

  test('siklus94 komentar encrypted_backup nol gate Kids basi', () {
    final source =
        File('lib/core/backup/encrypted_backup.dart').readAsStringSync();
    expect(source.contains('Kids'), isFalse);
  });
}
