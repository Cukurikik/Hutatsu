/// Deep links the iOS App Intents (Siri / Shortcuts) and Spotlight
/// hand back to the app (ronde 73): `hutatsu://continue` and
/// `hutatsu://search?q=…`.
///
/// These links cross a trust boundary — any app or web page can ask
/// iOS to open a `hutatsu://` URL — so parsing is an allowlist, not
/// a router: only the two hosts below exist, only `q` is read, the
/// query is length-capped and stripped of control characters, and
/// nothing in the link can name a source, a URL, or a screen other
/// than Search / the continue-watching entry the app itself picks
/// from local history. Spotlight items reuse the older
/// `hutatsu://open?…` share link (see ShareLink), which is gated
/// separately at open time.
sealed class AppIntentLink {
  const AppIntentLink();
}

/// "Continue watching": the app resolves the most recent unfinished
/// history entry itself and plays it directly once its
/// classification is proven (Detail is the fallback); the link
/// carries no title identity at all, so a forged link can at most
/// resume what the user was watching, under the live profile gate.
final class ContinueIntentLink extends AppIntentLink {
  const ContinueIntentLink();
}

/// "Search titles", optionally prefilled with a sanitized query.
final class SearchIntentLink extends AppIntentLink {
  const SearchIntentLink(this.query);

  /// Sanitized query, or null for a bare search screen.
  final String? query;
}

abstract final class AppIntentLinks {
  static const String scheme = 'hutatsu';
  static const String continueHost = 'continue';
  static const String searchHost = 'search';

  /// Longest query a link may prefill; Siri dictation of a title is
  /// far shorter, and an unbounded query is a log/UI flooding vector.
  static const int maxQueryLength = 100;

  static Uri continueUri() => Uri(scheme: scheme, host: continueHost);

  static Uri searchUri([String? query]) {
    final clean = sanitizeQuery(query);
    return Uri(
      scheme: scheme,
      host: searchHost,
      queryParameters: clean == null ? null : {'q': clean},
    );
  }

  /// Parses [uri] as an intent link, or null when it is not one.
  /// The legacy pre-rebrand scheme is deliberately NOT accepted here:
  /// these hosts never existed under it, and accepting it would only
  /// widen the forged-link surface.
  static AppIntentLink? parse(Uri uri) {
    if (uri.scheme != scheme) return null;
    // No userinfo/port/path smuggling: the hosts are bare.
    if (uri.userInfo.isNotEmpty || uri.hasPort) return null;
    if (uri.path.isNotEmpty && uri.path != '/') return null;
    switch (uri.host) {
      case continueHost:
        return const ContinueIntentLink();
      case searchHost:
        return SearchIntentLink(sanitizeQuery(uri.queryParameters['q']));
      default:
        return null;
    }
  }

  /// Trims, strips control characters (including newlines a forged
  /// link could use to fake log lines or multi-line UI), collapses
  /// runs of whitespace, and caps the length. Empty becomes null.
  static String? sanitizeQuery(String? raw) {
    if (raw == null) return null;
    final cleaned = raw
        .replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.isEmpty) return null;
    return cleaned.length <= maxQueryLength
        ? cleaned
        : cleaned.substring(0, maxQueryLength).trimRight();
  }
}
