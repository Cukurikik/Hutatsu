import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/category_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus103 RB2 lime: a closed or foreign-typed open
// 'list_categories' box must fail closed to no categories
// instead of crashing My List / category picker screens
// that read all() synchronously during build.
MediaItem _item(String id) => MediaItem(
  id: EntityId(id),
  title: id,
  url: WebUrl('/$id'),
  type: ProviderType.anime,
  sourceId: SourceId('src'),
);

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('category103_test');
    Hive.init(tempDir.path);
  });

  tearDown(() async {
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  test('foreign-typed open box: empty, no crash', () async {
    await Hive.openBox<int>(CategoryStore.boxName);
    final store = CategoryStore();
    expect(store.all(), isEmpty);
    expect(store.countIn(CategoryId('x')), 0);
    expect(store.categoriesOf(_item('a')), isEmpty);
    expect(store.isIn(_item('a'), CategoryId('x')), isFalse);
  });

  test('foreign-typed open box: writes inert, box untouched', () async {
    final foreign = await Hive.openBox<int>(CategoryStore.boxName);
    await foreign.put('keep', 7);
    final store = CategoryStore();
    expect(await store.create('Gym'), isNull);
    expect(await store.rename(EntityId('x'), 'Gym'), isFalse);
    await store.setMembership(_item('a'), CategoryId('x'), true);
    await store.clearFor(_item('a'));
    await store.delete(EntityId('x'));
    await store.reorder([EntityId('x')]);
    await store.clearLocal();
    expect(foreign.get('keep'), 7);
    expect(foreign.length, 1);
    expect(store.revision.value, 0);
    expect(store.all(), isEmpty);
  });

  test('closed box: empty, create inert, no reopen', () async {
    final store = CategoryStore();
    expect(store.all(), isEmpty);
    expect(store.countIn(CategoryId('x')), 0);
    expect(await store.create('Gym'), isNull);
    await store.clearLocal();
    expect(Hive.isBoxOpen(CategoryStore.boxName), isFalse);
  });

  test('normal box: junk empty, real category round-trips', () async {
    await Hive.openBox(CategoryStore.boxName);
    final box = Hive.box(CategoryStore.boxName);
    await box.put('__categories__', 'junk');
    final store = CategoryStore();
    expect(store.all(), isEmpty);
    final c = await store.create('Gym');
    expect(c, isNotNull);
    expect(store.all().single.name, 'Gym');
    await store.setMembership(_item('a'), CategoryId(c!.id), true);
    expect(store.isIn(_item('a'), CategoryId(c.id)), isTrue);
    expect(store.countIn(CategoryId(c.id)), 1);
  });
}
