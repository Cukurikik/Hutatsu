import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/series_groups.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('series144');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed my_list_series_groups fails closed, zero writes',
      () async {
    final foreign =
        await Hive.openBox<String>(SeriesGroupStore.boxName);
    await foreign.put('k', 'v');
    final store = SeriesGroupStore();
    expect(store.all(), isEmpty);
    expect(store.groupOf('a::1'), isNull);
    await store.create('Fate');
    await store.clearLocal();
    expect(store.all(), isEmpty);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });

  test('closed my_list_series_groups reads empty, writes never throw',
      () async {
    final store = SeriesGroupStore();
    expect(store.all(), isEmpty);
    await store.create('Fate');
    await store.clearLocal();
    expect(store.all(), isEmpty);
  });

  test('Object my_list_series_groups is read written and cleared', () async {
    await Hive.openBox<Object>(SeriesGroupStore.boxName);
    final store = SeriesGroupStore();
    final g = (await store.create('Fate'))!;
    await store.addMember(GroupId(g.id), 'a::1');
    expect(store.all().single.title, 'Fate');
    expect(store.groupOf('a::1')!.id, g.id);
    await store.clearLocal();
    expect(store.all(), isEmpty);
  });

  test('dynamic my_list_series_groups is read and written', () async {
    await Hive.openBox<dynamic>(SeriesGroupStore.boxName);
    final store = SeriesGroupStore();
    await store.create('Fate');
    expect(store.all().single.title, 'Fate');
  });
}
