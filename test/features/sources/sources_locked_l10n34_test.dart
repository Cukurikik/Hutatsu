import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/l10n/l10n.dart';

// Siklus34 jarum review silang33 RB6-review-RB1: the CloudStream phone
// twin still showed only the generic human error for a locked profile
// (the TV twin got the specific localized sentence in siklus33), and
// _confirmDeleteCsRepo awaited deleteRepo with no catch, so a locked
// profile's refusal escaped unhandled with no snack at all. The phone
// view's locked branch is pinned by source shape here, like the TV
// guard in sources_locked_l10n33_test.dart; the 12-locale key itself
// is proven by sources_locked_l10n32_test.dart.
void main() {
  test('cloudstream phone snacks localize the locked refusal', () {
    final phone = File(
      'lib/features/sources/cloudstream_sources_screen_phone.dart',
    ).readAsStringSync();
    expect(phone, contains('_csPhoneFailureMessage'));
    expect(phone, contains('l10n.restoreSourcesLockedFailed'));
    // Every wrapped failure snack goes through the helper: add-repo,
    // uninstall, check, update x2, install, plus the delete catch.
    expect('_csPhoneFailureMessage(l10n, e,'.allMatches(phone), hasLength(7));
    // deleteRepo throws the locked exception too: _confirmDeleteCsRepo
    // must catch it and snack, not let it escape unhandled, and the
    // removed snack must not follow a failure.
    final start = phone.indexOf('Future<void> _confirmDeleteCsRepo');
    final fn = phone.substring(start, phone.indexOf('/// READ-ONLY', start));
    expect(fn, contains('await sl<CloudStreamManager>().deleteRepo'));
    expect(fn, contains('catch (e)'));
    expect(fn.indexOf('catch (e)'), lessThan(fn.indexOf('l10n.removed')));
  });

  test('stremio fallback is a localized key, not hardcoded English', () async {
    final screen = File(
      'lib/features/sources/stremio_sources_screen.dart',
    ).readAsStringSync();
    expect(screen, contains('context.l10n.stremioRequestFailed'));
    expect(screen, isNot(contains("'Addon request failed'")));
    // Same shape as the five sibling screens' ...RequestFailed keys:
    // resolves non-empty in every shipped locale.
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = await AppLocalizations.delegate.load(locale);
      expect(
        l10n.stremioRequestFailed.trim(),
        isNotEmpty,
        reason: '$locale stremio request failed',
      );
    }
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    final id = await AppLocalizations.delegate.load(const Locale('id'));
    expect(en.stremioRequestFailed, 'Stremio request failed');
    expect(id.stremioRequestFailed, 'Permintaan Stremio gagal');
  });
}
