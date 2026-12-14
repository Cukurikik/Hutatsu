import 'package:hutatsu/core/types/id_url_types.dart';

import '../models/episode.dart';
import '../models/home_section.dart';
import '../models/media_detail.dart';
import '../models/media_item.dart';
import '../models/provider_info.dart';
import '../models/video_source.dart';
import '../network/public_https_url.dart';
import '../provider/base_provider.dart';
import 'hayase_manager.dart';
import 'hayase_manifest.dart';
import 'hayase_ref.dart';
import 'hayase_stream_mapping.dart';

/// AniList catalogue search, injected by the manager (the
/// production wiring is `AniListApi.searchMedia`). Returns raw
/// media maps: id, idMal, title{romaji,english,native},
/// synonyms, coverImage{large}, episodes,
/// nextAiringEpisode{episode}, format, isAdult.
typedef HayaseCatalogueSearch =
    Future<List<Map<String, dynamic>>> Function(String query);

/// One enabled Hayase extension as a Hutatsu source.
///
/// A Hayase extension has no catalogue — the host already
/// knows the anime from AniList and asks "which releases for
/// this episode" — so the catalogue side is AniList search
/// itself, rewritten to this source with a [HayaseRef] URL.
/// Detail synthesises the episode list from the AniList count
/// the ref carries; [getVideoSources] hands the extension the
/// documented query (anilistId, titles, episode, resolution,
/// exclusions) and maps its torrent results onto the existing
/// libtorrent path. ID-mapping fields Hutatsu does not hold
/// (AniDB/TVDB/IMDb/TMDB) are sent absent, never invented.
///
/// On non-Android platforms there is no torrent engine, so
/// [getVideoSources] answers empty and the manager keeps the
/// source out of the installed list entirely; the Hayase
/// screen states the platform limit instead of failing
/// mysteriously at play time.
class HayaseProvider implements BaseProvider {
  HayaseProvider({
    required HayaseManager manager,
    required this.repo,
    required this.extension,
  }) : _manager = manager;

  static const int maxSearchResults = 25;
  static const int maxEpisodes = 2000;
  static const Duration callTimeout = Duration(seconds: 15);

  final HayaseManager _manager;
  final HayaseRepo repo;
  final HayaseExtensionInfo extension;

  @override
  SourceId get sourceId => hayaseSourceId(repo.tag, extension.id);

  @override
  String get displayName => extension.name;

  @override
  Future<ProviderInfo> getInfo() async => ProviderInfo(
    name: extension.name,
    lang: extension.languages.firstOrNull?.toLowerCase() ?? 'en',
    baseUrl: const BaseUrl(''),
    logo:
        extension.icon != null &&
            Uri.tryParse(extension.icon!) != null &&
            isPublicHttpsUrl(Uri.parse(extension.icon!))
        ? ImageUrl(extension.icon!)
        : null,
    type: ProviderType.anime,
    version: extension.version.isEmpty ? '1.0.0' : extension.version,
  );

  @override
  Future<List<HomeSection>?> getHome({String category = 'sub'}) async => null;

  @override
  Future<List<MediaItem>> popular({
    String category = 'sub',
    int dateRange = 7,
    int page = 1,
  }) async => const [];

  @override
  Future<List<MediaItem>> search(
    String query,
    int page, {
    String category = '',
  }) async {
    if (page > 1 || query.trim().isEmpty) return const [];
    final catalogue = _manager.catalogueSearch;
    if (catalogue == null) return const [];
    // Adult titles only surface through an adult-flagged
    // extension while the 18+ toggle is on; the manager's
    // active check already keeps such an extension out of the
    // installed list when the toggle is off, and this filter
    // keeps a non-adult extension's catalogue clean regardless.
    final adultAllowed = extension.isNsfw && _manager.nsfwAllowed;
    final List<Map<String, dynamic>> raw;
    try {
      raw = await catalogue(query.trim());
    } catch (_) {
      return const [];
    }
    final out = <MediaItem>[];
    final seen = <int>{};
    for (final media in raw) {
      if (out.length >= maxSearchResults) break;
      final id = (media['id'] as num?)?.toInt();
      if (id == null || id <= 0 || !seen.add(id)) continue;
      final isAdult = media['isAdult'] == true;
      if (isAdult && !adultAllowed) continue;
      final titleMap = media['title'] is Map
          ? Map<String, dynamic>.from(media['title'] as Map)
          : const <String, dynamic>{};
      final titles = <String>[];
      for (final key in ['romaji', 'english', 'native']) {
        final t = titleMap[key];
        if (t is String && t.trim().isNotEmpty && !titles.contains(t.trim())) {
          titles.add(t.trim());
        }
      }
      final synonyms = media['synonyms'];
      if (synonyms is List) {
        for (final s in synonyms.take(8)) {
          if (s is String && s.trim().isNotEmpty && !titles.contains(s.trim())) {
            titles.add(s.trim());
          }
        }
      }
      if (titles.isEmpty) continue;
      final coverMap = media['coverImage'] is Map
          ? Map<String, dynamic>.from(media['coverImage'] as Map)
          : const <String, dynamic>{};
      final cover = coverMap['large'] as String?;
      final episodes = (media['episodes'] as num?)?.toInt();
      final nextAiring = media['nextAiringEpisode'] is Map
          ? ((media['nextAiringEpisode'] as Map)['episode'] as num?)?.toInt()
          : null;
      final count = episodes != null && episodes > 0
          ? episodes
          : (nextAiring != null && nextAiring > 1 ? nextAiring - 1 : null);
      final ref = HayaseRef(
        anilistId: id,
        titles: titles,
        episodeCount: count,
        format: '${media['format'] ?? ''}'.toUpperCase(),
        isAdult: isAdult,
        cover: cover,
      );
      out.add(
        MediaItem(
          id: EntityId('al:$id'),
          title: titles.first,
          englishTitle: titles.length > 1 ? titles[1] : null,
          cover: cover != null &&
                  Uri.tryParse(cover) != null &&
                  isPublicHttpsUrl(Uri.parse(cover))
              ? ImageUrl(cover)
              : null,
          url: WebUrl(ref.encode()),
          type: ProviderType.anime,
          sourceId: sourceId,
          malId: MalId.fromNullable((media['idMal'] as num?)?.toInt()),
          anilistId: AnilistId(id),
          isAdult: isAdult,
        ),
      );
    }
    return out;
  }

  List<Episode> _episodesFor(HayaseRef ref) {
    final count = ref.isMovie ? 1 : (ref.episodeCount ?? 1);
    final capped = count > maxEpisodes ? maxEpisodes : count;
    return [
      for (var i = 1; i <= capped; i++)
        Episode(
          id: EntityId('ep$i'),
          title: ref.isMovie ? 'Movie' : 'Episode $i',
          number: i.toDouble(),
          url: WebUrl(ref.withEpisode(i).encode()),
        ),
    ];
  }

  @override
  Future<MediaDetail> getDetail(
    WebUrl url, {
    String category = 'sub',
  }) async {
    final ref = HayaseRef.parse(url);
    return MediaDetail(
      id: EntityId('al:${ref.anilistId}'),
      title: ref.displayTitle.isEmpty ? extension.name : ref.displayTitle,
      englishTitle: ref.titles.length > 1 ? ref.titles[1] : null,
      cover: ref.cover != null &&
              Uri.tryParse(ref.cover!) != null &&
              isPublicHttpsUrl(Uri.parse(ref.cover!))
          ? ImageUrl(ref.cover!)
          : null,
      url: url,
      episodes: _episodesFor(ref),
      type: ProviderType.anime,
      sourceId: sourceId,
      isAdult: ref.isAdult,
    );
  }

  @override
  Future<List<Episode>> getEpisodes(
    WebUrl url, {
    String category = 'sub',
  }) async => _episodesFor(HayaseRef.parse(url));

  @override
  Future<List<VideoSource>> getVideoSources(
    EpisodeUrl episodeUrl, {
    bool fast = false,
  }) async {
    if (!_manager.torrentSupported) return const [];
    final profileId = _manager.currentProfileId;
    final ref = HayaseRef.parse(WebUrl(episodeUrl));
    final episode = ref.episode ?? 1;
    if (ref.isAdult && !(extension.isNsfw && _manager.nsfwAllowed)) {
      return const [];
    }
    final query = <String, dynamic>{
      'media': {
        'id': ref.anilistId,
        'title': {
          'romaji': ref.titles.isNotEmpty ? ref.titles[0] : '',
          'english': ref.titles.length > 1 ? ref.titles[1] : null,
          'native': ref.titles.length > 2 ? ref.titles[2] : null,
        },
        'synonyms': ref.titles.skip(3).toList(),
        'episodes': ref.episodeCount,
        'format': ref.format.isEmpty ? null : ref.format,
        'isAdult': ref.isAdult,
      },
      'anilistId': ref.anilistId,
      'titles': ref.titles,
      'episode': episode,
      if (ref.episodeCount != null) 'episodeCount': ref.episodeCount,
      'resolution': '',
      'exclusions': <String>[],
    };
    // Single-episode releases first; batch releases for the
    // same episode join them (the native engine selects this
    // episode's file). A movie asks `movie` only. One method
    // failing or unimplemented never sinks the other.
    final methods = ref.isMovie ? const ['movie'] : const ['single', 'batch'];
    final merged = <VideoSource>[];
    final seenUrls = <String>{};
    for (final method in methods) {
      final Object? raw;
      try {
        raw = await _manager.callExtension(
          repo,
          extension,
          method,
          [query, extension.optionDefaults],
          timeout: callTimeout,
          profileId: profileId,
        );
      } catch (_) {
        continue;
      }
      for (final source in hayaseVideoSources(
        raw,
        episode: episode,
        extensionName: extension.name,
        media: extension.media,
      )) {
        if (seenUrls.add(source.url)) merged.add(source);
        if (merged.length >= hayaseMaxResults) return merged;
      }
    }
    return merged;
  }
}
