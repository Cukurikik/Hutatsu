import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/zmode/genre_catalog.dart';
import 'package:hutatsu/core/zmode/metadata_filters.dart';
import 'package:hutatsu/core/zmode/zmode_ids.dart';

// Siklus101 RB2 lime: a foreign-typed open 'genre_catalog'
// box must fail closed to the built-in genre list instead
// of crashing genre screens that read cached/genresFor
// synchronously during build.
void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('genre101_test');
    Hive.init(tempDir.path);
  });

  tearDown(() async {
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  test('foreign-typed open box: built-in fallback, no crash', () async {
    await Hive.openBox<int>(GenreCatalog.boxName);
    expect(GenreCatalog.cached, isEmpty);
    expect(GenreCatalog.isStale, isTrue);
    expect(
      GenreCatalog.genresFor(ZKind.anime),
      metaGenresFor(ZKind.anime),
    );
  });

  test('foreign-typed open box: save inert, box untouched', () async {
    final foreign = await Hive.openBox<int>(GenreCatalog.boxName);
    await foreign.put('keep', 7);
    await GenreCatalog.save(['Action', 'Comedy']);
    expect(foreign.get('keep'), 7);
    expect(foreign.length, 1);
    expect(GenreCatalog.cached, isEmpty);
  });

  test('closed box: fallback, save inert, no reopen', () async {
    expect(GenreCatalog.cached, isEmpty);
    expect(GenreCatalog.isStale, isTrue);
    await GenreCatalog.save(['Action']);
    expect(Hive.isBoxOpen(GenreCatalog.boxName), isFalse);
    expect(
      GenreCatalog.genresFor(ZKind.anime),
      metaGenresFor(ZKind.anime),
    );
  });

  test('normal box: junk fallback, real list round-trips', () async {
    await GenreCatalog.init();
    final box = Hive.box(GenreCatalog.boxName);
    await box.put('anilist_genres', 'Action');
    await box.put('fetched_at', 'yesterday');
    expect(GenreCatalog.cached, isEmpty);
    expect(GenreCatalog.isStale, isTrue);
    await GenreCatalog.save(['Comedy', 'Action']);
    expect(GenreCatalog.cached, ['Comedy', 'Action']);
    expect(GenreCatalog.genresFor(ZKind.anime), ['Action', 'Comedy']);
    expect(GenreCatalog.isStale, isFalse);
  });
}
