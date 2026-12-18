import 'package:hutatsu/core/environment.dart';

/// The only Images transform variants that exist (Cloudflare C6).
/// Two fixed widths keep unique transforms far under the 5,000/month
/// free tier; arbitrary widths are deliberately impossible.
enum PublicAssetVariant {
  w320(320),
  w640(640);

  const PublicAssetVariant(this.width);

  final int width;

  String get queryValue => 'w$width';
}

/// Resolves URLs for Hutatsu's own public assets (OG/landing images,
/// extension icons + index, release.json mirror, placeholder covers)
/// served by the `hutatsu-assets` Worker over R2
/// (cloudflare/r2-assets/).
///
/// Hard boundaries: avatars and user data stay in Supabase and can
/// never resolve through here — the key allowlist below mirrors the
/// Worker's, so `avatar/...` or any user-bound prefix is refused.
/// External covers are not mirrored; callers keep using the original
/// external URL for those.
///
/// The base URL defaults to the live Worker (see Environment); an
/// empty base URL disables the seam — every lookup returns null /
/// an empty chain and callers keep their current behaviour.
class PublicAssetResolver {
  const PublicAssetResolver({
    this.baseUrl = Environment.publicAssetsBaseUrl,
  });

  /// The Worker's workers.dev URL today; a custom domain later.
  /// Empty disables the seam.
  final String baseUrl;

  static const List<String> _prefixes = [
    'og/',
    'icons/',
    'ext-index/',
    'release/',
    'placeholder/',
  ];
  static const Set<String> _imageExtensions = {
    'png',
    'jpg',
    'jpeg',
    'webp',
    'avif',
    'gif',
    'svg',
    'ico',
  };
  static const Set<String> _jsonPrefixes = {'ext-index/', 'release/'};
  static const Set<String> _transformable = {
    'png',
    'jpg',
    'jpeg',
    'webp',
    'avif',
  };
  static final RegExp _keyCharset = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._/-]*$');

  bool get isConfigured => _base != null;

  Uri? get _base {
    if (baseUrl.isEmpty) return null;
    final uri = Uri.tryParse(baseUrl);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      return null;
    }
    return uri;
  }

  /// Mirrors the Worker's key validation: allowlisted prefix and
  /// extension, JSON only under the machine-readable prefixes, no
  /// %-encoding, backslash, `//`, or dot segments.
  static bool isValidKey(String key) {
    if (key.isEmpty || key.length > 512) return false;
    if (key.contains('\\') || key.contains('%')) return false;
    if (!_keyCharset.hasMatch(key)) return false;
    if (key.endsWith('/') || key.contains('//')) return false;
    for (final segment in key.split('/')) {
      if (segment.startsWith('.')) return false;
    }
    String? prefix;
    for (final candidate in _prefixes) {
      if (key.startsWith(candidate)) {
        prefix = candidate;
        break;
      }
    }
    if (prefix == null || key.length == prefix.length) return false;
    final dot = key.lastIndexOf('.');
    if (dot <= key.lastIndexOf('/')) return false;
    final ext = key.substring(dot + 1).toLowerCase();
    final isJson = ext == 'json';
    if (!isJson && !_imageExtensions.contains(ext)) return false;
    return isJson == _jsonPrefixes.contains(prefix);
  }

  static String _extensionOf(String key) =>
      key.substring(key.lastIndexOf('.') + 1).toLowerCase();

  /// URL for [key], optionally with a fixed transform [variant].
  /// A variant on a non-transformable asset (JSON/SVG/ICO/GIF)
  /// resolves to the original URL instead of an error. Returns null
  /// when unconfigured or the key is not a public asset.
  Uri? assetUrl(String key, {PublicAssetVariant? variant}) {
    final base = _base;
    if (base == null || !isValidKey(key)) return null;
    final uri = base.replace(path: '/$key');
    if (variant == null || !_transformable.contains(_extensionOf(key))) {
      return uri;
    }
    return uri.replace(queryParameters: {'v': variant.queryValue});
  }

  /// The untransformed URL — always the fallback when a transform
  /// fails (e.g. the monthly Images quota, error 9422) or no zone
  /// exists yet.
  Uri? originalUrl(String key) => assetUrl(key);

  /// URLs to try in order: variant first (when applicable), then the
  /// original. Empty when unconfigured or the key is invalid, so
  /// callers fall back to whatever they use today.
  List<Uri> fallbackChain(String key, {PublicAssetVariant? variant}) {
    final original = originalUrl(key);
    if (original == null) return const [];
    final variantUrl = assetUrl(key, variant: variant);
    if (variantUrl == null || variantUrl == original) return [original];
    return [variantUrl, original];
  }
}
