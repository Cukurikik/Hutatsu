import '../environment.dart';

/// Encodes TV pairing links and parses incoming pair URLs from either the
/// Hutatsu website (`https://hutatsu.vercel.app/pair/…`) or the
/// `hutatsu://pair` deeplink.
class PairLink {
  const PairLink({
    this.code,
    this.nonce,
    this.trackers = false,
    this.authority = 'cloud',
  });

  final String authority;

  final String? code;
  final String? nonce;

  /// When true this is the trackers-only QR (Flow B), not account sign-in.
  final bool trackers;

  /// HTTPS pair URL for web/share links (browser → optional app handoff).
  static String qrData({
    required String code,
    String? nonce,
    bool trackers = false,
    String? authority,
  }) {
    return Uri.parse(Environment.sitePairUrl)
        .replace(
          queryParameters: _query(
            code: code,
            nonce: nonce,
            trackers: trackers,
            authority: authority,
          ),
        )
        .toString();
  }

  /// Custom-scheme deeplink for TV "have the app" QRs and Android intent-filters.
  /// Handled by [OpenLinkService].
  static String deepLink({
    required String code,
    String? nonce,
    bool trackers = false,
    String? authority,
  }) {
    return Uri(
      scheme: Environment.openLinkScheme,
      host: Environment.pairLinkHost,
      queryParameters: _query(
        code: code,
        nonce: nonce,
        trackers: trackers,
        authority: authority,
      ),
    ).toString();
  }

  static Map<String, String> _query({
    required String code,
    String? nonce,
    bool trackers = false,
    String? authority,
  }) => {
    'code': code,
    if (nonce != null && nonce.isNotEmpty) 'nonce': nonce,
    if (trackers) 'trackers': '1',
  };

  static String trackerWebLink({
    required String code,
    required String nonce,
    required String tracker,
    String? authority,
  }) => Uri.parse('${Environment.siteBaseUrl}/tv-connect/')
      .replace(
        queryParameters: {
          ..._query(code: code, nonce: nonce, authority: authority),
          'tracker': tracker,
        },
      )
      .toString();

  /// Accepts `hutatsu://pair?…` and the configured [Environment.sitePairUrl].
  static PairLink? parse(Uri uri) {
    if (!_isPairUri(uri)) return null;
    // A forged link must not smuggle ambiguity: userinfo/port are
    // never emitted by qrData/deepLink, and a duplicated pairing
    // parameter would let queryParameters silently pick the last
    // code/nonce/trackers value.
    if (uri.userInfo.isNotEmpty || uri.hasPort) return null;
    for (final key in const ['auth', 'code', 'nonce', 'trackers']) {
      if ((uri.queryParametersAll[key]?.length ?? 0) > 1) return null;
    }
    final q = uri.queryParameters;
    final authority = q['auth'] ?? 'cloud';
    // Only the cloud authority exists; a link naming the removed
    // previous-backend authority is refused, never silently mapped.
    if (authority != 'cloud') return null;
    return PairLink(
      code: q['code'],
      nonce: q['nonce'],
      trackers: q['trackers'] == '1',
      authority: authority,
    );
  }

  static bool _isPairUri(Uri uri) {
    if (uri.scheme == Environment.openLinkScheme &&
        uri.host == Environment.pairLinkHost) {
      return true;
    }
    final site = Uri.parse(Environment.sitePairUrl);
    if ((uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host == site.host) {
      final path = uri.path.replaceAll(RegExp(r'/+$'), '');
      final sitePath = site.path.replaceAll(RegExp(r'/+$'), '');
      return path == sitePath;
    }
    return false;
  }
}
