// Pin siklus236: GenreCatalog reads its cache synchronously while genre
// chips render, so a genre_catalog box opened under a foreign value type
// must fail closed to the built-in list instead of throwing HiveError.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/zmode/genre_catalog.dart';
import 'package:hutatsu/core/zmode/metadata_filters.dart';
import 'package:hutatsu/core/zmode/zmode_ids.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('genre_catalog236');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign Box<String> falls back, save inert, box untouched', () async {
    final foreign = await Hive.openBox<String>(GenreCatalog.boxName);
    await foreign.put('keep', 'me');
    expect(GenreCatalog.cached, isEmpty);
    expect(GenreCatalog.isStale, isTrue);
    expect(
      GenreCatalog.genresFor(ZKind.anime),
      metaGenresFor(ZKind.anime),
    );
    await GenreCatalog.save(['Action', 'Comedy']);
    expect(foreign.length, 1);
    expect(foreign.get('keep'), 'me');
    expect(GenreCatalog.cached, isEmpty);
  });

  test('foreign Box<int> falls back, save inert, box untouched', () async {
    final foreign = await Hive.openBox<int>(GenreCatalog.boxName);
    await foreign.put('keep', 7);
    expect(GenreCatalog.cached, isEmpty);
    expect(GenreCatalog.isStale, isTrue);
    await GenreCatalog.save(['Action']);
    expect(foreign.length, 1);
    expect(foreign.get('keep'), 7);
  });

  test('Object? box round-trips and junk entries are filtered', () async {
    final box = await Hive.openBox<Object?>(GenreCatalog.boxName);
    await GenreCatalog.save(['Comedy', 'Action']);
    expect(GenreCatalog.cached, ['Comedy', 'Action']);
    expect(GenreCatalog.isStale, isFalse);
    expect(GenreCatalog.genresFor(ZKind.anime), ['Action', 'Comedy']);
    await box.put('anilist_genres', ['Drama', 42, null, '']);
    expect(GenreCatalog.cached, ['Drama']);
    await box.put('anilist_genres', 'not-a-list');
    expect(GenreCatalog.cached, isEmpty);
    expect(
      GenreCatalog.genresFor(ZKind.anime),
      metaGenresFor(ZKind.anime),
    );
  });
}
