import 'package:dio/dio.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Algolia global-catalog search (BE8).
///
/// The application has no index and no search-only key provisioned yet,
/// so the default build is honestly unconfigured: [search] returns
/// [AlgoliaSearchStatus.notConfigured] and makes no network call.
/// Provisioning is a build-time act by the owner:
///
///   --dart-define=ALGOLIA_APP_ID=APP_ID
///   --dart-define=ALGOLIA_SEARCH_ONLY_KEY=SEARCH_ONLY_KEY
///   --dart-define=ALGOLIA_INDEX=INDEX          (optional)
///
/// The key MUST be a search-only key. An admin/write key must never be
/// shipped in the app; indexing happens server-side with a separate
/// credential that never enters this codebase. Nothing here can tell
/// the two apart, so that rule is on whoever provisions the build.
///
/// Privacy: the gate supplied by DI is read fresh before the request
/// and again after the response. Kids profiles, incognito mode, and a
/// not-yet-loaded identity all close it, so a query typed in those
/// states never leaves the device. Adult records are excluded three
/// ways: the indexer refuses to build them, the query filters
/// `adult:false`, and adult hits are dropped client-side anyway.
class AlgoliaCatalogConfig {
  const AlgoliaCatalogConfig({
    required this.appId,
    required this.searchOnlyKey,
    this.indexName = defaultIndexName,
  });

  static const String defaultIndexName = 'hutatsu_catalog';

  static const AlgoliaCatalogConfig fromEnvironment = AlgoliaCatalogConfig(
    appId: String.fromEnvironment('ALGOLIA_APP_ID'),
    searchOnlyKey: String.fromEnvironment('ALGOLIA_SEARCH_ONLY_KEY'),
    indexName: String.fromEnvironment(
      'ALGOLIA_INDEX',
      defaultValue: defaultIndexName,
    ),
  );

  final String appId;
  final String searchOnlyKey;
  final String indexName;

  static final RegExp _appIdPattern = RegExp(r'^[A-Za-z0-9]{6,20}$');
  static final RegExp _indexPattern = RegExp(r'^[A-Za-z0-9_-]{1,64}$');
  static final RegExp _keyPattern = RegExp(r'^[A-Za-z0-9_-]{16,128}$');

  /// Fail-closed: any malformed part means unconfigured, never a
  /// best-effort host. The host is derived only from a validated app
  /// id, so a crafted value cannot redirect the key to another host.
  bool get isConfigured =>
      _appIdPattern.hasMatch(appId) &&
      _indexPattern.hasMatch(indexName) &&
      _keyPattern.hasMatch(searchOnlyKey);

  String get _host => '${appId.toLowerCase()}.algolia.net';
}

enum AlgoliaSearchStatus { ok, notConfigured, gated, emptyQuery, failed }

class AlgoliaSearchResult {
  const AlgoliaSearchResult(this.status, [this.items = const []]);

  final AlgoliaSearchStatus status;
  final List<MediaItem> items;
}

class AlgoliaCatalogSearch {
  AlgoliaCatalogSearch(
    this._dio, {
    AlgoliaCatalogConfig config = AlgoliaCatalogConfig.fromEnvironment,
    required bool Function() gate,
  }) : _config = config,
       _gate = gate;

  final Dio _dio;
  final AlgoliaCatalogConfig _config;
  final bool Function() _gate;

  static const int maxQueryLength = 120;
  static const int maxHits = 50;

  bool get isConfigured => _config.isConfigured;

  /// Never throws. A failure is a status, not an exception, and no
  /// response body or key material is ever surfaced in the result.
  Future<AlgoliaSearchResult> search(
    String query, {
    int limit = 20,
    CancelToken? cancelToken,
  }) async {
    final q = query.trim();
    if (q.length < 2) {
      return const AlgoliaSearchResult(AlgoliaSearchStatus.emptyQuery);
    }
    if (!_config.isConfigured) {
      return const AlgoliaSearchResult(AlgoliaSearchStatus.notConfigured);
    }
    if (!_gate()) {
      return const AlgoliaSearchResult(AlgoliaSearchStatus.gated);
    }
    final hitsPerPage = limit < 1 ? 1 : (limit > maxHits ? maxHits : limit);
    try {
      final res = await _dio.post<dynamic>(
        'https://${_config._host}/1/indexes/'
        '${Uri.encodeComponent(_config.indexName)}/query',
        data: {
          'query': q.length > maxQueryLength
              ? q.substring(0, maxQueryLength)
              : q,
          'hitsPerPage': hitsPerPage,
          'filters': 'adult:false',
          'attributesToRetrieve': const [
            'objectID',
            'itemId',
            'title',
            'englishTitle',
            'cover',
            'url',
            'type',
            'sourceId',
            'genres',
            'score',
            'adult',
          ],
        },
        cancelToken: cancelToken,
        options: Options(
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
            'X-Algolia-API-Key': _config.searchOnlyKey,
            'X-Algolia-Application-Id': _config.appId,
          },
          sendTimeout: const Duration(seconds: 5),
          receiveTimeout: const Duration(seconds: 5),
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      // Identity may have changed while the request was in flight;
      // results fetched under the old context are dropped, not shown.
      if (!_gate()) {
        return const AlgoliaSearchResult(AlgoliaSearchStatus.gated);
      }
      if (res.statusCode != 200) {
        return const AlgoliaSearchResult(AlgoliaSearchStatus.failed);
      }
      final data = res.data;
      final hits = data is Map ? data['hits'] : null;
      if (hits is! List) {
        return const AlgoliaSearchResult(AlgoliaSearchStatus.failed);
      }
      final items = <MediaItem>[];
      for (final hit in hits) {
        if (items.length >= hitsPerPage) break;
        final item = _itemFromHit(hit);
        if (item != null) items.add(item);
      }
      return AlgoliaSearchResult(AlgoliaSearchStatus.ok, items);
    } catch (_) {
      return const AlgoliaSearchResult(AlgoliaSearchStatus.failed);
    }
  }

  MediaItem? _itemFromHit(Object? hit) {
    if (hit is! Map) return null;
    if (hit['adult'] == true) return null;
    final title = _clean(hit['title'], 300);
    final sourceId = _clean(hit['sourceId'], 128);
    final url = _clean(hit['url'], 2048);
    if (title == null || sourceId == null || url == null) return null;
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !(uri.scheme == 'https' || uri.scheme == 'zm' || uri.scheme == 'hutatsu')) {
      return null;
    }
    final typeName = _clean(hit['type'], 16);
    ProviderType? type;
    for (final candidate in ProviderType.values) {
      if (candidate.name == typeName) type = candidate;
    }
    if (type == null) return null;
    final cover = _clean(hit['cover'], 2048);
    final coverUri = cover == null ? null : Uri.tryParse(cover);
    final genresRaw = hit['genres'];
    final genres = <String>[];
    if (genresRaw is List) {
      for (final genre in genresRaw) {
        final cleaned = _clean(genre, 64);
        if (cleaned != null && genres.length < 12) genres.add(cleaned);
      }
    }
    final scoreRaw = hit['score'];
    final score = scoreRaw is num
        ? scoreRaw.toInt().clamp(0, 100)
        : null;
    return MediaItem(
      id: EntityId(_clean(hit['itemId'], 512) ?? _clean(hit['objectID'], 512) ?? url),
      title: title,
      englishTitle: _clean(hit['englishTitle'], 300),
      cover: coverUri != null && coverUri.scheme == 'https'
          ? ImageUrl(cover!)
          : null,
      url: WebUrl(url),
      type: type,
      sourceId: SourceId(sourceId),
      genres: genres,
      score: score,
    );
  }

  static String? _clean(Object? value, int maxLength) {
    if (value is! String) return null;
    final trimmed = value.trim();
    if (trimmed.isEmpty || trimmed.length > maxLength) return null;
    for (final unit in trimmed.codeUnits) {
      if (unit < 0x20 || unit == 0x7f) return null;
    }
    return trimmed;
  }
}

/// Server-side indexing shape. Pure data builders: the app never holds
/// a write credential, so whoever runs the indexer (server/CI, owner
/// provisioned) feeds these records to Algolia with its own key.
abstract final class AlgoliaCatalogIndex {
  /// One index record for [item], or null when the item must not be
  /// indexed: adult, untitled, or without any identity. Cover headers
  /// and saved-list fields are never copied into the record.
  static Map<String, Object?>? recordFor(MediaItem item) {
    if (item.isAdult) return null;
    final title = item.title.trim();
    if (title.isEmpty || title.length > 300) return null;
    final identity = item.id.isNotEmpty ? item.id : item.url;
    if (identity.isEmpty) return null;
    final objectId = [
      item.sourceId,
      item.type.name,
      identity,
    ].map(Uri.encodeComponent).join('/');
    if (objectId.length > 512) return null;
    return {
      'objectID': objectId,
      'itemId': identity,
      'title': title,
      if (item.englishTitle != null && item.englishTitle!.trim().isNotEmpty)
        'englishTitle': item.englishTitle!.trim(),
      if (item.cover != null && item.cover!.startsWith('https://'))
        'cover': item.cover,
      'url': item.url,
      'type': item.type.name,
      'sourceId': item.sourceId,
      'genres': item.genres.take(12).toList(),
      if (item.score != null) 'score': item.score!.clamp(0, 100),
      'adult': false,
    };
  }

  /// Index settings the indexer applies once. `adult` is filter-only
  /// so the client-side `adult:false` filter works without making the
  /// flag searchable text.
  static Map<String, Object?> settings() => {
    'searchableAttributes': const ['title', 'englishTitle', 'genres'],
    'attributesForFaceting': const [
      'filterOnly(adult)',
      'type',
      'sourceId',
      'genres',
    ],
    'customRanking': const ['desc(score)'],
    'typoTolerance': true,
  };
}
