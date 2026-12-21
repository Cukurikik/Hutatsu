import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hayase/hayase_manager.dart';
import 'package:hutatsu/core/nuvio/nuvio_manager.dart';
import 'package:hutatsu/l10n/l10n.dart';

// Siklus36 jarum papan review35 RB6->RB1: 5 manager lain snack
// error.message Inggris + httpStatus null->HTTP 0. Slice ini
// Hayase tuntas satu manager (pola Nuvio siklus35) + kontrak
// httpStatus Nuvio/Hayase. Message Inggris persis wording lama.
void main() {
  test('hayase screen localizes by kind, never snacks error.message', () {
    final screen = File(
      'lib/features/sources/hayase_sources_screen.dart',
    ).readAsStringSync();
    expect(screen, isNot(contains('return error.message')));
    for (final kind in HayaseInstallErrorKind.values) {
      expect(screen, contains('HayaseInstallErrorKind.${kind.name}'));
    }
    final manager = File(
      'lib/core/hayase/hayase_manager.dart',
    ).readAsStringSync();
    expect(manager, isNot(contains("HayaseInstallException('")));
    expect(manager, isNot(contains('HayaseInstallException(e.message)')));
    final nuvioScreen = File(
      'lib/features/sources/nuvio_sources_screen.dart',
    ).readAsStringSync();
    expect(nuvioScreen, isNot(contains('error.status ?? 0')));
  });

  test('kind messages keep the exact pre-slice English wording', () {
    String msg(HayaseInstallErrorKind kind, {int? status, int? count}) =>
        HayaseInstallException(kind, status: status, count: count).message;
    expect(
      msg(HayaseInstallErrorKind.notIndex),
      'That URL did not return a Hayase extension index.',
    );
    expect(
      msg(HayaseInstallErrorKind.invalidIndexUrl),
      'Enter a public https Hayase index URL.',
    );
    expect(
      msg(HayaseInstallErrorKind.noSupportedExtensionsFiltered, count: 3),
      'That index lists no supported extensions (3 filtered out: '
      'only torrent extensions are supported; NZB, subtitle and '
      'WebSeed are not).',
    );
    expect(
      msg(HayaseInstallErrorKind.noSupportedExtensions),
      'That index lists no supported extensions.',
    );
    expect(
      msg(HayaseInstallErrorKind.refreshKeptInstalled),
      'That index could not be refreshed; the installed copy was kept.',
    );
    expect(
      msg(HayaseInstallErrorKind.repositoryRemoved),
      'This repository was removed.',
    );
    expect(
      msg(HayaseInstallErrorKind.extensionNoLongerInRepository),
      'This extension is no longer in the repository.',
    );
    expect(
      msg(HayaseInstallErrorKind.flaggedSourcesToggleOff),
      'This extension is flagged 18+ and the 18+ sources toggle is off.',
    );
    expect(
      msg(HayaseInstallErrorKind.codeTooLarge),
      'The extension code is too large.',
    );
    expect(
      msg(HayaseInstallErrorKind.noHayaseSourceExport),
      'This extension does not export a Hayase source.',
    );
    expect(
      msg(HayaseInstallErrorKind.onlyPublicHttps),
      'Only public https URLs can be added.',
    );
    expect(
      msg(HayaseInstallErrorKind.rateLimited),
      'The host is rate-limiting requests. Try again later.',
    );
    expect(msg(HayaseInstallErrorKind.timedOut), 'The request timed out.');
    expect(
      msg(HayaseInstallErrorKind.fileTooLarge),
      'That file is too large.',
    );
    expect(
      msg(HayaseInstallErrorKind.httpStatus, status: 503),
      'The host answered HTTP 503.',
    );
    expect(msg(HayaseInstallErrorKind.requestFailed), 'The request failed.');
    expect(
      msg(HayaseInstallErrorKind.tooManyRedirects),
      'Too many redirects.',
    );
  });

  test('httpStatus without status is a contract violation', () {
    // Debug assert fires; release fallback in message/screen is
    // the requestFailed wording, never HTTP 0/null (guard above
    // pins the screen side, no error.status ?? 0).
    expect(
      () => HayaseInstallException(HayaseInstallErrorKind.httpStatus),
      throwsAssertionError,
    );
    expect(
      () => NuvioInstallException(NuvioInstallErrorKind.httpStatus),
      throwsAssertionError,
    );
  });

  test('all 17 install keys resolve in every shipped locale', () async {
    List<String> keys(AppLocalizations l) => [
      l.hayaseInstallNotIndex,
      l.hayaseInstallInvalidUrl,
      l.hayaseInstallNoSupportedFiltered(3),
      l.hayaseInstallNoSupported,
      l.hayaseInstallRefreshKept,
      l.hayaseInstallRepositoryRemoved,
      l.hayaseInstallExtensionGone,
      l.hayaseInstallFlaggedToggleOff,
      l.hayaseInstallCodeTooLarge,
      l.hayaseInstallNoSourceExport,
      l.hayaseInstallOnlyPublicHttps,
      l.hayaseInstallRateLimited,
      l.hayaseInstallTimedOut,
      l.hayaseInstallFileTooLarge,
      l.hayaseInstallHttpStatus(503),
      l.hayaseInstallRequestFailed,
      l.hayaseInstallTooManyRedirects,
    ];
    expect(AppLocalizations.supportedLocales, hasLength(12));
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = await AppLocalizations.delegate.load(locale);
      for (final value in keys(l10n)) {
        expect(value.trim(), isNotEmpty, reason: '$locale: $value');
      }
      expect(keys(l10n)[2], contains('3'), reason: '$locale count');
      expect(keys(l10n)[14], contains('503'), reason: '$locale http');
    }
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    final id = await AppLocalizations.delegate.load(const Locale('id'));
    for (final kind in HayaseInstallErrorKind.values) {
      expect(
        keys(en),
        contains(
          HayaseInstallException(kind, status: 503, count: 3).message,
        ),
        reason: kind.name,
      );
    }
    expect(
      id.hayaseInstallInvalidUrl,
      'Masukkan URL indeks Hayase https publik.',
    );
    expect(id.hayaseInstallNoSupportedFiltered(2), contains('2 tersaring'));
    expect(id.hayaseInstallHttpStatus(404), 'Host menjawab HTTP 404.');
  });
}
