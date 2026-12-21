import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/backup/backup_service.dart';
import 'package:hutatsu/l10n/l10n.dart';

void main() {
  test('sources-locked restore key resolves in every shipped locale',
      () async {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = await AppLocalizations.delegate.load(locale);
      expect(l10n.restoreSourcesLockedFailed.trim(), isNotEmpty,
          reason: '$locale sources locked');
    }
  });

  test('en keeps the old core wording, id is Indonesian', () async {
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    final id = await AppLocalizations.delegate.load(const Locale('id'));
    expect(
      en.restoreSourcesLockedFailed,
      "This profile uses the main profile's sources.",
    );
    expect(id.restoreSourcesLockedFailed,
        'Profil ini menggunakan sumber profil utama.');
  });

  test('structured sources-locked failure still counts as a failure', () {
    const clean = RestoreReport(restored: {}, failures: []);
    expect(clean.hasFailures, isFalse);
    const locked = RestoreReport(
      restored: {},
      failures: [],
      sourcesLockedFailed: true,
    );
    expect(locked.hasFailures, isTrue);
  });
}
