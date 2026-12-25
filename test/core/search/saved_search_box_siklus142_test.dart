import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/search/saved_search.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('savedsearch142');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed saved_searches fails closed, zero writes', () async {
    final foreign = await Hive.openBox<List>(SavedSearchStore.boxName);
    await foreign.put('searches', ['x']);
    final store = SavedSearchStore();
    expect(store.all(), isEmpty);
    expect(await store.save('naruto', nowMs: 1), isNull);
    await store.remove(const EntityId('ss:1'));
    await store.markSeen(const EntityId('ss:1'), const []);
    expect(foreign.length, 1);
    expect(foreign.get('searches'), ['x']);
  });

  test('closed saved_searches reads empty and never throws', () async {
    final store = SavedSearchStore();
    expect(store.all(), isEmpty);
    expect(await store.save('naruto', nowMs: 1), isNull);
    await store.remove(const EntityId('ss:1'));
  });

  test('Object saved_searches is read and written', () async {
    final box = await Hive.openBox<Object>(SavedSearchStore.boxName);
    final store = SavedSearchStore();
    final saved = await store.save('naruto', nowMs: 7);
    expect(saved, isNotNull);
    expect(store.all().single.query, 'naruto');
    expect(box.get('searches'), isA<List>());
    await store.remove(saved!.id);
    expect(store.all(), isEmpty);
  });

  test('dynamic saved_searches is read and written', () async {
    await Hive.openBox<dynamic>(SavedSearchStore.boxName);
    final store = SavedSearchStore();
    expect(await store.save('bleach', nowMs: 9), isNotNull);
    expect(store.all().single.query, 'bleach');
  });
}
