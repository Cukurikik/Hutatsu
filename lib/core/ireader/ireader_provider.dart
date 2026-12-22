import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/episode.dart';
import '../models/home_section.dart';
import '../models/media_detail.dart';
import '../models/media_item.dart';
import '../models/page_content.dart';
import '../models/provider_info.dart';
import '../models/video_source.dart';
import '../provider/base_provider.dart';
import '../provider/reading_provider.dart';
import '../error/exceptions.dart';
import '../mihon/mihon_filters.dart';
import '../mihon/mihon_mapping.dart';
import 'ireader_html.dart';
import 'ireader_source_info.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/null_if_empty.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/collections/stable_sort.dart';
import '../aniyomi/aniyomi_source_info.dart'
    show normalizeCloudflareSolveUrl;

/// Shared channel — matches the name registered in [IReaderBridge.attach].
const MethodChannel _ireaderChannel = MethodChannel('hutatsu/ireader');

/// Evicts the native OkHttp response cache that IReader AND Aniyomi share, so a
/// manual refresh re-hits the source instead of serving the 10-min-cached JSON.
/// Best-effort: a missing channel (iOS) or no loaded source is a silent no-op.
Future<void> clearIReaderHttpCache() async {
  try {
    await _ireaderChannel.invokeMethod<String>('clearHttpCache');
  } catch (_) {
    // No channel (non-Android) or nothing loaded — nothing to clear.
  }
}

/// A single IReader novel source wrapped as a [BaseProvider] + [ReadingProvider].
///
/// Structural twin of `AniyomiProvider` (`lib/core/aniyomi/aniyomi_provider.dart`)
/// — deliberately duplicated rather than shared (spec Decision 3). Constructed
/// from a [IReaderSourceInfo] returned by [IReaderExtensionService.listSources];
/// one instance per native source. Identified by `'iread:<sourceId>'` (spec
/// Decision 1) so it lives alongside Aniyomi (`ani:`), CloudStream (`cs:`) and
/// JS providers without collisions — never `ani:`, which `sourceTypeOf`
/// hardcodes to anime.
///
/// All data methods forward to the `hutatsu/ireader` channel. The bridge's
/// method surface deliberately diverges from the anime twin in ONE place:
/// chapter listing is `getChapters`, not `getEpisodes` (manga domain
/// language — the payload carries `chapter_number`/`scanlator`). Every method
/// name and argument key below is verified against
/// `android/app/src/main/kotlin/com/hutatsu/app/ireader/IReaderBridge.kt`'s
/// `when` block, not inferred from the anime twin.
///
/// This is a reading source, not a video one: [getVideoSources] always
/// returns `[]`, [getPages] throws, and [getText] joins the chapter's
/// `Page.Text` entries (ronde 54). Image/movie pages are an honest
/// visible error here, never a silent manga mode.
///
/// Unlike the anime twin, the channel-calling methods below do NOT guard on
/// `Platform.isAndroid`. That guard is provably redundant: [_safeInvoke]'s
/// catch-all already turns a missing channel (`MissingPluginException`, e.g.
/// on iOS, where IReader is Android-only) into the same null/empty result the
/// guard short-circuits to — so dropping it changes no production behaviour.
/// What it does change is testability: `Platform.isAndroid` reflects the
/// real host OS and can't be faked in `flutter test` (verified — it reports
/// `false` on the macOS/Linux test runner), so a guarded method is simply
/// unreachable from a host unit test. That's exactly why no test file for
/// `AniyomiProvider`/`CloudStreamProvider` exercises their channel calls
/// either. This task requires real, assertable channel-argument tests, so
/// the guard is dropped here rather than carried over unreachable.
class IReaderProvider implements BaseProvider, ReadingProvider {
  IReaderProvider({required this.info});

  /// The native source descriptor this provider wraps.
  final IReaderSourceInfo info;

  @override
  SourceId get sourceId => SourceId('iread:${info.id}');

  @override
  String get displayName => info.name;

  /// Package name of the owning extension APK.
  String get pkg => info.pkg;

  /// Extension versionName (display).
  String get version => info.version;

  /// Extension versionCode (used for update comparisons).
  int get versionCode => info.versionCode;

  /// Headers for cover/thumbnail image requests. Many manga image hosts
  /// return 403 without a `Referer`, and a source's default headers often
  /// omit it — so fall back to the source base URL. Same workaround as the
  /// anime twin's `_coverHeaders`.
  Map<String, String>? get _coverHeaders {
    final h = <String, String>{...info.headers};
    final hasReferer = h.keys.any((k) => k.toLowerCase() == 'referer');
    if (!hasReferer && info.hasUsableBaseUrl) {
      h['Referer'] = info.baseUrl;
    }
    return h.nullIfEmpty;
  }

  // ── BaseProvider ────────────────────────────────────────────────────────────

  @override
  Future<ProviderInfo> getInfo() async => ProviderInfo(
    name: info.name,
    lang: info.lang,
    baseUrl: info.hasUsableBaseUrl ? info.baseUrl : const BaseUrl(''),
    type: ProviderType.novel,
  );

  /// Returns two [HomeSection]s — "Popular" and "Latest" — sourced from
  /// the corresponding native calls. Category is unused for IReader.
  @override
  Future<List<HomeSection>?> getHome({String category = 'sub'}) async {
    final results = await Future.wait<List<MediaItem>>([
      popular(),
      _fetchLatest(),
    ]);
    final popularItems = results[0];
    final latestItems = results[1];
    final sections = <HomeSection>[
      if (popularItems.isNotEmpty)
        HomeSection(
          title: 'Popular',
          items: popularItems,
          more: BrowseMore(sourceId: sourceId, kind: 'iread_popular'),
        ),
      if (latestItems.isNotEmpty)
        HomeSection(
          title: 'Latest',
          items: latestItems,
          more: BrowseMore(sourceId: sourceId, kind: 'iread_latest'),
        ),
    ];
    // Return the (possibly empty) list rather than null. `null` is
    // SourceRepository.home()'s signal for "this provider has no home page",
    // which makes it fall back to calling popular() three times at dateRange
    // 1/30/0 — and [popular] here ignores dateRange entirely, so those are
    // three byte-identical requests to a source that just failed twice.
    // Measured: a failed load cost 5 requests instead of 2.
    //
    // Empty vs null is invisible to the user: home() filters empty sections
    // out either way, so the screen shows the same "source isn't responding"
    // state — it just gets there without hammering the source.
    return sections;
  }

  /// Returns the source's popular manga page.
  /// [category] is not used — IReader sources do not distinguish sub/dub.
  @override
  Future<List<MediaItem>> popular({
    String category = 'sub',
    int dateRange = 7,
    int page = 1,
  }) async {
    return _invokeMangaList('getPopular', {'sourceId': info.id, 'page': page});
  }

  /// Returns the source's latest-updated manga page. Public wrapper over
  /// [_fetchLatest] so the "See all" browse grid can page it (mirrors the
  /// already-public [popular]).
  Future<List<MediaItem>> latest({int page = 1}) => _fetchLatest(page: page);

  /// Returns the source's latest-updated manga page.
  Future<List<MediaItem>> _fetchLatest({int page = 1}) =>
      _invokeMangaList('getLatest', {'sourceId': info.id, 'page': page});

  /// Searches the source for [query]. [category] is unused by IReader sources.
  ///
  /// When [filtersJson] is provided and non-empty it is forwarded to the native
  /// bridge, which applies the selection back onto the live filter list before
  /// running the search.
  @override
  Future<List<MediaItem>> search(
    String query,
    int page, {
    String category = '',
    String? filtersJson,
  }) async {
    final args = <String, dynamic>{
      'sourceId': info.id,
      'query': query,
      'page': page,
    };
    if (filtersJson != null && filtersJson.isNotEmpty) {
      args['filters'] = filtersJson;
    }
    return _invokeMangaList('search', args);
  }

  /// Returns the typed filter schema for this source, or an empty list when
  /// the source has no filters (or the channel is unavailable).
  Future<List<MihonFilter>> getFilters() async {
    final raw = await _safeInvoke('getFilterList', {'sourceId': info.id});
    if (raw == null || raw.isEmpty) return const [];
    return MihonFilters.parse(raw);
  }

  /// Fetches the detail page and chapter list for [url] in parallel and
  /// returns a [MediaDetail] with the chapters embedded.
  @override
  Future<MediaDetail> getDetail(WebUrl url, {String category = 'sub'}) async {
    final fallback = MediaDetail(
      id: EntityId(url),
      title: '',
      url: url,
      type: ProviderType.novel,
      sourceId: sourceId,
    );

    // IReader separates getDetails (manga metadata) from getChapters (list).
    // Fetch both in parallel to keep latency tight.
    final res = await Future.wait<String?>([
      _safeInvoke('getDetails', {'sourceId': info.id, 'url': url}),
      _safeInvoke('getChapters', {'sourceId': info.id, 'url': url}),
    ]);
    final chapters = _parseChapterList(res[1]);
    final detailRaw = res[0];

    if (detailRaw == null || detailRaw.isEmpty) {
      return fallback.copyWith(episodes: chapters);
    }
    try {
      final j = jsonDecode(detailRaw) as Map<String, dynamic>;
      return mediaDetailFromSManga(
        j,
        chapters,
        sourceId: sourceId,
        headers: _coverHeaders,
        type: ProviderType.novel,
      );
    } catch (e) {
      ErrorReporting.debug('getDetail parse failed for $url: $e', context: 'ireader');
      return fallback.copyWith(episodes: chapters);
    }
  }

  /// Returns the chapter list for [url] as [Episode]s (the app's shared
  /// chapter/episode model). [category] is unused.
  ///
  /// Invokes the native `getChapters` method — NOT `getEpisodes`, which is
  /// the anime bridge's name for the same concept. This is the one
  /// deliberate, documented divergence between the two bridges (see
  /// `IReaderBridge.kt`'s method-surface doc comment).
  @override
  Future<List<Episode>> getEpisodes(
    WebUrl url, {
    String category = 'sub',
  }) async {
    final raw = await _safeInvoke('getChapters', {
      'sourceId': info.id,
      'url': url,
    });
    return _parseChapterList(raw);
  }

  /// IReader is a reading source, not a video one — there are no playable
  /// streams to return. Real video playback stays on the anime/CS/JS paths.
  @override
  Future<List<VideoSource>> getVideoSources(
    EpisodeUrl episodeUrl, {
    bool fast = false,
  }) async => const [];

  // ── ReadingProvider ─────────────────────────────────────────────────────────

  /// IReader sources serve novel text, not page images.
  @override
  Future<List<PageImage>> getPages(ChapterUrl chapterUrl) {
    throw UnsupportedError(
      'IReaderProvider is novel-only; it has no page images.',
    );
  }

  /// Chapter text leaf: the bridge calls getPageList and returns the
  /// pages as a JSON list (`{"type":"text","text":...}` /
  /// `{"type":"image"|"movie"|"page","url":...}`). Text pages join
  /// in source order, then host sanitisation + cap apply. A failed
  /// call (null) throws — it is not an empty chapter. An empty page
  /// list is a genuinely empty chapter. A chapter carrying image,
  /// movie or unresolved page entries throws visibly: this is the
  /// novel path, and silently dropping or re-routing those pages
  /// would misrepresent the source.
  @override
  Future<ChapterText> getText(ChapterUrl chapterUrl) async {
    final raw = await _safeInvoke('getText', {
      'sourceId': info.id,
      'url': chapterUrl,
    });
    if (raw == null) {
      throw ProviderException('getText failed for chapter');
    }
    if (raw.isEmpty) return const ChapterText(html: '');
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      throw ProviderException('getText: malformed page list');
    }
    if (decoded is! List) {
      throw ProviderException('getText: malformed page list');
    }
    final texts = <String>[];
    for (final page in decoded) {
      if (page is! Map) {
        throw ProviderException('getText: malformed page entry');
      }
      switch (page['type']) {
        case 'text':
          texts.add('${page['text'] ?? ''}');
        case 'image':
          throw ProviderException(
            'This IReader chapter contains image pages, which the '
            'novel reader cannot display.',
          );
        case 'movie':
          throw ProviderException(
            'This IReader chapter contains movie pages, which the '
            'novel reader cannot display.',
          );
        default:
          throw ProviderException(
            'This IReader chapter contains unresolved pages the '
            'novel reader cannot display.',
          );
      }
    }
    if (texts.isEmpty) return const ChapterText(html: '');
    try {
      return ChapterText(html: sanitizeIReaderChapterHtml(texts.join('\n')));
    } on FormatException catch (e) {
      throw ProviderException('getText: ${e.message}');
    }
  }

  // ── private helpers ─────────────────────────────────────────────────────────

  /// Invokes [method] on the ireader channel with [args], returning the raw
  /// JSON string result. Returns null on any error so callers degrade cleanly.
  ///
  /// When [surfaceCloudflare] is true, a native `CLOUDFLARE` failure is re-thrown
  /// as a [CloudflareRequiredException] (carrying the URL to solve) instead of
  /// being swallowed — so the browse/home path can offer a "Solve Cloudflare"
  /// action. Detail/chapter/page calls leave it false and keep degrading to
  /// null, since the user solves once from the browse screen and the cached
  /// cf_clearance then unblocks everything.
  Future<String?> _safeInvoke(
    String method,
    Map<String, dynamic> args, {
    bool surfaceCloudflare = false,
  }) async {
    try {
      return await _ireaderChannel.invokeMethod<String>(method, args);
    } on PlatformException catch (e) {
      if (surfaceCloudflare && e.code == 'CLOUDFLARE') {
        throw CloudflareRequiredException(
          normalizeCloudflareSolveUrl(e.message, info.baseUrl),
        );
      }
      ErrorReporting.debug('$method(sourceId=${info.id}) failed: $e', context: 'ireader');
      return null;
    } catch (e) {
      ErrorReporting.debug('$method(sourceId=${info.id}) failed: $e', context: 'ireader');
      return null;
    }
  }

  /// Invokes [method], decodes the JSON array result as SManga objects, and
  /// maps each to a [MediaItem].
  Future<List<MediaItem>> _invokeMangaList(
    String method,
    Map<String, dynamic> args,
  ) async {
    final raw = await _safeInvoke(method, args, surfaceCloudflare: true);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(
            (j) => mediaItemFromSManga(
              j,
              sourceId: sourceId,
              headers: _coverHeaders,
              type: ProviderType.novel,
            ),
          )
          .toList();
    } catch (e) {
      ErrorReporting.debug('$method parse failed: $e', context: 'ireader');
      return const [];
    }
  }

  /// Decodes a raw JSON array string of SChapter objects.
  List<Episode> _parseChapterList(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      final chapters = list
          .whereType<Map<String, dynamic>>()
          .map(episodeFromSChapter)
          .toList();
      return sortChaptersAscending(chapters);
    } catch (_) {
      return const [];
    }
  }
}

/// IReader/Tachiyomi extensions return chapters newest-first (N→1) — the same
/// SChapter/SManga convention the anime twin's `sortEpisodesAscending` doc
/// comment describes, since Tachiyomi's manga model is where that convention
/// originates. Normalise to chronological order (1→N) so the first chapter
/// reads first and next-chapter navigation works. Sorts by chapter number
/// when every chapter has one (keeps 12 → 12.5 → 13 correct); otherwise
/// reverses the source's newest-first convention.
///
/// Duplicated from `aniyomi_provider.dart`'s `sortEpisodesAscending` rather
/// than imported (spec Decision 3) so the frozen anime file never has to
/// change for a manga change.
@visibleForTesting
List<Episode> sortChaptersAscending(List<Episode> chapters) {
  if (chapters.length < 2) return chapters;
  if (chapters.every((e) => e.number != null)) {
    return stableSorted(chapters, ((Episode a, Episode b) => a.number!.compareTo(b.number!))
          .thenBy((e) => e.title.toLowerCase())
          .thenBy((e) => e.id));
  }
  return chapters.reversed.toList();
}
