import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/series_groups.dart';

// Siklus102 RB2 lime: a closed or foreign-typed open
// 'my_list_series_groups' box must fail closed to no
// groups instead of crashing My List / series screens
// that read all()/groupOf() synchronously during build.
void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('series102_test');
    Hive.init(tempDir.path);
  });

  tearDown(() async {
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  test('foreign-typed open box: empty, no crash', () async {
    await Hive.openBox<int>(SeriesGroupStore.boxName);
    final store = SeriesGroupStore();
    expect(store.all(), isEmpty);
    expect(store.groupOf('a::1'), isNull);
  });

  test('foreign-typed open box: create inert, box untouched', () async {
    final foreign = await Hive.openBox<int>(SeriesGroupStore.boxName);
    await foreign.put('keep', 7);
    final store = SeriesGroupStore();
    expect(await store.create('Fate'), isNull);
    await store.clearLocal();
    expect(foreign.get('keep'), 7);
    expect(foreign.length, 1);
    expect(store.all(), isEmpty);
  });

  test('closed box: empty, create inert, no reopen', () async {
    final store = SeriesGroupStore();
    expect(store.all(), isEmpty);
    expect(store.groupOf('a::1'), isNull);
    expect(await store.create('Fate'), isNull);
    await store.clearLocal();
    expect(Hive.isBoxOpen(SeriesGroupStore.boxName), isFalse);
  });

  test('normal box: junk empty, real group round-trips', () async {
    await SeriesGroupStore.init();
    final box = Hive.box(SeriesGroupStore.boxName);
    await box.put('__series_groups__', 'junk');
    final store = SeriesGroupStore();
    expect(store.all(), isEmpty);
    final g = await store.create('Fate');
    expect(g, isNotNull);
    expect(store.all().single.title, 'Fate');
    expect(store.groupOf('a::1'), isNull);
  });
}
