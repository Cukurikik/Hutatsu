import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/collections/smart_collection.dart';
import 'package:hutatsu/core/collections/smart_collection_store.dart';

SmartCollection _draft(String id) => SmartCollection(
      id: id,
      name: 'Aksi $id',
      position: 0,
      kind: 'anime',
      operator: SmartOperator.all,
      rules: [SmartRule(kind: SmartRuleKind.genre, values: ['Action'])],
    );

void main() {
  late Directory dir;
  late SmartCollectionStore store;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('sc227');
    Hive.init(dir.path);
    store = SmartCollectionStore(currentProfileId: () => 'default');
    await Hive.openBox<dynamic>(SmartCollectionStore.boxName);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('Object? list_categories manual id re-issued on save', () async {
    final cats = await Hive.openBox<Object?>('list_categories');
    await cats.put('__categories__', [
      {'id': 'cat-1', 'name': 'Manual', 'position': 0},
    ]);
    final saved = await store.save(_draft('cat-1'));
    expect(saved, isNotNull);
    expect(saved!.id, isNot('cat-1'));
  });

  test('Object list_categories manual id re-issued on save', () async {
    final cats = await Hive.openBox<Object>('list_categories');
    await cats.put('__categories__', [
      {'id': 'cat-2', 'name': 'Manual', 'position': 0},
    ]);
    final saved = await store.save(_draft('cat-2'));
    expect(saved, isNotNull);
    expect(saved!.id, isNot('cat-2'));
  });

  test('foreign int list_categories inert, draft id kept', () async {
    final cats = await Hive.openBox<int>('list_categories');
    await cats.put('k', 7);
    final saved = await store.save(_draft('cat-3'));
    expect(saved?.id, 'cat-3');
    expect(cats.length, 1);
    expect(cats.get('k'), 7);
  });

  test('mistyped and closed list_categories keep draft id', () async {
    final cats = await Hive.openBox<dynamic>('list_categories');
    await cats.put('__categories__', 'junk');
    final saved = await store.save(_draft('cat-4'));
    expect(saved?.id, 'cat-4');
    expect(cats.get('__categories__'), 'junk');
    await cats.close();
    final saved2 = await store.save(_draft('cat-5'));
    expect(saved2?.id, 'cat-5');
    expect(Hive.isBoxOpen('list_categories'), isFalse);
  });
}
