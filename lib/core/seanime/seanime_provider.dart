import 'package:hutatsu/core/types/id_url_types.dart';

import '../models/episode.dart';
import '../models/home_section.dart';
import '../models/media_detail.dart';
import '../models/media_item.dart';
import '../models/page_content.dart';
import '../models/provider_info.dart';
import '../models/video_source.dart';
import '../network/public_https_url.dart';
import '../provider/base_provider.dart';
import '../provider/reading_provider.dart';
import 'seanime_manager.dart';
import 'seanime_marketplace.dart';
import 'seanime_ref.dart';
import 'seanime_stream_mapping.dart';

/// One enabled Seanime extension as a Hutatsu source.
///
/// Seanime providers have no catalogue of their own — the host
/// already knows the title from AniList — so [popular]/[getHome]
/// answer empty honestly and [search] is the catalogue entry
/// point, with a stub `media` object (id 0, the query as title):
/// a provider that depends on a real AniList id or synonyms may
/// answer empty, in isolation. Detail is synthesised from the
/// search result plus `findEpisodes`/`findChapters`; there is
/// no detail API to call.
class SeanimeProvider implements BaseProvider, ReadingProvider {
  SeanimeProvider({
    required SeanimeManager manager,
    required this.repo,
    required this.extension,
  }) : _manager = manager;

  static const int maxSearchResults = 100;
  static const int maxResultIdLength = 512;
  static const int maxResultTitleLength = 512;
  static const int maxEpisodes = 1000;
  static const int maxChapters = 2000;
  static const int maxServers = 5;
  static const Duration serverTimeout = Duration(seconds: 10);

  final SeanimeManager _manager;
  final SeanimeRepo repo;
  final SeanimeExtensionInfo extension;

  bool get _isManga => extension.type == SeanimeExtensionType.manga;

  @override
  SourceId get sourceId => seanimeSourceId(repo.tag, extension.id);

  @override
  String get displayName => extension.name;

  @override
  Future<ProviderInfo> getInfo() async => ProviderInfo(
    name: extension.name,
    lang: extension.lang.isEmpty ? 'en' : extension.lang.toLowerCase(),
    baseUrl: BaseUrl(extension.website ?? ''),
    // Parse already drops non-public-https icons; re-check here
    // so a directly constructed info cannot smuggle a LAN or
    // metadata URL into the image cache either.
    logo: extension.icon != null &&
            Uri.tryParse(extension.icon!) != null &&
            isPublicHttpsUrl(Uri.parse(extension.icon!))
        ? ImageUrl(extension.icon!)
        : null,
    type: _isManga ? ProviderType.manga : ProviderType.anime,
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

  String? _text(Object? raw) {
    if (raw is! String) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  @override
  Future<List<MediaItem>> search(
    String query,
    int page, {
    String category = '',
  }) async {
    if (page > 1 || query.trim().isEmpty) return const [];
    final profileId = _manager.currentProfileId;
    final Object? raw;
    if (_isManga) {
      raw = await _manager.callExtension(
        repo,
        extension,
        'search',
        [
          {'query': query},
        ],
        profileId: profileId,
      );
    } else {
      raw = await _manager.callExtension(repo, extension, 'search', [
        {
          'media': {
            'id': 0,
            'englishTitle': query,
            'romajiTitle': query,
            'synonyms': <String>[],
            'isAdult': false,
          },
          'query': query,
          'dub': category == 'dub',
        },
      ], profileId: profileId);
    }
    if (raw is! List) return const [];
    final out = <MediaItem>[];
    final seen = <String>{};
    for (final entry in raw) {
      if (out.length >= maxSearchResults) break;
      if (entry is! Map) continue;
      final id = _text(entry['id']);
      final rawTitle = _text(entry['title']);
      if (id == null ||
          id.length > maxResultIdLength ||
          rawTitle == null ||
          !seen.add(id)) {
        continue;
      }
      final title = rawTitle.length > maxResultTitleLength
          ? rawTitle.substring(0, maxResultTitleLength)
          : rawTitle;
      final subOrDub = _text(entry['subOrDub']) ?? '';
      final image = _text(entry['image']);
      final cover = image != null &&
              Uri.tryParse(image) != null &&
              isPublicHttpsUrl(Uri.parse(image))
          ? ImageUrl(image)
          : null;
      final ref = SeanimeRef(
        kind: SeanimeRefKind.title,
        id: id,
        title: title,
        subOrDub: subOrDub,
      );
      out.add(
        MediaItem(
          id: EntityId(id),
          title: title,
          cover: cover,
          url: WebUrl(ref.encode()),
          type: _isManga ? ProviderType.manga : ProviderType.anime,
          sourceId: sourceId,
          dubBadge: switch (subOrDub) {
            'dub' => 'DUB',
            'both' => 'SUB DUB',
            'sub' => 'SUB',
            _ => null,
          },
          isAdult: extension.isNsfw,
        ),
      );
    }
    return out;
  }

  Future<List<Episode>> _episodesFor(SeanimeRef ref, String profileId) async {
    final raw = await _manager.callExtension(
      repo,
      extension,
      'findEpisodes',
      [ref.id],
      profileId: profileId,
    );
    if (raw is! List) return const [];
    final out = <Episode>[];
    final seen = <String>{};
    for (final entry in raw) {
      if (out.length >= maxEpisodes) break;
      if (entry is! Map) continue;
      final id = _text(entry['id']);
      final number = entry['number'];
      if (id == null ||
          number is! num ||
          !number.isFinite ||
          number < 0 ||
          !seen.add(id)) {
        continue;
      }
      final episodeMap = <String, dynamic>{
        'id': id,
        'number': number,
        'url': _text(entry['url']) ?? '',
        if (_text(entry['title']) != null) 'title': _text(entry['title']),
      };
      final epRef = SeanimeRef(
        kind: SeanimeRefKind.episode,
        id: id,
        episode: episodeMap,
      );
      out.add(
        Episode(
          id: EntityId(id),
          title: _text(entry['title']) ??
              'Episode ${number == number.roundToDouble() ? number.toInt() : number}',
          number: number.toDouble(),
          url: WebUrl(epRef.encode()),
        ),
      );
    }
    return out;
  }

  Future<List<Episode>> _chaptersFor(SeanimeRef ref, String profileId) async {
    final raw = await _manager.callExtension(
      repo,
      extension,
      'findChapters',
      [ref.id],
      profileId: profileId,
    );
    if (raw is! List) return const [];
    final out = <Episode>[];
    final seen = <String>{};
    for (final entry in raw) {
      if (out.length >= maxChapters) break;
      if (entry is! Map) continue;
      final id = _text(entry['id']);
      if (id == null || !seen.add(id)) continue;
      final chapterRaw = entry['chapter'];
      final number = chapterRaw is num
          ? chapterRaw.toDouble()
          : chapterRaw is String
          ? double.tryParse(chapterRaw.trim())
          : null;
      if (number == null || !number.isFinite || number < 0) continue;
      final updatedAt = _text(entry['updatedAt']);
      final chRef = SeanimeRef(kind: SeanimeRefKind.chapter, id: id);
      out.add(
        Episode(
          id: EntityId(id),
          title: _text(entry['title']) ??
              'Chapter ${number == number.roundToDouble() ? number.toInt() : number}',
          number: number,
          url: WebUrl(chRef.encode()),
          date: updatedAt,
          scanlator: _text(entry['scanlator']),
          rating: entry['rating'] is num
              ? (entry['rating'] as num).toDouble()
              : null,
        ),
      );
    }
    return out;
  }

  @override
  Future<MediaDetail> getDetail(
    WebUrl url, {
    String category = 'sub',
  }) async {
    final profileId = _manager.currentProfileId;
    final ref = SeanimeRef.parse(url);
    final episodes = _isManga
        ? await _chaptersFor(ref, profileId)
        : await _episodesFor(ref, profileId);
    return MediaDetail(
      id: EntityId(ref.id),
      title: ref.title.isEmpty ? extension.name : ref.title,
      url: url,
      episodes: episodes,
      type: _isManga ? ProviderType.manga : ProviderType.anime,
      sourceId: sourceId,
    );
  }

  @override
  Future<List<Episode>> getEpisodes(
    WebUrl url, {
    String category = 'sub',
  }) async {
    final profileId = _manager.currentProfileId;
    final ref = SeanimeRef.parse(url);
    return _isManga
        ? _chaptersFor(ref, profileId)
        : _episodesFor(ref, profileId);
  }

  Future<List<String>> _servers(String profileId) async {
    try {
      final raw = await _manager.callExtension(
        repo,
        extension,
        'getSettings',
        const [],
        timeout: serverTimeout,
        profileId: profileId,
      );
      if (raw is Map && raw['episodeServers'] is List) {
        final servers = <String>[];
        for (final entry in raw['episodeServers'] as List) {
          final name = _text(entry);
          if (name != null && !servers.contains(name)) servers.add(name);
          if (servers.length >= maxServers) break;
        }
        if (servers.isNotEmpty) return servers;
      }
    } catch (_) {
      // A broken getSettings must not block playback: the
      // contract's default server is the honest fallback.
    }
    return const ['default'];
  }

  @override
  Future<List<VideoSource>> getVideoSources(
    EpisodeUrl episodeUrl, {
    bool fast = false,
  }) async {
    if (_isManga) return const [];
    // One capture for the whole operation: the server list and
    // every findEpisodeServer leg belong to the same profile,
    // even if the active profile flips between legs.
    final profileId = _manager.currentProfileId;
    final ref = SeanimeRef.parse(WebUrl(episodeUrl));
    final episode = ref.episode ??
        <String, dynamic>{'id': ref.id, 'number': 0, 'url': ''};
    final servers = fast ? const ['default'] : await _servers(profileId);
    final out = <VideoSource>[];
    final seen = <String>{};
    for (final server in servers) {
      final Object? raw;
      try {
        raw = await _manager.callExtension(
          repo,
          extension,
          'findEpisodeServer',
          [episode, server],
          timeout: serverTimeout,
          profileId: profileId,
        );
      } catch (_) {
        // One server failing must not sink the others.
        continue;
      }
      for (final source in seanimeVideoSources(server, raw)) {
        if (seen.add(source.url)) out.add(source);
        if (out.length >= seanimeMaxStreams) return out;
      }
    }
    return out;
  }

  @override
  Future<List<PageImage>> getPages(ChapterUrl chapterUrl) async {
    if (!_isManga) return const [];
    final profileId = _manager.currentProfileId;
    final ref = SeanimeRef.parse(WebUrl(chapterUrl));
    final raw = await _manager.callExtension(
      repo,
      extension,
      'findChapterPages',
      [ref.id],
      profileId: profileId,
    );
    return seanimePageImages(raw);
  }

  @override
  Future<ChapterText> getText(ChapterUrl chapterUrl) async =>
      const ChapterText(html: '');
}
