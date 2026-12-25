import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/zmode/genre_catalog.dart';
import 'package:hutatsu/core/zmode/metadata_filters.dart';
import 'package:hutatsu/core/zmode/zmode_ids.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('genre137');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed genre_catalog fails closed to built-in floor, zero writes',
      () async {
    final foreign = await Hive.openBox<String>(GenreCatalog.boxName);
    await foreign.put('anilist_genres', 'Action');
    await foreign.put('fetched_at', 'now');
    expect(GenreCatalog.cached, isEmpty);
    expect(GenreCatalog.isStale, isTrue);
    expect(GenreCatalog.genresFor(ZKind.anime), metaGenresFor(ZKind.anime));
    await GenreCatalog.save(['Action', 'Comedy']);
    expect(foreign.get('anilist_genres'), 'Action');
    expect(foreign.get('fetched_at'), 'now');
    expect(foreign.length, 2);
  });

  test('Object genre_catalog is read and written', () async {
    final box = await Hive.openBox<Object>(GenreCatalog.boxName);
    await box.put('anilist_genres', <String>['Action']);
    await box.put('fetched_at', DateTime.now().millisecondsSinceEpoch);
    expect(GenreCatalog.cached, ['Action']);
    expect(GenreCatalog.isStale, isFalse);
    await GenreCatalog.save(['Comedy', 'Drama']);
    expect(box.get('anilist_genres'), ['Comedy', 'Drama']);
    expect(GenreCatalog.cached, ['Comedy', 'Drama']);
  });

  test('closed genre_catalog reads floor, save is a no-op, init opens',
      () async {
    expect(GenreCatalog.cached, isEmpty);
    expect(GenreCatalog.isStale, isTrue);
    await GenreCatalog.save(['Action']);
    expect(GenreCatalog.cached, isEmpty);
    await GenreCatalog.init();
    await GenreCatalog.save(['Action']);
    expect(GenreCatalog.cached, ['Action']);
  });
}
