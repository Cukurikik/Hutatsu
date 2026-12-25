import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/series_groups.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('series213');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed groups box fails closed zero-write', () async {
    final foreign = await Hive.openBox<String>(SeriesGroupStore.boxName);
    await foreign.put('k', 'v');
    final s = SeriesGroupStore();
    expect(s.all(), isEmpty);
    await s.create('Fate');
    await s.clearLocal();
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
    expect(s.all(), isEmpty);
  });

  test('closed groups box reads empty and writes fail closed', () async {
    final s = SeriesGroupStore();
    expect(s.all(), isEmpty);
    await s.create('Fate');
    await s.clearLocal();
    expect(Hive.isBoxOpen(SeriesGroupStore.boxName), isFalse);
  });

  test('mistyped groups value defaults then overwritten by create', () async {
    final box = await Hive.openBox<dynamic>(SeriesGroupStore.boxName);
    await box.put('__series_groups__', 'bukan-list');
    final s = SeriesGroupStore();
    expect(s.all(), isEmpty);
    final g = await s.create('Fate');
    expect(g, isNotNull);
    expect(s.all().single.title, 'Fate');
  });

  test('Object groups box create delete persist across reopen', () async {
    final box = await Hive.openBox<Object>(SeriesGroupStore.boxName);
    await box.put('lain', 'utuh');
    final s = SeriesGroupStore();
    final g = (await s.create('Fate'))!;
    expect(s.all().single.title, 'Fate');
    await box.close();
    final reopened = await Hive.openBox<Object>(SeriesGroupStore.boxName);
    expect(s.all().single.title, 'Fate');
    await s.delete(g.id);
    expect(s.all(), isEmpty);
    expect(reopened.get('lain'), 'utuh');
  });

  test('Object? groups box create and clearLocal keep other keys', () async {
    final box = await Hive.openBox<Object?>(SeriesGroupStore.boxName);
    await box.put('lain', 'utuh');
    final s = SeriesGroupStore();
    await s.create('Fate');
    expect(s.all().single.title, 'Fate');
    await s.clearLocal();
    expect(s.all(), isEmpty);
  });
}
