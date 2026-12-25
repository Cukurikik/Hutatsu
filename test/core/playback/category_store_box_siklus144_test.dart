import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/category_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

MediaItem item() => MediaItem(
      id: EntityId('t1'),
      title: 't1',
      url: WebUrl('/t1'),
      type: ProviderType.anime,
      sourceId: SourceId('src'),
    );

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('cat144');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed list_categories fails closed, zero writes', () async {
    final foreign = await Hive.openBox<String>(CategoryStore.boxName);
    await foreign.put('k', 'v');
    final store = CategoryStore();
    expect(store.all(), isEmpty);
    expect(store.categoriesOf(item()), isEmpty);
    expect(store.countIn(CategoryId('x')), 0);
    await store.create('Gym');
    await store.setMembership(item(), CategoryId('x'), true);
    await store.clearFor(item());
    await store.clearLocal();
    expect(store.all(), isEmpty);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });

  test('closed list_categories reads empty, writes never throw', () async {
    final store = CategoryStore();
    expect(store.all(), isEmpty);
    expect(store.categoriesOf(item()), isEmpty);
    await store.create('Gym');
    await store.setMembership(item(), CategoryId('x'), true);
    await store.clearLocal();
    expect(store.all(), isEmpty);
  });

  test('Object list_categories is read written and cleared', () async {
    await Hive.openBox<Object>(CategoryStore.boxName);
    final store = CategoryStore();
    final c = (await store.create('Gym'))!;
    await store.setMembership(item(), CategoryId(c.id), true);
    expect(store.all().single.name, 'Gym');
    expect(store.isIn(item(), CategoryId(c.id)), isTrue);
    expect(store.countIn(CategoryId(c.id)), 1);
    await store.clearFor(item());
    expect(store.categoriesOf(item()), isEmpty);
    await store.clearLocal();
    expect(store.all(), isEmpty);
  });

  test('dynamic list_categories is read and written', () async {
    await Hive.openBox<dynamic>(CategoryStore.boxName);
    final store = CategoryStore();
    await store.create('Gym');
    expect(store.all().single.name, 'Gym');
  });
}
