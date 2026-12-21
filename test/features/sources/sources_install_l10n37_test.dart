import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/seanime/seanime_manager.dart';
import 'package:hutatsu/core/seanime/seanime_marketplace.dart';
import 'package:hutatsu/core/shosetsu/shosetsu_manager.dart';
import 'package:hutatsu/l10n/l10n.dart';

// Siklus37 jarum papan laporan36/review36 RB6->RB1: Seanime +
// Shosetsu snack error.message Inggris. Slice ini dua manager
// tuntas pola kind+l10n Nuvio siklus35/Hayase siklus36.
// Message Inggris persis wording lama; Echo (RB5) + Stremio
// tetap papan.
void main() {
  test('screens localize by kind, never snack error.message', () {
    final seanimeScreen = File(
      'lib/features/sources/seanime_sources_screen.dart',
    ).readAsStringSync();
    expect(seanimeScreen, isNot(contains('return error.message')));
    expect(seanimeScreen, isNot(contains('error.count ?? 0')));
    expect(seanimeScreen, isNot(contains('error.status ?? 0')));
    for (final kind in SeanimeInstallErrorKind.values) {
      expect(seanimeScreen, contains('SeanimeInstallErrorKind.${kind.name}'));
    }
    final shosetsuScreen = File(
      'lib/features/sources/shosetsu_sources_screen.dart',
    ).readAsStringSync();
    expect(shosetsuScreen, isNot(contains('return error.message')));
    expect(shosetsuScreen, isNot(contains('error.status ?? 0')));
    for (final kind in ShosetsuInstallErrorKind.values) {
      expect(
        shosetsuScreen,
        contains('ShosetsuInstallErrorKind.${kind.name}'),
      );
    }
    final seanimeManager = File(
      'lib/core/seanime/seanime_manager.dart',
    ).readAsStringSync();
    expect(seanimeManager, isNot(contains("SeanimeInstallException('")));
    expect(
      seanimeManager,
      isNot(contains('SeanimeInstallException(e.message)')),
    );
    final marketplace = File(
      'lib/core/seanime/seanime_marketplace.dart',
    ).readAsStringSync();
    expect(marketplace, isNot(contains("SeanimeFormatException('")));
    final shosetsuManager = File(
      'lib/core/shosetsu/shosetsu_manager.dart',
    ).readAsStringSync();
    expect(shosetsuManager, isNot(contains("ShosetsuInstallException('")));
    expect(
      shosetsuManager,
      isNot(contains('ShosetsuInstallException(e.message)')),
    );
  });

  test('seanime kind messages keep exact pre-slice English', () {
    String msg(
      SeanimeInstallErrorKind kind, {
      int? status,
      int? count,
      String? detail,
    }) => SeanimeInstallException(
      kind,
      status: status,
      count: count,
      detail: detail,
    ).message;
    expect(
      msg(SeanimeInstallErrorKind.invalidUrl),
      'Enter a public https marketplace or manifest URL.',
    );
    expect(
      msg(SeanimeInstallErrorKind.notMarketplace),
      'That URL did not return a Seanime marketplace.',
    );
    expect(
      msg(SeanimeInstallErrorKind.noSupportedExtensionsFiltered, count: 3),
      'That marketplace lists no supported extensions (3 filtered out: '
      'only online-stream and manga providers are supported).',
    );
    expect(
      msg(SeanimeInstallErrorKind.noSupportedExtensions),
      'That marketplace lists no supported extensions.',
    );
    expect(
      msg(SeanimeInstallErrorKind.notManifest),
      'That URL did not return a Seanime extension manifest.',
    );
    expect(
      msg(SeanimeInstallErrorKind.manifestRefreshKeptInstalled),
      'That manifest could not be refreshed; '
      'the installed copy was kept.',
    );
    expect(
      msg(SeanimeInstallErrorKind.marketplaceRefreshKeptInstalled),
      'That marketplace could not be refreshed; '
      'the installed copy was kept.',
    );
    expect(
      msg(SeanimeInstallErrorKind.repositoryRemoved),
      'This repository was removed.',
    );
    expect(
      msg(SeanimeInstallErrorKind.extensionNoLongerInRepository),
      'This extension is no longer in the repository.',
    );
    expect(
      msg(SeanimeInstallErrorKind.unsupportedLanguage, detail: 'rust'),
      'Unsupported extension language: rust.',
    );
    expect(
      msg(SeanimeInstallErrorKind.flaggedSourcesToggleOff),
      'This extension is flagged 18+ and the 18+ sources toggle is off.',
    );
    expect(
      msg(SeanimeInstallErrorKind.manifestNotJson),
      'The extension manifest is not valid JSON.',
    );
    expect(
      msg(SeanimeInstallErrorKind.codeTooLarge),
      'The extension code is too large.',
    );
    expect(
      msg(SeanimeInstallErrorKind.unsupportedType, detail: 'plugin'),
      'Unsupported Seanime extension type: plugin. '
      'Only online-stream and manga providers are supported.',
    );
    expect(
      msg(SeanimeInstallErrorKind.unsupportedTypeUnknown),
      'Unsupported Seanime extension type.',
    );
    expect(
      msg(SeanimeInstallErrorKind.manifestTypeMismatch),
      'The extension manifest type does not match its marketplace entry.',
    );
    expect(
      msg(SeanimeInstallErrorKind.manifestNoId),
      'The extension manifest has no id.',
    );
    expect(
      msg(SeanimeInstallErrorKind.manifestIdMismatch),
      'The extension manifest id does not match its marketplace entry.',
    );
    expect(
      msg(SeanimeInstallErrorKind.manifestNoCode),
      'The extension manifest carries no code.',
    );
    expect(
      msg(SeanimeInstallErrorKind.codeUrlNotPublicHttps),
      'The extension code URL is not a public https URL.',
    );
    expect(
      msg(SeanimeInstallErrorKind.onlyPublicHttps),
      'Only public https URLs can be added.',
    );
    expect(
      msg(SeanimeInstallErrorKind.rateLimited),
      'The host is rate-limiting requests. Try again later.',
    );
    expect(msg(SeanimeInstallErrorKind.timedOut), 'The request timed out.');
    expect(
      msg(SeanimeInstallErrorKind.fileTooLarge),
      'That file is too large.',
    );
    expect(
      msg(SeanimeInstallErrorKind.httpStatus, status: 503),
      'The host answered HTTP 503.',
    );
    expect(msg(SeanimeInstallErrorKind.requestFailed), 'The request failed.');
    expect(
      msg(SeanimeInstallErrorKind.tooManyRedirects),
      'Too many redirects.',
    );
    // Format kinds keep their exact wording too (test lama
    // substring does-not-match utuh).
    expect(
      const SeanimeFormatException(
        SeanimeFormatErrorKind.manifestTypeMismatch,
      ).message,
      contains('does not match'),
    );
    expect(
      const SeanimeFormatException(
        SeanimeFormatErrorKind.unsupportedType,
        detail: 'plugin',
      ).message,
      'Unsupported Seanime extension type: plugin. '
      'Only online-stream and manga providers are supported.',
    );
  });

  test('shosetsu kind messages keep exact pre-slice English', () {
    String msg(
      ShosetsuInstallErrorKind kind, {
      int? status,
      String? detail,
    }) => ShosetsuInstallException(
      kind,
      status: status,
      detail: detail,
    ).message;
    expect(
      msg(ShosetsuInstallErrorKind.invalidUrl),
      'Enter a public https Shosetsu repository URL.',
    );
    expect(
      msg(ShosetsuInstallErrorKind.noUsableExtensions),
      'That repository lists no usable Shosetsu extensions.',
    );
    expect(
      msg(ShosetsuInstallErrorKind.refreshKeptInstalled),
      'That repository could not be refreshed; '
      'the installed copy was kept.',
    );
    expect(
      msg(ShosetsuInstallErrorKind.repositoryRemoved),
      'This repository was removed.',
    );
    expect(
      msg(ShosetsuInstallErrorKind.extensionNoLongerInRepository),
      'This extension is no longer in the repository.',
    );
    expect(
      msg(ShosetsuInstallErrorKind.libraryVersionUnsupported, detail: '2.0'),
      'This extension needs Shosetsu library 2.0; '
      'this host supports 1.1.0.',
    );
    expect(
      msg(ShosetsuInstallErrorKind.flaggedSourcesToggleOff),
      'This extension is flagged 18+ and the 18+ sources toggle is off.',
    );
    expect(
      msg(ShosetsuInstallErrorKind.extensionHashMismatch),
      'The downloaded extension does not match its declared hash.',
    );
    expect(
      msg(ShosetsuInstallErrorKind.libraryHashMismatch),
      'The downloaded library does not match its declared hash.',
    );
    expect(
      msg(ShosetsuInstallErrorKind.noUsableDownloadUrl),
      'This extension has no usable download URL.',
    );
    expect(
      msg(ShosetsuInstallErrorKind.noShosetsuHeader),
      'This extension has no Shosetsu header.',
    );
    expect(
      msg(ShosetsuInstallErrorKind.headerIncomplete),
      'The extension header does not declare its id, '
      'version and library version.',
    );
    expect(
      msg(ShosetsuInstallErrorKind.headerIdMismatch),
      'The extension header id does not match the index.',
    );
    expect(
      msg(ShosetsuInstallErrorKind.headerVersionMismatch),
      'The extension header version does not match the index.',
    );
    expect(
      msg(ShosetsuInstallErrorKind.headerLibraryVersionMismatch),
      'The extension header library version does not match the index.',
    );
    expect(
      msg(ShosetsuInstallErrorKind.missingExtensionLibrary, detail: 'dkjson'),
      'MissingExtensionLibrary: dkjson',
    );
    expect(
      msg(ShosetsuInstallErrorKind.notIndex),
      'That URL did not return a Shosetsu repository index.',
    );
    expect(
      msg(ShosetsuInstallErrorKind.onlyPublicHttps),
      'Only public https URLs can be added.',
    );
    expect(
      msg(ShosetsuInstallErrorKind.rateLimited),
      'The host is rate-limiting requests. Try again later.',
    );
    expect(msg(ShosetsuInstallErrorKind.timedOut), 'The request timed out.');
    expect(
      msg(ShosetsuInstallErrorKind.fileTooLarge),
      'That file is too large.',
    );
    expect(
      msg(ShosetsuInstallErrorKind.httpStatus, status: 404),
      'The host answered HTTP 404.',
    );
    expect(
      msg(ShosetsuInstallErrorKind.requestFailed),
      'The request failed.',
    );
    expect(
      msg(ShosetsuInstallErrorKind.tooManyRedirects),
      'Too many redirects.',
    );
  });

  test('httpStatus/filtered without payload is a contract violation', () {
    expect(
      () => SeanimeInstallException(SeanimeInstallErrorKind.httpStatus),
      throwsAssertionError,
    );
    expect(
      () => SeanimeInstallException(
        SeanimeInstallErrorKind.noSupportedExtensionsFiltered,
      ),
      throwsAssertionError,
    );
    expect(
      () => ShosetsuInstallException(ShosetsuInstallErrorKind.httpStatus),
      throwsAssertionError,
    );
  });

  test('all 51 install keys resolve in every shipped locale', () async {
    List<String> seanimeKeys(AppLocalizations l) => [
      l.seanimeInstallInvalidUrl,
      l.seanimeInstallNotMarketplace,
      l.seanimeInstallNoSupportedFiltered(3),
      l.seanimeInstallNoSupported,
      l.seanimeInstallNotManifest,
      l.seanimeInstallManifestRefreshKept,
      l.seanimeInstallMarketplaceRefreshKept,
      l.seanimeInstallRepositoryRemoved,
      l.seanimeInstallExtensionGone,
      l.seanimeInstallUnsupportedLanguage('rust'),
      l.seanimeInstallFlaggedToggleOff,
      l.seanimeInstallManifestNotJson,
      l.seanimeInstallCodeTooLarge,
      l.seanimeInstallUnsupportedType('plugin'),
      l.seanimeInstallUnsupportedTypeUnknown,
      l.seanimeInstallManifestTypeMismatch,
      l.seanimeInstallManifestNoId,
      l.seanimeInstallManifestIdMismatch,
      l.seanimeInstallManifestNoCode,
      l.seanimeInstallCodeUrlNotPublicHttps,
      l.seanimeInstallOnlyPublicHttps,
      l.seanimeInstallRateLimited,
      l.seanimeInstallTimedOut,
      l.seanimeInstallFileTooLarge,
      l.seanimeInstallHttpStatus(503),
      l.seanimeInstallRequestFailed,
      l.seanimeInstallTooManyRedirects,
    ];
    List<String> shosetsuKeys(AppLocalizations l) => [
      l.shosetsuInstallInvalidUrl,
      l.shosetsuInstallNoUsable,
      l.shosetsuInstallRefreshKept,
      l.shosetsuInstallRepositoryRemoved,
      l.shosetsuInstallExtensionGone,
      l.shosetsuInstallLibraryVersionUnsupported('2.0', '1.1.0'),
      l.shosetsuInstallFlaggedToggleOff,
      l.shosetsuInstallExtensionHashMismatch,
      l.shosetsuInstallLibraryHashMismatch,
      l.shosetsuInstallNoUsableDownloadUrl,
      l.shosetsuInstallNoHeader,
      l.shosetsuInstallHeaderIncomplete,
      l.shosetsuInstallHeaderIdMismatch,
      l.shosetsuInstallHeaderVersionMismatch,
      l.shosetsuInstallHeaderLibraryVersionMismatch,
      l.shosetsuInstallMissingLibrary('dkjson'),
      l.shosetsuInstallNotIndex,
      l.shosetsuInstallOnlyPublicHttps,
      l.shosetsuInstallRateLimited,
      l.shosetsuInstallTimedOut,
      l.shosetsuInstallFileTooLarge,
      l.shosetsuInstallHttpStatus(404),
      l.shosetsuInstallRequestFailed,
      l.shosetsuInstallTooManyRedirects,
    ];
    expect(SeanimeInstallErrorKind.values, hasLength(27));
    expect(ShosetsuInstallErrorKind.values, hasLength(24));
    expect(AppLocalizations.supportedLocales, hasLength(12));
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = await AppLocalizations.delegate.load(locale);
      for (final value in [...seanimeKeys(l10n), ...shosetsuKeys(l10n)]) {
        expect(value.trim(), isNotEmpty, reason: '$locale: $value');
      }
      expect(seanimeKeys(l10n)[2], contains('3'), reason: '$locale count');
      expect(seanimeKeys(l10n)[9], contains('rust'), reason: '$locale lang');
      expect(seanimeKeys(l10n)[24], contains('503'), reason: '$locale http');
      expect(shosetsuKeys(l10n)[5], contains('2.0'), reason: '$locale lib');
      expect(shosetsuKeys(l10n)[5], contains('1.1.0'), reason: '$locale sup');
      expect(shosetsuKeys(l10n)[21], contains('404'), reason: '$locale http');
    }
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    final id = await AppLocalizations.delegate.load(const Locale('id'));
    for (final kind in SeanimeInstallErrorKind.values) {
      expect(
        seanimeKeys(en),
        contains(
          SeanimeInstallException(
            kind,
            status: 503,
            count: 3,
            detail: kind == SeanimeInstallErrorKind.unsupportedLanguage
                ? 'rust'
                : 'plugin',
          ).message,
        ),
        reason: kind.name,
      );
    }
    for (final kind in ShosetsuInstallErrorKind.values) {
      expect(
        shosetsuKeys(en),
        contains(
          ShosetsuInstallException(
            kind,
            status: 404,
            detail:
                kind == ShosetsuInstallErrorKind.libraryVersionUnsupported
                ? '2.0'
                : 'dkjson',
          ).message,
        ),
        reason: kind.name,
      );
    }
    expect(
      id.seanimeInstallInvalidUrl,
      'Masukkan URL marketplace atau manifes https publik.',
    );
    expect(id.seanimeInstallNoSupportedFiltered(2), contains('2 tersaring'));
    expect(
      id.shosetsuInstallInvalidUrl,
      'Masukkan URL repositori Shosetsu https publik.',
    );
    expect(id.shosetsuInstallHttpStatus(404), 'Host menjawab HTTP 404.');
  });
}
