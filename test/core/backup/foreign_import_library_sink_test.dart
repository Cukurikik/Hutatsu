import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/backup/foreign_backup_import.dart';
import 'package:hutatsu/core/backup/foreign_import_library_sink.dart';
import 'package:hutatsu/core/metadata/catalog_id_mapping.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

ForeignBackupEntry entry(
  String title, {
  int tmdb = 1,
  CatalogAdultStatus adult = CatalogAdultStatus.safe,
}) => ForeignBackupEntry(
  title: title,
  refs: {CatalogRef.tryParse(CatalogKind.tmdb, tmdb)!},
  adultStatus: adult,
);

const adultGate = CatalogGateContext(
  identityLoaded: true,
  isKids: false,
  isIncognito: false,
  adultToggle18: true,
);
const kidsGate = CatalogGateContext(
  identityLoaded: true,
  isKids: true,
  isIncognito: false,
);

void main() {
  late Directory dir;
  late ProfileId current;
  late ForeignImportLibrarySink sink;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('foreign_sink_test');
    Hive.init(dir.path);
    current = kDefaultProfileId;
    sink = ForeignImportLibrarySink(
      currentProfileId: () => current,
      now: () => DateTime.utc(2026, 12, 19),
    );
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    await Hive.close();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  test('add stores sanitized entry once; shared ref dedupes', () async {
    expect(await sink.add(entry('A', tmdb: 10)), isTrue);
    expect(await sink.add(entry('A again', tmdb: 10)), isFalse);
    final list = await sink.listForActiveProfile(gate: adultGate);
    expect(list, hasLength(1));
    expect(list.single['title'], 'A');
    expect(list.single['refs'], ['tmdb:10']);
    expect(list.single['importedAt'], '2026-12-19T00:00:00.000Z');
  });

  test('profiles are isolated; purge touches only its profile', () async {
    await sink.add(entry('Default', tmdb: 1));
    current = const ProfileId('kid-1');
    expect(await sink.listForActiveProfile(gate: adultGate), isEmpty);
    // Same ref may exist in another profile bucket.
    expect(await sink.add(entry('Kid copy', tmdb: 1)), isTrue);
    expect(await sink.purgeProfile(const ProfileId('kid-1')), 1);
    current = kDefaultProfileId;
    expect(await sink.listForActiveProfile(gate: adultGate), hasLength(1));
  });

  test('guest profile cannot write or read', () async {
    current = kGuestProfileId;
    expect(await sink.add(entry('G', tmdb: 2)), isFalse);
    expect(await sink.listForActiveProfile(gate: adultGate), isEmpty);
    expect(await sink.purgeProfile(kGuestProfileId), 0);
  });

  test('read gate hides adult/unknown from kids and closed gates', () async {
    await sink.add(entry('Safe', tmdb: 3));
    await sink.add(entry('Spicy', tmdb: 4, adult: CatalogAdultStatus.adult));
    await sink.add(
      entry('Mystery', tmdb: 5, adult: CatalogAdultStatus.unknown),
    );
    final kids = await sink.listForActiveProfile(gate: kidsGate);
    expect(kids.map((e) => e['title']), ['Safe']);
    expect(
      await sink.listForActiveProfile(gate: const CatalogGateContext()),
      isEmpty,
    );
    expect(
      await sink.listForActiveProfile(
        gate: catalogGateForProfile(
          identityLoaded: true,
          isKids: false,
          isIncognito: true,
          adultCatalogueToggle: true,
          nsfwSourcesToggle: true,
        ),
      ),
      isEmpty,
    );
    expect(await sink.listForActiveProfile(gate: adultGate), hasLength(3));
  });

  test('apply end-to-end: fingerprint + gate recheck + sink', () async {
    const importer = ForeignBackupImporter();
    final preview = importer.preview(
      [
        {'title': 'One', 'tmdbId': 7, 'adult': false},
        {'title': 'Two', 'malId': 8, 'adult': false},
      ],
      gate: adultGate,
    );
    final bad = await importer.apply(
      preview,
      confirmedFingerprint: 'stale',
      gate: adultGate,
      sink: sink,
    );
    expect(bad.rejected, isTrue);
    expect(await sink.listForActiveProfile(gate: adultGate), isEmpty);

    final ok = await importer.apply(
      preview,
      confirmedFingerprint: preview.fingerprint,
      gate: adultGate,
      sink: sink,
    );
    expect(ok.added, 2);
    final again = await importer.apply(
      preview,
      confirmedFingerprint: preview.fingerprint,
      gate: adultGate,
      sink: sink,
    );
    expect(again.added, 0);
    expect(again.alreadyPresent, 2);
  });

  test('catalogGateForProfile defaults fail closed', () {
    final gate = catalogGateForProfile(
      identityLoaded: false,
      isKids: true,
      isIncognito: true,
    );
    expect(gate.allows(CatalogAdultStatus.safe), isFalse);
    final open = catalogGateForProfile(
      identityLoaded: true,
      isKids: false,
      isIncognito: false,
    );
    expect(open.allows(CatalogAdultStatus.safe), isTrue);
    expect(open.allows(CatalogAdultStatus.unknown), isFalse);
    expect(open.allows(CatalogAdultStatus.adult), isFalse);
  });

  test('either existing 18+ toggle opens adult/unknown for adults', () {
    for (final gate in [
      catalogGateForProfile(
        identityLoaded: true,
        isKids: false,
        isIncognito: false,
        adultCatalogueToggle: true,
      ),
      catalogGateForProfile(
        identityLoaded: true,
        isKids: false,
        isIncognito: false,
        nsfwSourcesToggle: true,
      ),
    ]) {
      expect(gate.allows(CatalogAdultStatus.safe), isTrue);
      expect(gate.allows(CatalogAdultStatus.unknown), isTrue);
      expect(gate.allows(CatalogAdultStatus.adult), isTrue);
    }
  });

  test('toggle on never overrides Kids, incognito, guest, unloaded', () {
    final kids = catalogGateForProfile(
      identityLoaded: true,
      isKids: true,
      isIncognito: false,
      adultCatalogueToggle: true,
      nsfwSourcesToggle: true,
    );
    expect(kids.allows(CatalogAdultStatus.safe), isTrue);
    expect(kids.allows(CatalogAdultStatus.unknown), isFalse);
    expect(kids.allows(CatalogAdultStatus.adult), isFalse);

    for (final gate in [
      catalogGateForProfile(
        identityLoaded: true,
        isKids: false,
        isIncognito: true,
        adultCatalogueToggle: true,
        nsfwSourcesToggle: true,
      ),
      catalogGateForProfile(
        identityLoaded: true,
        isKids: false,
        isIncognito: false,
        isGuest: true,
        adultCatalogueToggle: true,
        nsfwSourcesToggle: true,
      ),
      catalogGateForProfile(
        identityLoaded: false,
        isKids: false,
        isIncognito: false,
        adultCatalogueToggle: true,
        nsfwSourcesToggle: true,
      ),
    ]) {
      expect(gate.allows(CatalogAdultStatus.safe), isFalse);
      expect(gate.allows(CatalogAdultStatus.unknown), isFalse);
      expect(gate.allows(CatalogAdultStatus.adult), isFalse);
    }
  });

  test(
    'preview honours toggle; turning it off before apply refuses '
    'adult/unknown but keeps safe',
    () async {
      const importer = ForeignBackupImporter();
      final file = [
        {'title': 'Safe', 'tmdbId': 21, 'adult': false},
        {'title': 'Spicy', 'tmdbId': 22, 'adult': true},
        {'title': 'Mystery', 'tmdbId': 23},
      ];
      final toggleOn = catalogGateForProfile(
        identityLoaded: true,
        isKids: false,
        isIncognito: false,
        adultCatalogueToggle: true,
      );
      final preview = importer.preview(file, gate: toggleOn);
      expect(preview.entries, hasLength(3));
      expect(preview.blockedByGate, 0);

      final toggleOff = catalogGateForProfile(
        identityLoaded: true,
        isKids: false,
        isIncognito: false,
      );
      final offPreview = importer.preview(file, gate: toggleOff);
      expect(offPreview.entries.map((e) => e.title), ['Safe']);
      expect(offPreview.blockedByGate, 2);

      // Toggle dimatikan di antara pratinjau dan terapkan: gate
      // dibaca ulang saat apply, entri dewasa/tidak diketahui
      // ditolak dan dihitung, yang aman tetap masuk.
      final report = await importer.apply(
        preview,
        confirmedFingerprint: preview.fingerprint,
        gate: toggleOff,
        sink: sink,
      );
      expect(report.rejected, isFalse);
      expect(report.added, 1);
      expect(report.refusedByGate, 2);
      final stored = await sink.listForActiveProfile(gate: adultGate);
      expect(stored.map((e) => e['title']), ['Safe']);
    },
  );

  test('guest gate rejects apply entirely, nothing written', () async {
    const importer = ForeignBackupImporter();
    final preview = importer.preview(
      [
        {'title': 'Safe', 'tmdbId': 31, 'adult': false},
      ],
      gate: adultGate,
    );
    final guestGate = catalogGateForProfile(
      identityLoaded: true,
      isKids: false,
      isIncognito: false,
      isGuest: true,
      adultCatalogueToggle: true,
      nsfwSourcesToggle: true,
    );
    final report = await importer.apply(
      preview,
      confirmedFingerprint: preview.fingerprint,
      gate: guestGate,
      sink: sink,
    );
    expect(report.rejected, isTrue);
    expect(report.added, 0);
    expect(await sink.listForActiveProfile(gate: adultGate), isEmpty);
  });
}
