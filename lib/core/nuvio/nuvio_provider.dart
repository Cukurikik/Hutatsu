import '../models/episode.dart';
import '../models/home_section.dart';
import '../models/media_detail.dart';
import '../models/media_item.dart';
import '../models/provider_info.dart';
import '../models/video_source.dart';
import '../provider/base_provider.dart';
import '../zmode/video_catalogue.dart';
import '../zmode/zmode_ids.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import 'nuvio_manager.dart';
import 'nuvio_manifest.dart';
import 'nuvio_ref.dart';

/// One enabled Nuvio scraper as a Hutatsu source.
///
/// A scraper has no catalogue of its own — it only answers
/// "streams for this TMDB id" — so the catalogue side is TMDB
/// itself (the same [VideoCatalogue] Z Mode browses), with every
/// item rewritten to this source and a [NuvioRef] URL. That is
/// what lets the existing machinery work unchanged: search
/// matching finds the title, the episode list carries
/// season + episode-within-season, and [getVideoSources] hands
/// exactly those to `getStreams`. A title with no TMDB identity
/// never reaches a scraper; nothing here guesses one from a name.
class NuvioProvider implements BaseProvider {
  NuvioProvider({
    required NuvioManager manager,
    required this.repo,
    required this.scraper,
    required VideoCatalogue catalogue,
  }) : _manager = manager,
       _catalogue = catalogue;

  final NuvioManager _manager;
  final NuvioRepo repo;
  final NuvioScraperInfo scraper;
  final VideoCatalogue _catalogue;

  @override
  SourceId get sourceId => nuvioSourceId(repo.tag, scraper.id);

  @override
  String get displayName => scraper.name;

  @override
  Future<ProviderInfo> getInfo() async => ProviderInfo(
    name: scraper.name,
    lang: scraper.contentLanguages.firstOrNull ?? 'en',
    baseUrl: const BaseUrl(''),
    type: ProviderType.movie,
    version: scraper.version.isEmpty ? '1.0.0' : scraper.version,
  );

  bool _serves(MediaItem item) {
    final tmdbId = item.tmdbId;
    if (tmdbId == null || tmdbId <= 0) return false;
    return scraper.supportsType(item.tmdbIsTv ? 'tv' : 'movie');
  }

  MediaItem _rewriteItem(MediaItem item) => MediaItem(
    id: item.id,
    title: item.title,
    englishTitle: item.englishTitle,
    cover: item.cover,
    coverHeaders: item.coverHeaders,
    banner: item.banner,
    titleLogo: item.titleLogo,
    posterShape: item.posterShape,
    landscapePoster: item.landscapePoster,
    url: WebUrl(
      NuvioRef(
        tmdbId: item.tmdbId!,
        mediaType: item.tmdbIsTv ? 'tv' : 'movie',
      ).encode(),
    ),
    type: item.type,
    sourceId: sourceId,
    quality: item.quality,
    dubBadge: item.dubBadge,
    subCount: item.subCount,
    dubCount: item.dubCount,
    malId: item.malId,
    anilistId: item.anilistId,
    tmdbId: item.tmdbId,
    tmdbIsTv: item.tmdbIsTv,
    imdbId: item.imdbId,
    genres: item.genres,
    status: item.status,
    score: item.score,
    isAdult: item.isAdult,
  );

  List<MediaItem> _rewriteItems(List<MediaItem> items) => [
    for (final item in items)
      if (_serves(item)) _rewriteItem(item),
  ];

  @override
  Future<List<HomeSection>?> getHome({String category = 'sub'}) async {
    final sections = await _catalogue.home();
    return [
      for (final section in sections)
        if (_rewriteItems(section.items).isNotEmpty)
          HomeSection(
            title: section.title,
            items: _rewriteItems(section.items),
          ),
    ];
  }

  @override
  Future<List<MediaItem>> popular({
    String category = 'sub',
    int dateRange = 7,
    int page = 1,
  }) async => _rewriteItems(
    await _catalogue.browseRow(const RowId('/trending/all/week'), page),
  );

  @override
  Future<List<MediaItem>> search(
    String query,
    int page, {
    String category = '',
  }) async {
    if (page > 1) return const [];
    return _rewriteItems(await _catalogue.search(query));
  }

  Future<MediaDetail> _detailFor(NuvioRef ref) async {
    final detail = await _catalogue.detail(
      ZCanonical(
        ref.isTv ? ZKind.tv : ZKind.movie,
        EntityId('tmdb:${ref.tmdbId}'),
      ),
    );
    final episodes = <Episode>[
      for (final episode in detail.episodes)
        Episode(
          id: episode.id,
          title: episode.title,
          number: episode.number,
          // The episode URL carries season + episode-within-season
          // (via seasonEpisodeOf, never the absolute number), which
          // is what getStreams is called with at play time.
          url: WebUrl(
            (ref.isTv && episode.season != null
                    ? ref.withEpisode(
                        season: episode.season!,
                        episode:
                            seasonEpisodeOf(detail.episodes, episode) ?? 1,
                      )
                    : ref)
                .encode(),
          ),
          date: episode.date,
          thumbnail: episode.thumbnail,
          filler: episode.filler,
          season: episode.season,
          description: episode.description,
          metaTitle: episode.metaTitle,
          rating: episode.rating,
          runtimeMinutes: episode.runtimeMinutes,
        ),
    ];
    return detail.copyWith(
      url: WebUrl(ref.encode()),
      episodes: episodes,
      sourceId: sourceId,
      tmdbId: TmdbId(ref.tmdbId),
      tmdbIsTv: ref.isTv,
    );
  }

  @override
  Future<MediaDetail> getDetail(WebUrl url, {String category = 'sub'}) =>
      _detailFor(NuvioRef.parse(url));

  @override
  Future<List<Episode>> getEpisodes(
    WebUrl url, {
    String category = 'sub',
  }) async => (await _detailFor(NuvioRef.parse(url))).episodes;

  @override
  Future<List<VideoSource>> getVideoSources(
    EpisodeUrl episodeUrl, {
    bool fast = false,
  }) => _manager.getStreams(repo, scraper, NuvioRef.parse(WebUrl(episodeUrl)));
}
