import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/collections/smart_collection.dart';
import 'package:hutatsu/core/collections/smart_collection_store.dart';

SmartCollection _coll(String id) => SmartCollection(
  id: id,
  name: 'Aksi',
  position: 0,
  kind: 'anime',
  operator: SmartOperator.all,
  rules: [SmartRule(kind: SmartRuleKind.genre, values: ['Action'])],
);

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('smart_box242');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('siklus242 smart_collections Box<Object?>: payload terbaca+tertulis', () async {
    await Hive.openBox<Object?>(SmartCollectionStore.boxName);
    final store = SmartCollectionStore(currentProfileId: () => 'default');
    expect(store.hasUnreadablePayload, isFalse);
    final saved = await store.save(_coll('smart-1'));
    expect(saved, isNotNull);
    expect(store.all().map((c) => c.id), ['smart-1']);
  });

  test('siklus242 list_categories Box<Object?>: id manual tidak dipakai ulang', () async {
    await Hive.openBox<dynamic>(SmartCollectionStore.boxName);
    final categories = await Hive.openBox<Object?>('list_categories');
    await categories.put('__categories__', [
      {'id': 'manual-1', 'name': 'Manual'},
    ]);
    final store = SmartCollectionStore(currentProfileId: () => 'default');
    final saved = await store.save(_coll('manual-1'));
    expect(saved, isNotNull);
    expect(saved!.id, isNot('manual-1'));
    expect(store.all().map((c) => c.id), [saved.id]);
  });

  test('siklus242 box asing skalar inert zero-write utuh', () async {
    final box = await Hive.openBox<int>(SmartCollectionStore.boxName);
    await box.put('asing', 7);
    final store = SmartCollectionStore(currentProfileId: () => 'default');
    expect(store.all(), isEmpty);
    expect(await store.save(_coll('smart-1')), isNull);
    expect(box.length, 1);
    expect(box.get('asing'), 7);
  });
}
