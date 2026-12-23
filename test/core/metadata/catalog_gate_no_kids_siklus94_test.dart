import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/backup/foreign_import_library_sink.dart';
import 'package:hutatsu/core/metadata/catalog_id_mapping.dart';

void main() {
  test('siklus94 fondasi CatalogGateContext nol gate umur', () {
    for (final path in [
      'lib/core/metadata/catalog_id_mapping.dart',
      'lib/core/backup/foreign_backup_import.dart',
      'lib/core/backup/foreign_import_library_sink.dart',
    ]) {
      final source = File(path).readAsStringSync();
      expect(source.contains('Kids'), isFalse, reason: path);
      expect(source.contains('isKids'), isFalse, reason: path);
      expect(source.contains('adultToggle18'), isFalse, reason: path);
      expect(source.contains('kidsProfile'), isFalse, reason: path);
      expect(source.contains('adultToggleOff'), isFalse, reason: path);
    }
  });

  test('siklus94 gate terbuka semua status, identity/incognito/guest '
      'tetap tertutup', () {
    final open = catalogGateForProfile(
      identityLoaded: true,
      isIncognito: false,
    );
    expect(open.blockReason, isNull);
    for (final gate in [
      catalogGateForProfile(identityLoaded: false, isIncognito: false),
      catalogGateForProfile(identityLoaded: true, isIncognito: true),
      catalogGateForProfile(
        identityLoaded: true,
        isIncognito: false,
        isGuest: true,
      ),
      const CatalogGateContext(),
    ]) {
      expect(gate.blockReason, isNotNull);
    }
    expect(
      const CatalogGateContext(
        identityLoaded: true,
        isIncognito: false,
      ).blockReason,
      isNull,
    );
  });
}
