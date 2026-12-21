import 'package:crypto/crypto.dart';

/// Why an addon install/configure/load step was refused.
/// The screen localizes by kind (siklus38, pola Nuvio
/// siklus35/Hayase36/Seanime+Shosetsu37); message keeps the
/// exact English wording for logs and tests. No kind
/// carries a URL, token or path (the configured URL can
/// carry a debrid key or token).
enum StremioInstallErrorKind {
  invalidUrl,
  urlScheme,
  alreadyInstalled,
  catalogueUnavailable,
  manifestIdentityChanged,
  manifestRefreshFailed,
  addonNotInstalled,
  addonUrlUnavailable,
  secureStorageUnavailable,
  addonNoLongerAvailable,
  catalogueNoLongerAvailable,
  genreNoLongerAvailable,
  addonChangedWhileLoading,
  titleUnavailable,
  configurationSwitchFailed,
  configurationChangedRetry,
  invalidConfiguration,
  configurationSaveFailed,
  requestFailed,
}

/// A user-facing addon install/configure refusal. The message never
/// contains the configured URL (it can carry a debrid key or token).
class StremioInstallException implements Exception {
  const StremioInstallException(this.kind);

  final StremioInstallErrorKind kind;

  String get message => switch (kind) {
    StremioInstallErrorKind.invalidUrl => 'invalid addon URL',
    StremioInstallErrorKind.urlScheme =>
      'addon URL must start with http:// or https://',
    StremioInstallErrorKind.alreadyInstalled =>
      'addon is already installed',
    StremioInstallErrorKind.catalogueUnavailable =>
      'catalogue is unavailable',
    StremioInstallErrorKind.manifestIdentityChanged =>
      'This addon now reports a different identity. '
          'Reconfigure or remove it in Sources.',
    StremioInstallErrorKind.manifestRefreshFailed =>
      'This addon manifest could not be refreshed.',
    StremioInstallErrorKind.addonNotInstalled =>
      'addon is not installed',
    StremioInstallErrorKind.addonUrlUnavailable =>
      'addon URL is unavailable',
    StremioInstallErrorKind.secureStorageUnavailable =>
      'secure storage is unavailable',
    StremioInstallErrorKind.addonNoLongerAvailable =>
      'Addon is no longer available',
    StremioInstallErrorKind.catalogueNoLongerAvailable =>
      'Catalogue is no longer available',
    StremioInstallErrorKind.genreNoLongerAvailable =>
      'Genre is no longer available',
    StremioInstallErrorKind.addonChangedWhileLoading =>
      'Addon changed while loading',
    StremioInstallErrorKind.titleUnavailable =>
      'title is unavailable',
    StremioInstallErrorKind.configurationSwitchFailed =>
      'could not switch addon configuration',
    StremioInstallErrorKind.configurationChangedRetry =>
      'addon configuration changed; retry',
    StremioInstallErrorKind.invalidConfiguration =>
      'invalid addon configuration',
    StremioInstallErrorKind.configurationSaveFailed =>
      'could not save addon configuration',
    StremioInstallErrorKind.requestFailed => 'Addon request failed',
  };

  @override
  String toString() => 'Stremio: $message';
}

/// Normalises a pasted addon URL to its base URL, exactly as the manual
/// install path always has (ronde 47 extracted this verbatim from
/// `StremioManager` so the suggestion tile and the add path share one
/// normalisation instead of growing a rival one):
///
/// * surrounding whitespace is trimmed and `stremio://` becomes
///   `https://`;
/// * a host is required and the scheme must be https (http only when
///   [allowHttp], which production enables for plain-http home-server
///   addons);
/// * empty path segments are dropped (trailing slash and `//` collapse)
///   and a trailing `manifest.json` segment is removed;
/// * the fragment is dropped, while the query (which can carry a
///   configuration token), user info, a non-default port, and path
///   capitalisation are preserved as given. Scheme/host capitalisation
///   and an explicit default port are normalised by [Uri] itself.
Uri normalizeStremioAddonUrl(String raw, {required bool allowHttp}) {
  final text = raw.trim();
  final parsed = Uri.tryParse(
    text.startsWith('stremio://')
        ? 'https://${text.substring('stremio://'.length)}'
        : text,
  );
  if (parsed == null || !parsed.hasAuthority || parsed.host.isEmpty) {
    throw const StremioInstallException(
      StremioInstallErrorKind.invalidUrl,
    );
  }
  if (parsed.scheme != 'https' && !(allowHttp && parsed.scheme == 'http')) {
    throw const StremioInstallException(
      StremioInstallErrorKind.urlScheme,
    );
  }
  final segments = parsed.pathSegments.where((s) => s.isNotEmpty).toList();
  if (segments.isNotEmpty && segments.last == 'manifest.json') {
    segments.removeLast();
  }
  final clean = parsed.hasFragment
      ? Uri.parse(parsed.toString().split('#').first)
      : parsed;
  return clean.replace(pathSegments: segments);
}

/// The public digest of a normalised base URL. This formula is frozen:
/// stored installations and backup/sync payloads validate
/// `urlDigest == digest(normalize(url))`, so it must never change.
String stremioAddonUrlDigest(Uri base) =>
    sha256.convert(base.toString().codeUnits).toString();

/// Every digest spelling of the same addon as [base] (already
/// normalised): the digest as given plus the digest with the scheme
/// swapped http<->https.
///
/// Production allows plain-http addons, so the same addon pasted once
/// as `http://host/addon` and once as `https://host/addon/manifest.json`
/// used to install twice — and a suggestion tile comparing only the
/// https digest would offer Add for an addon already installed over
/// http. Comparing against this set in the tile AND in
/// install/configure closes that without migrating any stored digest:
/// the stored spelling stays whatever was pasted first.
///
/// Nothing else is equivalent: a different host (including `www.` vs
/// bare), a configuration path segment, path capitalisation, a query
/// token, or a non-default port is a different addon/configuration and
/// keeps its own digest. An explicit default port needs no special
/// case — [Uri] already drops it, including after the scheme swap.
Set<String> stremioAddonUrlDigests(Uri base) {
  final swapped = base.replace(
    scheme: base.scheme == 'https' ? 'http' : 'https',
  );
  return {stremioAddonUrlDigest(base), stremioAddonUrlDigest(swapped)};
}
