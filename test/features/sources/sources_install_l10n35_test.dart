import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/nuvio/nuvio_manager.dart';
import 'package:hutatsu/core/nuvio/nuvio_manifest.dart';
import 'package:hutatsu/l10n/l10n.dart';

// Siklus35 jarum papan review34: l10n penuh InstallException slice
// tersendiri, dimulai dari manager terkecil (Nuvio, 21 throw).
// Before this slice the Nuvio screen snacked error.message, the raw
// English sentence built by the manager/parser, in every locale.
// Now every throw carries a kind, the screen localizes by kind, and
// message keeps the exact English wording for logs and older tests.
void main() {
  test('nuvio screen localizes by kind, never snacks error.message', () {
    final screen = File(
      'lib/features/sources/nuvio_sources_screen.dart',
    ).readAsStringSync();
    expect(screen, isNot(contains('return error.message')));
    for (final kind in NuvioInstallErrorKind.values) {
      expect(screen, contains('NuvioInstallErrorKind.${kind.name}'));
    }
    final manager = File(
      'lib/core/nuvio/nuvio_manager.dart',
    ).readAsStringSync();
    expect(manager, isNot(contains("NuvioInstallException('")));
    expect(manager, isNot(contains('NuvioInstallException(e.message)')));
  });

  test('kind messages keep the exact pre-slice English wording', () {
    String msg(NuvioInstallErrorKind kind, {int? status}) =>
        NuvioInstallException(kind, status: status).message;
    expect(
      msg(NuvioInstallErrorKind.invalidManifestUrl),
      'Enter a public https manifest URL.',
    );
    expect(
      msg(NuvioInstallErrorKind.noUsableScrapers),
      'That manifest lists no usable scrapers.',
    );
    expect(
      msg(NuvioInstallErrorKind.scraperDisabled),
      'This scraper is disabled by its repository.',
    );
    expect(
      msg(NuvioInstallErrorKind.notManifest),
      'That URL did not return a Nuvio plugin manifest.',
    );
    expect(
      msg(NuvioInstallErrorKind.notRepositoryManifest),
      'That URL is not a Nuvio plugin repository manifest.',
    );
    expect(
      msg(NuvioInstallErrorKind.stremioManifest),
      'That URL is not a Nuvio plugin repository manifest. '
      'Stremio-style addon manifests belong under Stremio addons.',
    );
    expect(
      msg(NuvioInstallErrorKind.onlyPublicHttps),
      'Only public https URLs can be added.',
    );
    expect(
      msg(NuvioInstallErrorKind.rateLimited),
      'The host is rate-limiting requests. Try again later.',
    );
    expect(msg(NuvioInstallErrorKind.timedOut), 'The request timed out.');
    expect(msg(NuvioInstallErrorKind.fileTooLarge), 'That file is too large.');
    expect(
      msg(NuvioInstallErrorKind.httpStatus, status: 503),
      'The host answered HTTP 503.',
    );
    expect(msg(NuvioInstallErrorKind.requestFailed), 'The request failed.');
    expect(
      msg(NuvioInstallErrorKind.tooManyRedirects),
      'Too many redirects.',
    );
    expect(
      const NuvioManifestException(
        NuvioManifestErrorKind.notRepositoryManifest,
      ).message,
      'That URL is not a Nuvio plugin repository manifest.',
    );
    expect(
      const NuvioManifestException(
        NuvioManifestErrorKind.stremioManifest,
      ).message,
      contains('Stremio-style addon manifests'),
    );
  });

  test('all 13 install keys resolve in every shipped locale', () async {
    List<String> keys(AppLocalizations l) => [
      l.nuvioInstallInvalidUrl,
      l.nuvioInstallNoUsableScrapers,
      l.nuvioInstallScraperDisabled,
      l.nuvioInstallNotManifest,
      l.nuvioInstallNotRepositoryManifest,
      l.nuvioInstallStremioManifest,
      l.nuvioInstallOnlyPublicHttps,
      l.nuvioInstallRateLimited,
      l.nuvioInstallTimedOut,
      l.nuvioInstallFileTooLarge,
      l.nuvioInstallHttpStatus(503),
      l.nuvioInstallRequestFailed,
      l.nuvioInstallTooManyRedirects,
    ];
    expect(AppLocalizations.supportedLocales, hasLength(12));
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = await AppLocalizations.delegate.load(locale);
      for (final value in keys(l10n)) {
        expect(value.trim(), isNotEmpty, reason: '$locale: $value');
      }
      expect(keys(l10n)[10], contains('503'), reason: '$locale http status');
    }
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    final id = await AppLocalizations.delegate.load(const Locale('id'));
    // English is the exact pre-slice wording, kind by kind.
    for (final kind in NuvioInstallErrorKind.values) {
      expect(
        keys(en),
        contains(NuvioInstallException(kind, status: 503).message),
        reason: kind.name,
      );
    }
    expect(id.nuvioInstallInvalidUrl, 'Masukkan URL manifest https publik.');
    expect(id.nuvioInstallRateLimited, contains('membatasi laju'));
    expect(id.nuvioInstallHttpStatus(404), 'Host menjawab HTTP 404.');
  });
}
