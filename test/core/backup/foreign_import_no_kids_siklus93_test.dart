import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/backup/foreign_import_library_sink.dart';

void main() {
  test('siklus93 foreign-import bebas gate umur', () {
    for (final path in [
      'lib/core/backup/foreign_import_library_sink.dart',
      'lib/features/backup/backup_screen.dart',
    ]) {
      final source = File(path).readAsStringSync();
      expect(source.contains('Kids profiles'), isFalse, reason: path);
      expect(source.contains('profil Kids'), isFalse, reason: path);
      expect(source.contains('Kids,'), isFalse, reason: path);
      expect(source.contains('18+'), isFalse, reason: path);
      expect(source.contains('activeProfile.isKids'), isFalse, reason: path);
      expect(source.contains('adultCatalogueToggle'), isFalse, reason: path);
      expect(source.contains('nsfwSourcesToggle'), isFalse, reason: path);
      expect(source.contains('gate.isKids'), isFalse, reason: path);
      expect(source.contains('gate.adultToggle18'), isFalse, reason: path);
    }
  });

  test('siklus93 gate terbuka untuk semua status, identity/incognito/guest '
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
    ]) {
      expect(gate.blockReason, isNotNull);
    }
  });
}
