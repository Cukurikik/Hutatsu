import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/search/saved_search.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  late SavedSearchStore store;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ss176');
    Hive.init(dir.path);
    IncognitoMode.resetForTest();
    store = SavedSearchStore();
  });
  tearDown(() async {
    IncognitoMode.resetForTest();
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign int box defaults zero-write save null', () async {
    final foreign = await Hive.openBox<int>(SavedSearchStore.boxName);
    await foreign.put('k', 7);
    expect(store.all(), isEmpty);
    expect(await store.save('naruto', nowMs: 1000), isNull);
    await store.remove(const EntityId('ss:none'));
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
    expect(store.all(), isEmpty);
  });
  test('mistyped dynamic defaults, overwrite works', () async {
    final box = await Hive.openBox<dynamic>(SavedSearchStore.boxName);
    await box.put('searches', 'junk');
    expect(store.all(), isEmpty);
    final saved = await store.save('naruto', nowMs: 1000);
    expect(saved, isNotNull);
    expect(store.all().single.query, 'naruto');
  });
  test('dynamic round-trip and remove', () async {
    await Hive.openBox<dynamic>(SavedSearchStore.boxName);
    final saved = await store.save('bleach', nowMs: 2000);
    expect(store.all().single.query, 'bleach');
    await store.remove(saved!.id);
    expect(store.all(), isEmpty);
  });
  test('Object box round-trip', () async {
    await Hive.openBox<Object>(SavedSearchStore.boxName);
    await store.save('one piece', nowMs: 3000);
    expect(store.all().single.query, 'one piece');
  });
  test('Object? box round-trip', () async {
    await Hive.openBox<Object?>(SavedSearchStore.boxName);
    await store.save('frieren', nowMs: 4000);
    expect(store.all().single.query, 'frieren');
  });
  test('incognito session only, disk untouched', () async {
    final box = await Hive.openBox<dynamic>(SavedSearchStore.boxName);
    await store.save('disk query', nowMs: 5000);
    IncognitoMode.notifier.value = true;
    await store.save('secret query', nowMs: 6000);
    expect(store.all().single.query, 'secret query');
    IncognitoMode.notifier.value = false;
    expect(store.all().single.query, 'disk query');
    expect(box.length, 1);
  });
}
