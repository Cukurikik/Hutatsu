import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/backup/backup_service.dart';
import 'package:hutatsu/core/collections/smart_collection_store.dart';
import 'package:hutatsu/l10n/l10n.dart';

void main() {
  test('restore failure keys resolve in every shipped locale', () async {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = await AppLocalizations.delegate.load(locale);
      expect(l10n.restoreStremioAddonsFailed.trim(), isNotEmpty,
          reason: '$locale stremio');
      final smart = l10n.restoreSmartCollectionsRefused(2, 4);
      expect(smart, contains('2'), reason: '$locale smart imported');
      expect(smart, contains('4'), reason: '$locale smart refused');
    }
  });

  test('en keeps the old core wording, id is Indonesian', () async {
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    final id = await AppLocalizations.delegate.load(const Locale('id'));
    expect(
      en.restoreStremioAddonsFailed,
      'Stremio addons could not be restored. '
      'Current addons were kept.',
    );
    expect(
      en.restoreSmartCollectionsRefused(2, 4),
      'Smart collections: 2 restored, 4 refused '
      '(another profile, corrupt, or over the limit).',
    );
    expect(id.restoreStremioAddonsFailed, contains('tidak bisa dipulihkan'));
    expect(id.restoreSmartCollectionsRefused(2, 4),
        contains('Koleksi pintar: 2 dipulihkan, 4 ditolak'));
  });

  test('structured failures still count as failures', () {
    const clean = RestoreReport(restored: {}, failures: []);
    expect(clean.hasFailures, isFalse);
    const stremio = RestoreReport(
      restored: {},
      failures: [],
      stremioAddonsFailed: true,
    );
    expect(stremio.hasFailures, isTrue);
    const smart = RestoreReport(
      restored: {},
      failures: [],
      smartCollections: SmartImportReport(imported: 2, skippedInvalid: 4),
    );
    expect(smart.hasFailures, isTrue);
    const smartClean = RestoreReport(
      restored: {},
      failures: [],
      smartCollections: SmartImportReport(imported: 2),
    );
    expect(smartClean.hasFailures, isFalse);
  });
}
