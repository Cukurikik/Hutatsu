import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:xml/xml.dart';

import '../net/host_guard.dart';

/// AY20: read-only OPDS catalog client, opt-in only.
///
/// There was no OPDS support at all. This client is deliberately
/// narrow: it only ever GETs catalog feeds the user explicitly
/// enabled, it has no write/upload/delete API of any kind, and
/// credentials live only in platform secure storage — the password
/// is sent as a Basic auth header to the configured catalog host,
/// never embedded in a URL and never logged. Acquisition links are
/// surfaced for the local-library import flow to fetch through its
/// existing validator; this client does not download books itself.

/// User configuration for one OPDS catalog. Disabled by default:
/// nothing is fetched until the user opts in with a valid URL.
class OpdsConfig {
  const OpdsConfig({
    this.enabled = false,
    this.baseUrl = '',
    this.username = '',
  });

  final bool enabled;
  final String baseUrl;
  final String username;

  /// Normalized catalog URL, or null when unusable: HTTPS only
  /// (HTTP only for localhost), no credentials in the URL.
  String? get normalizedBaseUrl {
    final value = baseUrl.trim();
    if (value.isEmpty) return null;
    final uri = Uri.tryParse(value);
    if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
      return null;
    }
    if (isBlockedMetadataHost(uri.host)) return null;
    final isLocalhost = uri.host == 'localhost' || uri.host == '127.0.0.1';
    if (uri.scheme != 'https' && !(uri.scheme == 'http' && isLocalhost)) {
      return null;
    }
    return value;
  }

  bool get isUsable => enabled && normalizedBaseUrl != null;
}

/// Thrown before any network access when OPDS is not opted in.
class OpdsDisabled implements Exception {
  const OpdsDisabled();
  @override
  String toString() => 'OpdsDisabled: katalog OPDS belum diaktifkan';
}

/// Thrown when the catalog answers with a non-200 status.
class OpdsHttpException implements Exception {
  const OpdsHttpException(this.statusCode);
  final int statusCode;
  @override
  String toString() => 'OpdsHttpException: HTTP $statusCode';
}

/// Narrow secure-storage boundary (same shape as the manga
/// translation credential store) so tests never touch a keychain.
abstract interface class OpdsSecureStorage {
  Future<String?> read({required String key});
  Future<void> write({required String key, required String value});
  Future<void> delete({required String key});
}

class _FlutterOpdsSecureStorage implements OpdsSecureStorage {
  _FlutterOpdsSecureStorage()
      : _storage = const FlutterSecureStorage(aOptions: AndroidOptions());

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read({required String key}) => _storage.read(key: key);

  @override
  Future<void> write({required String key, required String value}) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete({required String key}) => _storage.delete(key: key);
}

/// One HTTP response for the injected fetcher seam.
class OpdsHttpResponse {
  const OpdsHttpResponse({required this.statusCode, required this.body});

  final int statusCode;
  final String body;
}

/// GET-only fetch seam. There is intentionally no way to issue any
/// other method through this client.
typedef OpdsFetcher = Future<OpdsHttpResponse> Function(
  Uri uri,
  Map<String, String> headers,
);

/// One catalog entry: a book (acquisition link) or a shelf
/// (navigation link).
class OpdsEntry {
  const OpdsEntry({
    required this.id,
    required this.title,
    this.authors = const [],
    this.language,
    this.summary,
    this.acquisitionUrl,
    this.navigationUrl,
    this.imageUrl,
  });

  final String id;
  final String title;
  final List<String> authors;
  final String? language;
  final String? summary;
  final String? acquisitionUrl;
  final String? navigationUrl;
  final String? imageUrl;
}

/// One parsed OPDS/Atom feed page.
class OpdsCatalog {
  const OpdsCatalog({
    this.title,
    this.entries = const [],
    this.nextUrl,
    this.searchTemplate,
  });

  final String? title;
  final List<OpdsEntry> entries;
  final String? nextUrl;

  /// OpenSearch template URL (contains {searchTerms}) when offered.
  final String? searchTemplate;
}

bool _isFetchable(Uri uri) {
  if (uri.host.isEmpty || isBlockedMetadataHost(uri.host)) return false;
  final isLocalhost = uri.host == 'localhost' || uri.host == '127.0.0.1';
  return uri.scheme == 'https' || (uri.scheme == 'http' && isLocalhost);
}

/// Resolves [href] against [base], strips any embedded credentials,
/// and returns null for non-fetchable schemes/hosts. The search
/// template's {searchTerms} placeholder survives resolution.
String? _resolveLink(Uri base, String? href) {
  if (href == null || href.trim().isEmpty) return null;
  final placeholder = href.contains('{searchTerms}');
  final safe = placeholder
      ? href.replaceAll('{searchTerms}', '__searchTerms__')
      : href;
  final Uri resolved;
  try {
    resolved = base.resolve(safe);
  } catch (_) {
    return null;
  }
  if (!_isFetchable(resolved)) return null;
  final clean = resolved.replace(userInfo: '');
  final text = clean.toString();
  return placeholder ? text.replaceAll('__searchTerms__', '{searchTerms}') : text;
}

Iterable<XmlElement> _children(XmlElement parent, String local) =>
    parent.childElements.where((e) => e.name.local == local);

String? _childText(XmlElement parent, String local) {
  for (final element in _children(parent, local)) {
    final text = element.innerText.trim();
    if (text.isNotEmpty) return text;
  }
  return null;
}

/// Parses an OPDS Atom feed. Throws [FormatException] on malformed
/// XML or a document that is not a feed.
OpdsCatalog parseOpdsCatalog(String body, Uri base) {
  final XmlDocument document;
  try {
    document = XmlDocument.parse(body);
  } catch (_) {
    throw const FormatException('Katalog OPDS bukan XML yang valid');
  }
  final feed = document.rootElement;
  if (feed.name.local != 'feed') {
    throw const FormatException('Katalog OPDS bukan feed Atom');
  }

  String? nextUrl;
  String? searchTemplate;
  for (final link in _children(feed, 'link')) {
    final rel = link.getAttribute('rel') ?? '';
    final href = link.getAttribute('href');
    if (rel == 'next') nextUrl = _resolveLink(base, href);
    if (rel == 'search') {
      searchTemplate =
          _resolveLink(base, link.getAttribute('template') ?? href);
    }
  }

  final entries = <OpdsEntry>[];
  for (final entry in _children(feed, 'entry')) {
    String? acquisitionUrl;
    String? acquisitionType;
    String? navigationUrl;
    String? imageUrl;
    for (final link in _children(entry, 'link')) {
      final rel = link.getAttribute('rel') ?? '';
      final type = link.getAttribute('type') ?? '';
      final href = _resolveLink(base, link.getAttribute('href'));
      if (href == null) continue;
      if (rel.contains('opds-spec.org/acquisition')) {
        // Prefer an EPUB acquisition when several are offered.
        if (acquisitionUrl == null ||
            (type == 'application/epub+zip' &&
                acquisitionType != 'application/epub+zip')) {
          acquisitionUrl = href;
          acquisitionType = type;
        }
      } else if (rel.contains('opds-spec.org/image')) {
        imageUrl ??= href;
      } else if (rel == 'subsection' ||
          (rel == 'alternate' && type.contains('atom+xml'))) {
        navigationUrl ??= href;
      }
    }
    entries.add(OpdsEntry(
      id: _childText(entry, 'id') ?? '',
      title: _childText(entry, 'title') ?? '',
      authors: [
        for (final author in _children(entry, 'author'))
          ?_childText(author, 'name'),
      ],
      language: _childText(entry, 'language'),
      summary: _childText(entry, 'summary') ?? _childText(entry, 'content'),
      acquisitionUrl: acquisitionUrl,
      navigationUrl: navigationUrl,
      imageUrl: imageUrl,
    ));
  }

  return OpdsCatalog(
    title: _childText(feed, 'title'),
    entries: entries,
    nextUrl: nextUrl,
    searchTemplate: searchTemplate,
  );
}

/// Read-only OPDS client for one configured catalog.
class OpdsClient {
  OpdsClient({
    required this.config,
    OpdsSecureStorage? secureStorage,
    OpdsFetcher? fetcher,
    Dio? dio,
  })  : _secureStorage = secureStorage ?? _FlutterOpdsSecureStorage(),
        _fetcher = fetcher ?? _dioFetcher(dio ?? Dio());

  final OpdsConfig config;
  final OpdsSecureStorage _secureStorage;
  final OpdsFetcher _fetcher;

  static const int maxFeedBytes = 4 * 1024 * 1024;

  static OpdsFetcher _dioFetcher(Dio dio) {
    return (uri, headers) async {
      final response = await dio.get<List<int>>(
        uri.toString(),
        options: Options(
          headers: headers,
          responseType: ResponseType.bytes,
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 20),
          validateStatus: (_) => true,
        ),
      );
      final bytes = response.data ?? const <int>[];
      if (bytes.length > maxFeedBytes) {
        throw const FormatException('Feed OPDS melebihi batas ukuran');
      }
      return OpdsHttpResponse(
        statusCode: response.statusCode ?? 0,
        body: utf8.decode(bytes, allowMalformed: true),
      );
    };
  }

  /// Secure-storage key for this catalog's password. Hashed from
  /// catalog+username; the password itself is only the value.
  String get _passwordKey {
    final digest = sha256.convert(
        utf8.encode('${config.normalizedBaseUrl}|${config.username}'));
    return 'opds_password:$digest';
  }

  Future<void> savePassword(String password) =>
      _secureStorage.write(key: _passwordKey, value: password);

  Future<void> deletePassword() => _secureStorage.delete(key: _passwordKey);

  /// Fetches and parses one catalog page: the configured base, or
  /// [url] (a navigation/next/search URL from a previous page).
  /// Throws [OpdsDisabled] before any network access when the user
  /// has not opted in.
  Future<OpdsCatalog> fetchCatalog([String? url]) async {
    final base = config.normalizedBaseUrl;
    if (!config.enabled || base == null) throw const OpdsDisabled();
    final target = url == null ? Uri.parse(base) : Uri.tryParse(url);
    if (target == null || !_isFetchable(target)) {
      throw const FormatException('URL katalog OPDS tidak valid');
    }
    final headers = <String, String>{
      'Accept': 'application/atom+xml;profile=opds-catalog, application/xml',
    };
    final username = config.username.trim();
    // Credentials only ever go to the exact configured origin
    // (scheme+host+port, AY8): a navigation/next URL pointing
    // elsewhere — even the same host on another port — must
    // not receive them.
    final baseUri = Uri.parse(base);
    final sameOrigin = target.scheme == baseUri.scheme &&
        target.host == baseUri.host &&
        target.port == baseUri.port;
    if (username.isNotEmpty && sameOrigin) {
      final password = await _secureStorage.read(key: _passwordKey);
      if (password != null && password.isNotEmpty) {
        headers['Authorization'] =
            'Basic ${base64Encode(utf8.encode('$username:$password'))}';
      }
    }
    final response = await _fetcher(target.replace(userInfo: ''), headers);
    if (response.statusCode != 200) {
      throw OpdsHttpException(response.statusCode);
    }
    if (response.body.length > maxFeedBytes) {
      throw const FormatException('Feed OPDS melebihi batas ukuran');
    }
    return parseOpdsCatalog(response.body, target);
  }
}
