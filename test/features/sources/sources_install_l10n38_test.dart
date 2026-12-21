import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/stremio/stremio_addon_url.dart';
import 'package:hutatsu/l10n/l10n.dart';

// Siklus38 jarum papan laporan37/review37 RB6->RB1: Stremio
// manager terakhir wilayah RB1 masih snack error.message
// Inggris, tersebar 4 file inti. Slice ini tuntas pola
// kind+l10n Nuvio siklus35/Hayase36/Seanime+Shosetsu37.
// Message Inggris persis wording lama; Echo tetap RB5.
void main() {
  test('screen localizes by kind, never snacks error.message', () {
    final screen = File(
      'lib/features/sources/stremio_sources_screen.dart',
    ).readAsStringSync();
    expect(screen, isNot(contains('return error.message')));
    for (final kind in StremioInstallErrorKind.values) {
      expect(screen, contains('StremioInstallErrorKind.${kind.name}'));
    }
    for (final path in [
      'lib/core/stremio/stremio_addon_url.dart',
      'lib/core/stremio/stremio_manager.dart',
      'lib/core/stremio/stremio_configuration.dart',
      'lib/core/stremio/stremio_provider.dart',
    ]) {
      final source = File(path).readAsStringSync();
      expect(
        source,
        isNot(contains("StremioInstallException('")),
        reason: path,
      );
      expect(
        source,
        isNot(contains('StremioInstallException(e.message)')),
        reason: path,
      );
    }
  });

  test('kind messages keep exact pre-slice English', () {
    String msg(StremioInstallErrorKind kind) =>
        StremioInstallException(kind).message;
    expect(msg(StremioInstallErrorKind.invalidUrl), 'invalid addon URL');
    expect(
      msg(StremioInstallErrorKind.urlScheme),
      'addon URL must start with http:// or https://',
    );
    expect(
      msg(StremioInstallErrorKind.alreadyInstalled),
      'addon is already installed',
    );
    expect(
      msg(StremioInstallErrorKind.catalogueUnavailable),
      'catalogue is unavailable',
    );
    expect(
      msg(StremioInstallErrorKind.manifestIdentityChanged),
      'This addon now reports a different identity. '
      'Reconfigure or remove it in Sources.',
    );
    expect(
      msg(StremioInstallErrorKind.manifestRefreshFailed),
      'This addon manifest could not be refreshed.',
    );
    expect(
      msg(StremioInstallErrorKind.addonNotInstalled),
      'addon is not installed',
    );
    expect(
      msg(StremioInstallErrorKind.addonUrlUnavailable),
      'addon URL is unavailable',
    );
    expect(
      msg(StremioInstallErrorKind.secureStorageUnavailable),
      'secure storage is unavailable',
    );
    expect(
      msg(StremioInstallErrorKind.addonNoLongerAvailable),
      'Addon is no longer available',
    );
    expect(
      msg(StremioInstallErrorKind.catalogueNoLongerAvailable),
      'Catalogue is no longer available',
    );
    expect(
      msg(StremioInstallErrorKind.genreNoLongerAvailable),
      'Genre is no longer available',
    );
    expect(
      msg(StremioInstallErrorKind.addonChangedWhileLoading),
      'Addon changed while loading',
    );
    expect(
      msg(StremioInstallErrorKind.titleUnavailable),
      'title is unavailable',
    );
    expect(
      msg(StremioInstallErrorKind.configurationSwitchFailed),
      'could not switch addon configuration',
    );
    expect(
      msg(StremioInstallErrorKind.configurationChangedRetry),
      'addon configuration changed; retry',
    );
    expect(
      msg(StremioInstallErrorKind.invalidConfiguration),
      'invalid addon configuration',
    );
    expect(
      msg(StremioInstallErrorKind.configurationSaveFailed),
      'could not save addon configuration',
    );
    expect(
      msg(StremioInstallErrorKind.requestFailed),
      'Addon request failed',
    );
    expect(StremioInstallErrorKind.values, hasLength(19));
    // No kind message may carry a URL or token-shaped detail.
    for (final kind in StremioInstallErrorKind.values) {
      expect(msg(kind), isNot(contains('://example')), reason: kind.name);
      expect(
        const StremioInstallException(
          StremioInstallErrorKind.invalidUrl,
        ).toString(),
        'Stremio: invalid addon URL',
      );
    }
  });

  test('19 keys resolve non-empty in all 12 locales, en = old wording',
      () async {
    List<String> keys(AppLocalizations l) => [
      l.stremioInstallInvalidUrl,
      l.stremioInstallUrlScheme,
      l.stremioInstallAlreadyInstalled,
      l.stremioInstallCatalogueUnavailable,
      l.stremioInstallManifestIdentityChanged,
      l.stremioInstallManifestRefreshFailed,
      l.stremioInstallAddonNotInstalled,
      l.stremioInstallAddonUrlUnavailable,
      l.stremioInstallSecureStorageUnavailable,
      l.stremioInstallAddonNoLongerAvailable,
      l.stremioInstallCatalogueNoLongerAvailable,
      l.stremioInstallGenreNoLongerAvailable,
      l.stremioInstallAddonChangedWhileLoading,
      l.stremioInstallTitleUnavailable,
      l.stremioInstallConfigurationSwitchFailed,
      l.stremioInstallConfigurationChangedRetry,
      l.stremioInstallInvalidConfiguration,
      l.stremioInstallConfigurationSaveFailed,
      l.stremioInstallRequestFailed,
    ];
    expect(AppLocalizations.supportedLocales, hasLength(12));
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = await AppLocalizations.delegate.load(locale);
      expect(keys(l10n), hasLength(19));
      for (final value in keys(l10n)) {
        expect(value.trim(), isNotEmpty, reason: '$locale: $value');
      }
    }
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    final id = await AppLocalizations.delegate.load(const Locale('id'));
    for (final kind in StremioInstallErrorKind.values) {
      expect(
        keys(en),
        contains(StremioInstallException(kind).message),
        reason: kind.name,
      );
    }
    expect(id.stremioInstallInvalidUrl, 'URL addon tidak valid');
    expect(id.stremioInstallAlreadyInstalled, 'addon sudah terpasang');
    expect(id.stremioInstallRequestFailed, 'Permintaan addon gagal');
  });
}
