import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/home/home_catalogue_prefs.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('homecat141');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed app_prefs fails closed, zero writes', () async {
    final foreign = await Hive.openBox<List>(HomeCataloguePrefs.boxName);
    await foreign.put('homeCatalogueMode', ['source']);
    final rev = HomeCataloguePrefs.revision.value;
    expect(HomeCataloguePrefs.catalogueKind, HomeCatalogueKind.metadata);
    expect(HomeCataloguePrefs.sourceId, isNull);
    expect(HomeCataloguePrefs.sourceIdFor(ContentMode.anime), isNull);
    await HomeCataloguePrefs.setCatalogue(
      ContentMode.anime,
      HomeCatalogueKind.source,
    );
    await HomeCataloguePrefs.setSourceSelected(true);
    await HomeCataloguePrefs.setSourceIdFor(
      ContentMode.anime,
      const EntityId('cs:x'),
    );
    await HomeCataloguePrefs.setSourceId(const EntityId('cs:y'));
    expect(HomeCataloguePrefs.revision.value, rev);
    expect(foreign.length, 1);
    expect(foreign.get('homeCatalogueMode'), ['source']);
  });

  test('closed app_prefs reads metadata and never throws', () async {
    final rev = HomeCataloguePrefs.revision.value;
    expect(HomeCataloguePrefs.catalogueKind, HomeCatalogueKind.metadata);
    expect(HomeCataloguePrefs.sourceIdFor(ContentMode.manga), isNull);
    await HomeCataloguePrefs.setSourceSelected(true);
    await HomeCataloguePrefs.setSourceIdFor(
      ContentMode.manga,
      const EntityId('cs:x'),
    );
    expect(HomeCataloguePrefs.revision.value, rev);
  });

  test('Object app_prefs is read and written', () async {
    final box = await Hive.openBox<Object>(HomeCataloguePrefs.boxName);
    await box.put('homeCatalogueMode', 'source');
    await box.put('homeCatalogueSourceId', 'legacy:id');
    expect(HomeCataloguePrefs.catalogueKind, HomeCatalogueKind.source);
    expect(HomeCataloguePrefs.sourceIdFor(ContentMode.anime), 'legacy:id');
    await HomeCataloguePrefs.setSourceIdFor(
      ContentMode.anime,
      const EntityId('cs:anikoto'),
    );
    expect(box.get('homeCatalogueSourceId.anime'), 'cs:anikoto');
    expect(box.get('homeCatalogueSourceId'), isNull);
    expect(HomeCataloguePrefs.sourceIdFor(ContentMode.anime), 'cs:anikoto');
    await HomeCataloguePrefs.setCatalogue(
      ContentMode.anime,
      HomeCatalogueKind.stremio,
    );
    expect(box.get('homeCatalogueMode'), 'stremio');
    expect(HomeCataloguePrefs.stremioSelected, isTrue);
  });

  test('mistyped homeCatalogueMode reads metadata', () async {
    final box = await Hive.openBox(HomeCataloguePrefs.boxName);
    await box.put('homeCatalogueMode', 42);
    expect(HomeCataloguePrefs.catalogueKind, HomeCatalogueKind.metadata);
  });
}
