import 'dart:convert';

import 'package:flutter/services.dart';

import '../error/exceptions.dart';
import '../mihon/mihon_filters.dart';
import '../models/episode.dart';
import '../models/home_section.dart';
import '../models/media_detail.dart';
import '../models/media_item.dart';
import '../models/page_content.dart';
import '../models/provider_info.dart';
import '../models/video_source.dart';
import '../null_if_empty.dart';
import '../provider/base_provider.dart';
import '../provider/reading_provider.dart';
import 'kotatsu_mapping.dart';
import 'kotatsu_source_info.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import '../aniyomi/aniyomi_source_info.dart'
    show normalizeCloudflareSolveUrl;

const MethodChannel kotatsuChannel = MethodChannel('hutatsu/kotatsu');

/// One Kotatsu manga source (one parser inside a plugin JAR)
/// wrapped as [BaseProvider] + [ReadingProvider] (ronde 57).
/// Identified by `kota:<repoTag>/<runtimeKey>`.
///
/// Popular/latest/search are one native door (`getList` with
/// offset/order/filter in the parser contract); detail and
/// chapters arrive together from `getDetails`. A failed call is
/// an error, never an empty catalogue/chapter in disguise:
/// catalogue calls surface Cloudflare, page calls throw.
class KotatsuProvider implements BaseProvider, ReadingProvider {
  KotatsuProvider({required this.info});

  final KotatsuSourceInfo info;

  @override
  SourceId get sourceId => info.sourceId;

  @override
  String get displayName => info.name;

  String get artifactKey => info.artifactKey;
  String get pkg => info.pkg;
  String get version => info.version;
  int get versionCode => info.versionCode;

  Map<String, String>? get _coverHeaders {
    final h = <String, String>{...info.headers};
    final hasReferer = h.keys.any((k) => k.toLowerCase() == 'referer');
    if (!hasReferer && info.hasUsableBaseUrl) {
      h['Referer'] = info.baseUrl;
    }
    h['x-kota-src'] = info.channelKey;
    return h.nullIfEmpty;
  }

  @override
  Future<ProviderInfo> getInfo() async => ProviderInfo(
    name: info.name,
    lang: info.lang,
    baseUrl: info.hasUsableBaseUrl ? info.baseUrl : const BaseUrl(''),
    type: ProviderType.manga,
  );

  @override
  Future<List<HomeSection>?> getHome({String category = 'sub'}) async {
    final results = await Future.wait<List<MediaItem>>([
      popular(),
      latest(),
    ]);
    return [
      if (results[0].isNotEmpty)
        HomeSection(
          title: 'Popular',
          items: results[0],
          more: BrowseMore(sourceId: sourceId, kind: 'kota_popular'),
        ),
      if (results[1].isNotEmpty)
        HomeSection(
          title: 'Latest',
          items: results[1],
          more: BrowseMore(sourceId: sourceId, kind: 'kota_latest'),
        ),
    ];
  }

  @override
  Future<List<MediaItem>> popular({
    String category = 'sub',
    int dateRange = 7,
    int page = 1,
  }) => _list('getPopular', {'page': page});

  Future<List<MediaItem>> latest({int page = 1}) =>
      _list('getLatest', {'page': page});

  @override
  Future<List<MediaItem>> search(
    String query,
    int page, {
    String category = '',
    String? filtersJson,
  }) => _list('search', {
    'query': query,
    'page': page,
    if (filtersJson != null && filtersJson.isNotEmpty)
      'filters': filtersJson,
  });

  /// Typed filter schema (tags/states/types/...), reusing the
  /// Mihon filter sheet shapes. Empty when the parser declares
  /// no filter options.
  Future<List<MihonFilter>> getFilters() async {
    final raw = await _invoke('getFilterList', const {});
    if (raw == null || raw.isEmpty) return const [];
    return MihonFilters.parse(raw);
  }

  @override
  Future<MediaDetail> getDetail(
    WebUrl url, {
    String category = 'sub',
  }) async {
    final raw = await _invoke('getDetails', {'url': url});
    if (raw == null || raw.isEmpty) {
      throw ProviderException('Kotatsu detail failed for this manga');
    }
    final j = jsonDecode(raw) as Map<String, dynamic>;
    final chapters = _chapters(j['chapters']);
    return kotatsuMediaDetail(
      j,
      chapters,
      sourceId: sourceId,
      headers: _coverHeaders,
    );
  }

  @override
  Future<List<Episode>> getEpisodes(
    WebUrl url, {
    String category = 'sub',
  }) async {
    final raw = await _invoke('getDetails', {'url': url});
    if (raw == null || raw.isEmpty) {
      throw ProviderException('Kotatsu chapters failed for this manga');
    }
    final j = jsonDecode(raw) as Map<String, dynamic>;
    return _chapters(j['chapters']);
  }

  List<Episode> _chapters(Object? raw) {
    if (raw is! List) return const [];
    if (raw.length > kotatsuMaxChapters) {
      throw ProviderException('Kotatsu manga has too many chapters');
    }
    return raw
        .whereType<Map<String, dynamic>>()
        .map(kotatsuEpisode)
        .toList();
  }

  @override
  Future<List<VideoSource>> getVideoSources(
    EpisodeUrl episodeUrl, {
    bool fast = false,
  }) async => const [];

  @override
  Future<List<PageImage>> getPages(ChapterUrl chapterUrl) async {
    final raw = await _invoke('getPages', {'url': chapterUrl});
    // Null = the call failed; an empty string = the source
    // answered with nothing. Only the second is an empty chapter.
    if (raw == null) {
      throw ProviderException('Kotatsu pages failed for this chapter');
    }
    if (raw.isEmpty) return const [];
    try {
      return kotatsuPagesFromJson(
        jsonDecode(raw),
        sourceId: sourceId,
        channelKey: info.channelKey,
      );
    } catch (e) {
      ErrorReporting.debug('getPages parse failed: $e', context: 'kotatsu');
      throw ProviderException('Kotatsu pages returned unreadable data');
    }
  }

  @override
  Future<ChapterText> getText(ChapterUrl chapterUrl) {
    throw UnsupportedError(
      'KotatsuProvider is manga-only; it has no text chapters.',
    );
  }

  Future<List<MediaItem>> _list(
    String method,
    Map<String, dynamic> args,
  ) async {
    final raw = await _invoke(method, args, surfaceCloudflare: true);
    // A failed call is an error, never an empty catalogue
    // (review R57 MEDIUM-4): the bridge answers a real empty
    // result as "[]", so null/empty here means the call failed
    // and search must report an error outcome, not "no results".
    if (raw == null || raw.isEmpty) {
      throw ProviderException('Kotatsu catalogue failed for this source');
    }
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      if (list.length > kotatsuMaxCatalogItems) {
        throw ProviderException('Kotatsu catalogue page too large');
      }
      return list
          .whereType<Map<String, dynamic>>()
          .map(
            (j) => kotatsuMediaItem(
              j,
              sourceId: sourceId,
              headers: _coverHeaders,
            ),
          )
          .toList();
    } on ProviderException {
      rethrow;
    } catch (e) {
      ErrorReporting.debug('$method parse failed: $e', context: 'kotatsu');
      throw ProviderException(
        'Kotatsu catalogue returned unreadable data',
      );
    }
  }

  Future<String?> _invoke(
    String method,
    Map<String, dynamic> args, {
    bool surfaceCloudflare = false,
  }) async {
    try {
      return await kotatsuChannel.invokeMethod<String>(method, {
        'sourceKey': info.channelKey,
        ...args,
      });
    } on PlatformException catch (e) {
      if (surfaceCloudflare && e.code == 'CLOUDFLARE') {
        throw CloudflareRequiredException(
          normalizeCloudflareSolveUrl(e.message, info.baseUrl),
        );
      }
      // No query/url in logs: ecosystem + method only.
      ErrorReporting.debug('$method failed (${e.code})', context: 'kotatsu');
      return null;
    } catch (e) {
      ErrorReporting.debug('$method failed', context: 'kotatsu');
      return null;
    }
  }
}
