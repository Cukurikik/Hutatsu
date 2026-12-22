import 'package:hutatsu/core/types/id_url_types.dart';

/// One definition for Aniyomi source base URLs (siklus68 RB2).
///
/// Empty/missing is legitimate for non-HTTP or user-configured sources
/// (Jellyfin-like), so entries are kept and labelled, never filtered.
/// Anything that is not an absolute http/https URL with a host
/// (whitespace, junk, other schemes, host-less) normalises to empty so
/// it can never flow into Referer/provider info/WebUrl fallbacks.
/// Siklus71 RB2: whitespace/control/backslash anywhere after the
/// trim, userinfo (would leak into Referer), and ports outside
/// 1-65535 also normalise to empty — Uri.tryParse alone retains
/// all three verbatim (review silang69 RB3 probe).
/// Siklus72 RB2: a fragment or query is not a base (it breaks
/// base+path joins and leaks into Referer), and an empty host
/// label (leading/double dot) is structurally host-less, so both
/// normalise to empty. Underscore/hyphen-edge/trailing-dot hosts
/// are deliberately kept usable (content-first: DNS/browsers may
/// resolve them, no injection risk) — pinned by siklus72 tests.
BaseUrl normalizeAniyomiBaseUrl(String? raw) {
  final trimmed = raw?.trim() ?? '';
  if (trimmed.isEmpty || _hasBadUrlChars(trimmed)) {
    return const BaseUrl('');
  }
  final uri = Uri.tryParse(trimmed);
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasFragment ||
      uri.hasQuery ||
      (uri.hasPort && (uri.port < 1 || uri.port > 65535))) {
    return const BaseUrl('');
  }
  // Empty host label (leading/double dot) is host-less; a single
  // trailing dot stays valid (pinned siklus71).
  if (!_hostLabelsUsable(uri.host)) {
    return const BaseUrl('');
  }
  return BaseUrl(trimmed);
}

/// Whitespace/control/backslash anywhere in a URL string
/// (siklus71): Uri.tryParse retains all three verbatim.
bool _hasBadUrlChars(String s) {
  for (final unit in s.codeUnits) {
    if (unit <= 0x20 ||
        (unit >= 0x7f && unit <= 0x9f) ||
        unit == 0x5c ||
        unit == 0xa0 ||
        unit == 0x1680 ||
        (unit >= 0x2000 && unit <= 0x200d) ||
        unit == 0x2028 ||
        unit == 0x2029 ||
        unit == 0x202f ||
        unit == 0x205f ||
        unit == 0x3000 ||
        unit == 0xfeff) {
      return true;
    }
  }
  return false;
}

bool _hostLabelsUsable(String host) {
  final labels = host.split('.');
  if (labels.length > 1 && labels.last.isEmpty) labels.removeLast();
  return labels.every((label) => label.isNotEmpty);
}

/// Siklus74 RB2: the native CLOUDFLARE error message carries
/// cf.url from extension/native code, so it is not a trusted
/// solve target verbatim. A challenge page may legitimately
/// carry path+query (unlike a base), but other schemes
/// (javascript/file/data/intent), userinfo, fragment,
/// whitespace/control/backslash, empty host labels and
/// out-of-range ports fail closed to the guarded baseUrl
/// fallback so the visible solve still opens the source.
WebUrl normalizeCloudflareSolveUrl(String? raw, String fallbackBase) {
  final fallback =
      aniyomiBaseUrlUsable(fallbackBase) ? fallbackBase.trim() : '';
  final trimmed = raw?.trim() ?? '';
  if (trimmed.isEmpty || _hasBadUrlChars(trimmed)) {
    return WebUrl(fallback);
  }
  final uri = Uri.tryParse(trimmed);
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasFragment ||
      (uri.hasPort && (uri.port < 1 || uri.port > 65535)) ||
      !_hostLabelsUsable(uri.host)) {
    return WebUrl(fallback);
  }
  // Siklus78: canonical form, never the trimmed verbatim — Uri already
  // lowercases scheme/host, drops a default port and resolves
  // dot-segments; a single trailing-dot host is dropped here so the
  // solve URL and every latch key meet on one host spelling.
  var host = uri.host;
  if (host.endsWith('.')) host = host.substring(0, host.length - 1);
  return WebUrl(Uri(
    scheme: uri.scheme,
    host: host,
    port: uri.hasPort ? uri.port : null,
    path: uri.path,
    query: uri.hasQuery ? uri.query : null,
  ).normalizePath().toString());
}

/// True only for an absolute http/https URL with a host.
bool aniyomiBaseUrlUsable(String? raw) =>
    normalizeAniyomiBaseUrl(raw).isNotEmpty &&
    normalizeAniyomiBaseUrl(raw) == raw?.trim();

/// A single source entry as returned by the native `listSources` bridge call.
///
/// Field names match the JSON keys emitted by `AniyomiBridge.sourcesJson()`:
/// `id`, `name`, `lang`, `nsfw`, `pkg`, `baseUrl`, `headers`, `version`,
/// `versionCode`.
class AniyomiSourceInfo {
  const AniyomiSourceInfo({
    required this.id,
    required this.name,
    required this.lang,
    required this.baseUrl,
    required this.pkg,
    required this.nsfw,
    this.headers = const {},
    this.version = '',
    this.versionCode = 0,
  }) : assert(versionCode >= 0, 'versionCode is 0 when unknown, never negative');

  /// Numeric source id matching `AnimeSource.id` on the native side.
  final EntityNumericId id;
  final String name;
  final String lang;

  /// The source's base URL; empty string for non-HTTP sources.
  final BaseUrl baseUrl;

  /// False for non-HTTP/user-configured sources: kept, labelled
  /// not-usable-by-default, never used as Referer/fallback URL.
  bool get hasUsableBaseUrl => aniyomiBaseUrlUsable(baseUrl);

  /// Package name of the owning extension APK.
  final String pkg;

  /// Extension versionName from the APK manifest (e.g. "1.4.21"). Display only.
  final String version;

  /// Extension versionCode from the APK manifest. Update comparisons use this.
  final int versionCode;

  /// Whether the extension is flagged as not-safe-for-work.
  final bool nsfw;

  /// Default HTTP headers for this source (e.g. Referer, User-Agent).
  ///
  /// Required by some image hosts to serve thumbnails without 403 errors.
  /// Empty map for non-HTTP sources or sources that don't set custom headers.
  final Map<String, String> headers;

  /// Deserialises one element of the JSON array produced by the native bridge.
  factory AniyomiSourceInfo.fromJson(Map<String, dynamic> json) {
    // Pattern matching splits each field into a present value versus
    // the missing/null lookup result, which keeps the old fallback.
    // A wrong-typed value still goes through the original cast, so
    // it throws the same TypeError as the pre-pattern parser instead
    // of silently falling back. A whole-map pattern cannot be used
    // here: a missing key makes a map pattern not match at all,
    // while the bridge legitimately omits optional keys.
    return AniyomiSourceInfo(
      id: EntityNumericId(switch (json['id']) {
        num value => value.toInt(),
        final other => (other as num).toInt(),
      }),
      name: switch (json['name']) {
        String value => value,
        null => '',
        final other => (other as String?) ?? '',
      },
      lang: switch (json['lang']) {
        String value => value,
        null => '',
        final other => (other as String?) ?? '',
      },
      baseUrl: normalizeAniyomiBaseUrl(switch (json['baseUrl']) {
        String value => value,
        null => '',
        final other => (other as String?) ?? '',
      }),
      pkg: switch (json['pkg']) {
        String value => value,
        null => '',
        final other => (other as String?) ?? '',
      },
      version: switch (json['version']) {
        String value => value,
        null => '',
        final other => (other as String?) ?? '',
      },
      versionCode: switch (json['versionCode']) {
        num value => value.toInt(),
        null => 0,
        final other => (other as num?)?.toInt() ?? 0,
      },
      // Native side serialises a Kotlin Boolean to JSON true/false.
      nsfw: switch (json['nsfw']) {
        bool value => value,
        null => false,
        final other => (other as bool?) ?? false,
      },
      // Native side serialises source-level OkHttp headers as a JSON object.
      headers: switch (json['headers']) {
        Map<dynamic, dynamic> value =>
          value.map((k, v) => MapEntry(k.toString(), v.toString())),
        null => const <String, String>{},
        final other => (other as Map?)?.map(
              (k, v) => MapEntry(k.toString(), v.toString()),
            ) ??
            const <String, String>{},
      },
    );
  }
}
