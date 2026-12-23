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
  isIncognito: false,
);
const incognitoGate = CatalogGateContext(
  identityLoaded: true,
  isIncognito: true,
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

  test('read gate open shows adult/unknown, closed gates hide all', () async {
    await sink.add(entry('Safe', tmdb: 3));
    await sink.add(entry('Spicy', tmdb: 4, adult: CatalogAdultStatus.adult));
    await sink.add(
      entry('Mystery', tmdb: 5, adult: CatalogAdultStatus.unknown),
    );
    final open = await sink.listForActiveProfile(gate: adultGate);
    expect(open.map((e) => e['title']), ['Mystery', 'Safe', 'Spicy']);
    expect(
      await sink.listForActiveProfile(gate: const CatalogGateContext()),
      isEmpty,
    );
    expect(
      await sink.listForActiveProfile(
        gate: catalogGateForProfile(
          identityLoaded: true,
          isIncognito: true,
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
      isIncognito: true,
    );
    expect(gate.blockReason, isNotNull);
    final open = catalogGateForProfile(
      identityLoaded: true,
      isIncognito: false,
    );
    expect(open.blockReason, isNull);
    expect(open.blockReason, isNull);
    expect(open.blockReason, isNull);
  });

  test('open gate allows adult/unknown without any toggle', () {
    for (final gate in [
      catalogGateForProfile(
        identityLoaded: true,
        isIncognito: false,
      ),
      catalogGateForProfile(
        identityLoaded: true,
        isIncognito: false,
      ),
    ]) {
      expect(gate.blockReason, isNull);
      expect(gate.blockReason, isNull);
      expect(gate.blockReason, isNull);
    }
  });

  test('open gate never overrides incognito, guest, unloaded', () {
    final open = catalogGateForProfile(
      identityLoaded: true,
      isIncognito: false,
    );
    expect(open.blockReason, isNull);
    expect(open.blockReason, isNull);
    expect(open.blockReason, isNull);

    for (final gate in [
      catalogGateForProfile(
        identityLoaded: true,
        isIncognito: true,
      ),
      catalogGateForProfile(
        identityLoaded: true,
        isIncognito: false,
        isGuest: true,
      ),
      catalogGateForProfile(
        identityLoaded: false,
        isIncognito: false,
      ),
    ]) {
      expect(gate.blockReason, isNotNull);
      expect(gate.blockReason, isNotNull);
      expect(gate.blockReason, isNotNull);
    }
  });

  test(
    'preview and apply allow adult/unknown; incognito at apply '
    'refuses all',
    () async {
      const importer = ForeignBackupImporter();
      final file = [
        {'title': 'Safe', 'tmdbId': 21, 'adult': false},
        {'title': 'Spicy', 'tmdbId': 22, 'adult': true},
        {'title': 'Mystery', 'tmdbId': 23},
      ];
      final openGate = catalogGateForProfile(
        identityLoaded: true,
        isIncognito: false,
      );
      final preview = importer.preview(file, gate: openGate);
      expect(preview.entries, hasLength(3));
      expect(preview.blockedByGate, 0);

      final incognitoGate = catalogGateForProfile(
        identityLoaded: true,
        isIncognito: true,
      );
      final closedPreview = importer.preview(file, gate: incognitoGate);
      expect(closedPreview.entries, isEmpty);
      expect(closedPreview.blockedByGate, 3);

      // Incognito menyala di antara pratinjau dan terapkan: gate
      // dibaca ulang saat apply, semua entri ditolak dan dihitung.
      final report = await importer.apply(
        preview,
        confirmedFingerprint: preview.fingerprint,
        gate: incognitoGate,
        sink: sink,
      );
      expect(report.rejected, isTrue);
      expect(report.added, 0);
      final stored = await sink.listForActiveProfile(gate: adultGate);
      expect(stored, isEmpty);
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
      isIncognito: false,
      isGuest: true,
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
