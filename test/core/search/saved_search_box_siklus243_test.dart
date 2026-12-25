import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/search/saved_search.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('saved243');
    Hive.init(tmp.path);
    IncognitoMode.notifier.value = false;
  });

  tearDown(() async {
    IncognitoMode.notifier.value = false;
    await Hive.deleteFromDisk();
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  test('Box<Object?> sah: round-trip save/all/remove tanpa throw', () async {
    await Hive.openBox<Object?>(SavedSearchStore.boxName);
    final store = SavedSearchStore();
    final saved = await store.save('Frieren', nowMs: 10);
    expect(saved, isNotNull);
    expect(store.all().map((s) => s.query), ['Frieren']);
    await store.remove(saved!.id);
    expect(store.all(), isEmpty);
  });

  test('box asing String: fail-closed kosong, zero-write utuh', () async {
    final box = await Hive.openBox<String>(SavedSearchStore.boxName);
    await box.put('lain', 'utuh');
    final store = SavedSearchStore();
    expect(store.all(), isEmpty);
    await store.save('Frieren', nowMs: 10);
    await store.remove(const EntityId('ss:10:0'));
    expect(store.all(), isEmpty);
    expect(box.get('lain'), 'utuh');
    expect(box.length, 1);
  });

  test('nilai tipe salah di box dynamic: kosong tanpa throw', () async {
    final box = await Hive.openBox<dynamic>(SavedSearchStore.boxName);
    final store = SavedSearchStore();
    await store.save('Frieren', nowMs: 10);
    final key = box.keys.single;
    await box.put(key, 'bukan-list');
    expect(store.all(), isEmpty);
    await box.put(key, [42, 'junk', {'id': 1}]);
    expect(store.all(), isEmpty);
  });

  test('box tertutup: kosong + zero-write tanpa throw/reopen', () async {
    final store = SavedSearchStore();
    expect(store.all(), isEmpty);
    await store.save('Frieren', nowMs: 10);
    await store.remove(const EntityId('ss:10:0'));
    expect(store.all(), isEmpty);
    expect(Hive.isBoxOpen(SavedSearchStore.boxName), isFalse);
  });
}
