import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/profiles/profile_sources.dart';
import 'package:hutatsu/l10n/l10n.dart';

void main() {
  test('sources-locked key resolves in every shipped locale', () async {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = await AppLocalizations.delegate.load(locale);
      expect(
        l10n.restoreSourcesLockedFailed.trim(),
        isNotEmpty,
        reason: '$locale sources locked',
      );
    }
  });

  test('en keeps the old core wording, id is Indonesian', () async {
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    final id = await AppLocalizations.delegate.load(const Locale('id'));
    expect(en.restoreSourcesLockedFailed, SourcesLockedException.message);
    expect(
      id.restoreSourcesLockedFailed,
      'Profil ini menggunakan sumber profil utama.',
    );
  });

  test('sources screens show the localized locked message', () {
    const screens = [
      'seanime',
      'nuvio',
      'hayase',
      'shosetsu',
      'echo',
      'kotatsu',
      'lnreader',
    ];
    for (final name in screens) {
      final source = File(
        'lib/features/sources/${name}_sources_screen.dart',
      ).readAsStringSync();
      expect(
        source,
        contains('context.l10n.restoreSourcesLockedFailed'),
        reason: '$name screen must localize the locked message',
      );
      expect(
        source,
        isNot(contains('SourcesLockedException.message')),
        reason: '$name screen must not show the English core message',
      );
      expect(
        source,
        isNot(contains('is SourcesLockedException) return error.toString()')),
        reason: '$name screen must not print the exception as-is',
      );
    }
  });
}
