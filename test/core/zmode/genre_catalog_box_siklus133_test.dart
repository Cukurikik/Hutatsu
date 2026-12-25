import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/zmode/genre_catalog.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('genre133');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed box fails closed, save no-op box intact', () async {
    final foreign = await Hive.openBox<String>(GenreCatalog.boxName);
    await foreign.put('anilist_genres', 'Action');
    expect(GenreCatalog.cached, isEmpty);
    expect(GenreCatalog.isStale, isTrue);
    await GenreCatalog.save(['Action', 'Comedy']);
    expect(foreign.get('anilist_genres'), 'Action');
    expect(GenreCatalog.cached, isEmpty);
  });

  test('Object box with valid list is readable and writable', () async {
    final box = await Hive.openBox<Object>(GenreCatalog.boxName);
    await box.put('anilist_genres', <String>['Action']);
    await box.put('fetched_at', DateTime.now().millisecondsSinceEpoch);
    expect(GenreCatalog.cached, ['Action']);
    expect(GenreCatalog.isStale, isFalse);
    await GenreCatalog.save(['Comedy']);
    expect(GenreCatalog.cached, ['Comedy']);
  });
}
