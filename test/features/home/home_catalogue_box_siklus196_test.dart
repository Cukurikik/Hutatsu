import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/home/home_catalogue_prefs.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('catalogue196');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed app_prefs fails closed zero-write', () async {
    final box = await Hive.openBox<int>(HomeCataloguePrefs.boxName);
    await box.put('other', 7);
    final rev = HomeCataloguePrefs.revision.value;
    expect(HomeCataloguePrefs.catalogueKind, HomeCatalogueKind.metadata);
    expect(HomeCataloguePrefs.sourceId, isNull);
    expect(HomeCataloguePrefs.sourceIdFor(ContentMode.anime), isNull);
    await HomeCataloguePrefs.setCatalogue(
      ContentMode.anime,
      HomeCatalogueKind.source,
    );
    await HomeCataloguePrefs.setSourceIdFor(
      ContentMode.anime,
      const EntityId('src1'),
    );
    expect(HomeCataloguePrefs.revision.value, rev);
    expect(box.length, 1);
    expect(box.get('other'), 7);
  });

  test('mistyped values default then overwritten', () async {
    final box = await Hive.openBox<dynamic>(HomeCataloguePrefs.boxName);
    await box.put('homeCatalogueMode', 42);
    await box.put('homeCatalogueSourceId.anime', true);
    expect(HomeCataloguePrefs.catalogueKind, HomeCatalogueKind.metadata);
    expect(HomeCataloguePrefs.sourceIdFor(ContentMode.anime), isNull);
    await HomeCataloguePrefs.setCatalogue(
      ContentMode.anime,
      HomeCatalogueKind.source,
    );
    await HomeCataloguePrefs.setSourceIdFor(
      ContentMode.anime,
      const EntityId('src1'),
    );
    expect(HomeCataloguePrefs.catalogueKind, HomeCatalogueKind.source);
    expect(HomeCataloguePrefs.sourceIdFor(ContentMode.anime), 'src1');
  });

  test('Object app_prefs read write delete legacy slot', () async {
    final box = await Hive.openBox<Object>(HomeCataloguePrefs.boxName);
    await box.put('homeCatalogueSourceId', 'legacy');
    expect(HomeCataloguePrefs.sourceId, 'legacy');
    await HomeCataloguePrefs.setSourceIdFor(
      ContentMode.anime,
      const EntityId('src1'),
    );
    expect(HomeCataloguePrefs.sourceIdFor(ContentMode.anime), 'src1');
    expect(box.get('homeCatalogueSourceId'), isNull);
  });

  test('Object? app_prefs read write', () async {
    await Hive.openBox<Object?>(HomeCataloguePrefs.boxName);
    await HomeCataloguePrefs.setCatalogue(
      ContentMode.manga,
      HomeCatalogueKind.source,
    );
    expect(HomeCataloguePrefs.catalogueKind, HomeCatalogueKind.source);
    await HomeCataloguePrefs.setSourceSelected(false);
    expect(HomeCataloguePrefs.catalogueKind, HomeCatalogueKind.metadata);
  });

  test('closed app_prefs defaults, opens as before and persists', () async {
    expect(HomeCataloguePrefs.catalogueKind, HomeCatalogueKind.metadata);
    await HomeCataloguePrefs.setCatalogue(
      ContentMode.anime,
      HomeCatalogueKind.source,
    );
    expect(HomeCataloguePrefs.catalogueKind, HomeCatalogueKind.metadata);
    await Hive.openBox<dynamic>(HomeCataloguePrefs.boxName);
    await HomeCataloguePrefs.setCatalogue(
      ContentMode.anime,
      HomeCatalogueKind.source,
    );
    expect(HomeCataloguePrefs.catalogueKind, HomeCatalogueKind.source);
  });
}
