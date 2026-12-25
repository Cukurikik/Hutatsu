import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/backup/foreign_backup_import.dart';
import 'package:hutatsu/core/backup/foreign_import_library_sink.dart';
import 'package:hutatsu/core/metadata/catalog_id_mapping.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';

ForeignBackupEntry _entry() => ForeignBackupEntry(
  title: 'Pin130',
  refs: {CatalogRef.tryParse(CatalogKind.tmdb, 130)!},
  adultStatus: CatalogAdultStatus.safe,
);

const _gate = CatalogGateContext(identityLoaded: true, isIncognito: false);

void main() {
  late Directory dir;
  late ForeignImportLibrarySink sink;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('foreign_sink_s130');
    Hive.init(dir.path);
    sink = ForeignImportLibrarySink(
      currentProfileId: () => kDefaultProfileId,
      now: () => DateTime.utc(2026, 12, 23),
    );
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    await Hive.close();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  test('box tipe asing fail-closed, box asing utuh', () async {
    final foreign = await Hive.openBox<String>(
      ForeignImportLibrarySink.boxName,
    );
    await foreign.put('sentinel', 'keep');
    expect(await sink.add(_entry()), isFalse);
    expect(await sink.listForActiveProfile(gate: _gate), isEmpty);
    expect(await sink.purgeProfile(kDefaultProfileId), 0);
    expect(foreign.get('sentinel'), 'keep');
    expect(foreign.length, 1);
  });

  test('box dynamic terbaca+tertulis, nilai bukan Map dilewati', () async {
    final box = await Hive.openBox<dynamic>(
      ForeignImportLibrarySink.boxName,
    );
    await box.put('entry:junk', 'bukan-map');
    expect(await sink.add(_entry()), isTrue);
    final list = await sink.listForActiveProfile(gate: _gate);
    expect(list, hasLength(1));
    expect(list.single['title'], 'Pin130');
    expect(box.get('entry:junk'), 'bukan-map');
  });
}
