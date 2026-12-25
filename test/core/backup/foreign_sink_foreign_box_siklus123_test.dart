import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/backup/foreign_backup_import.dart';
import 'package:hutatsu/core/backup/foreign_import_library_sink.dart';
import 'package:hutatsu/core/metadata/catalog_id_mapping.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';

// Siklus123 RB5 box1: box foreign_import_library
// terbuka Box<String> tipe asing oleh jalur lain —
// _box() Hive.box<Map> throw HiveError dan abort
// add/list/purge sink impor (seam Box backup pola
// siklus118-122). Tipe asing harus fail-closed:
// add false, list kosong, purge 0, box asing utuh.
// Box dynamic berisi Map tetap terbaca/tertulis.
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp();
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.deleteFromDisk();
    await Hive.close();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  ForeignImportLibrarySink sink() => ForeignImportLibrarySink(
    currentProfileId: () => kDefaultProfileId,
    now: () => DateTime.utc(2026, 12, 23),
  );
  ForeignBackupEntry entry() => ForeignBackupEntry(
    title: 'A',
    refs: {CatalogRef.tryParse(CatalogKind.tmdb, 10)!},
    adultStatus: CatalogAdultStatus.safe,
  );
  const gate = CatalogGateContext(
    identityLoaded: true,
    isIncognito: false,
  );

  test('siklus123: box asing Box<String> fail-closed utuh', () async {
    final foreign = await Hive.openBox<String>(
      ForeignImportLibrarySink.boxName,
    );
    await foreign.put('entry:x', 'bukan-map');
    expect(await sink().add(entry()), isFalse);
    expect(await sink().listForActiveProfile(gate: gate), isEmpty);
    expect(await sink().purgeProfile(kDefaultProfileId), 0);
    expect(foreign.get('entry:x'), 'bukan-map');
  });

  test('siklus123: box dynamic Map tetap jalan', () async {
    await Hive.openBox<dynamic>(ForeignImportLibrarySink.boxName);
    expect(await sink().add(entry()), isTrue);
    final list = await sink().listForActiveProfile(gate: gate);
    expect(list, hasLength(1));
    expect(list.single['title'], 'A');
    expect(await sink().purgeProfile(kDefaultProfileId), 1);
  });
}
