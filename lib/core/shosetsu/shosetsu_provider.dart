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
import 'shosetsu_html.dart';
import 'shosetsu_index.dart';
import 'shosetsu_manager.dart';
import 'shosetsu_repo_url.dart';

/// One enabled Shosetsu extension as a Hutatsu novel source.
///
/// Built from stored index metadata only — the Lua engine loads
/// lazily on the first real call. Novel/chapter links are
/// opaque to the host (relative, shrunk, or full URLs), so they
/// ride inside a `shos://ref` envelope together with the title
/// and cover the listing showed; the raw link is handed back to
/// the extension verbatim (after `expandURL` when it defines
/// one). Covers must be public-https, resolved against the
/// extension's declared `baseURL` once known; http/private
/// covers are dropped, never fetched.
class ShosetsuProvider implements BaseProvider, ReadingProvider {
  ShosetsuProvider({
    required ShosetsuManager manager,
    required this.repo,
    required this.script,
  }) : _manager = manager;

  static const int maxResults = 100;
  static const int maxChapters = 2000;
  static const int maxLinkLength = 4096;
  static const int maxTitleLength = 512;

  final ShosetsuManager _manager;
  final ShosetsuRepo repo;
  final ShosetsuScriptInfo script;

  @override
  SourceId get sourceId => SourceId(shosetsuSourceId(repo.tag, script.id));

  @override
  String get displayName => script.name;

  Map<String, dynamic>? get _meta =>
      _manager.metadataFor(repo.key, script.id);

  String get _baseUrl {
    final declared = '${_meta?['baseURL'] ?? ''}'.trim();
    return declared;
  }

  bool get _hasSearch => _meta?['hasSearch'] != false;

  String get _chapterType =>
      '${_meta?['chapterType'] ?? 'STRING'}'.toUpperCase();

  int get _startIndex {
    final raw = _meta?['startIndex'];
    return raw is num ? raw.toInt() : 1;
  }

  @override
  Future<ProviderInfo> getInfo() async => ProviderInfo(
    name: script.name,
    lang: script.lang == 'all' || script.lang.isEmpty
        ? 'en'
        : script.lang.toLowerCase(),
    baseUrl: BaseUrl(_baseUrl),
    logo: script.imageUrl == null ? null : ImageUrl(script.imageUrl!),
    type: ProviderType.novel,
    version: script.version.isEmpty ? '1.0.0' : script.version,
  );

  String? _text(Object? raw) {
    if (raw is num) return '$raw';
    if (raw is! String) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  String _clip(String value) => value.length > maxTitleLength
      ? value.substring(0, maxTitleLength)
      : value;

  ImageUrl? _cover(Object? raw) {
    final value = _text(raw);
    if (value == null) return null;
    var uri = Uri.tryParse(value);
    if (uri != null && !uri.hasScheme && _baseUrl.isNotEmpty) {
      uri = Uri.tryParse(_baseUrl)?.resolve(value);
    }
    if (uri == null || !isPublicHttpsUrl(uri)) return null;
    return ImageUrl(uri.toString());
  }

  String _ref({
    required String kind,
    required String link,
    String title = '',
    String cover = '',
  }) {
    final query = <String, String>{
      'v': '1',
      'k': kind,
      'id': link,
      if (title.isNotEmpty) 't': title,
      if (cover.isNotEmpty) 'c': cover,
    };
    return 'shos://ref?${Uri(queryParameters: query).query}';
  }

  ({String kind, String link, String title, String cover})? _parseRef(
    String url,
  ) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'shos' || uri.host != 'ref') {
      return null;
    }
    final params = uri.queryParameters;
    final kind = params['k'] ?? '';
    final link = params['id'] ?? '';
    if (params['v'] != '1' ||
        (kind != 'novel' && kind != 'chapter') ||
        link.isEmpty) {
      return null;
    }
    return (
      kind: kind,
      link: link,
      title: params['t'] ?? '',
      cover: params['c'] ?? '',
    );
  }

  static bool isRef(String url) => url.startsWith('shos://ref?');

  List<MediaItem> _items(Object? raw) {
    if (raw is! List) return const [];
    final out = <MediaItem>[];
    final seen = <String>{};
    for (final entry in raw) {
      if (out.length >= maxResults) break;
      if (entry is! Map) continue;
      final title = _text(entry['title'] ?? entry['name']);
      final link = _text(entry['link'] ?? entry['url'] ?? entry['id']);
      if (title == null ||
          link == null ||
          link.length > maxLinkLength ||
          !seen.add(link)) {
        continue;
      }
      final cover = _cover(
        entry['imageURL'] ?? entry['cover'] ?? entry['image'],
      );
      out.add(
        MediaItem(
          id: EntityId(link),
          title: _clip(title),
          cover: cover,
          url: WebUrl(
            _ref(
              kind: 'novel',
              link: link,
              title: _clip(title),
              cover: cover?.toString() ?? '',
            ),
          ),
          type: ProviderType.novel,
          sourceId: sourceId,
          isAdult: script.isNsfw,
        ),
      );
    }
    return out;
  }

  Future<List<MediaItem>> _listing(int page) async {
    final profileId = _manager.currentProfileId;
    final raw = await _manager.callExtension(repo, script, 'listing', [
      0,
      page < 1 ? 1 : page,
    ], profileId: profileId);
    return _items(raw);
  }

  @override
  Future<List<MediaItem>> popular({
    String category = 'sub',
    int dateRange = 7,
    int page = 1,
  }) async {
    try {
      return await _listing(page);
    } catch (_) {
      // A broken listing answers empty in isolation, like every
      // other provider's popular feed.
      return const [];
    }
  }

  @override
  Future<List<HomeSection>?> getHome({String category = 'sub'}) async {
    final List<MediaItem> items;
    try {
      items = await _listing(1);
    } catch (_) {
      return null;
    }
    if (items.isEmpty) return null;
    final listings = _meta?['listings'];
    var title = script.name;
    if (listings is List && listings.isNotEmpty && listings.first is Map) {
      final name = _text((listings.first as Map)['name']);
      if (name != null) title = name;
    }
    return [
      HomeSection(
        title: title,
        items: items,
        more: BrowseMore(sourceId: sourceId, kind: 'shos_popular'),
      ),
    ];
  }

  @override
  Future<List<MediaItem>> search(
    String query,
    int page, {
    String category = '',
  }) async {
    if (query.trim().isEmpty || !_hasSearch) return const [];
    final profileId = _manager.currentProfileId;
    final raw = await _manager.callExtension(repo, script, 'search', [
      query.trim(),
      page < 1 ? 1 : page,
    ], profileId: profileId);
    return _items(raw);
  }

  List<String> _stringList(Object? raw) {
    if (raw is String) {
      return [
        for (final part in raw.split(','))
          if (part.trim().isNotEmpty) _clip(part.trim()),
      ];
    }
    if (raw is List) {
      return [
        for (final entry in raw)
          if (_text(entry) != null) _clip(_text(entry)!),
      ];
    }
    return const [];
  }

  MediaStatus _status(Object? raw) {
    if (raw is num) {
      return switch (raw.toInt()) {
        1 => MediaStatus.ongoing,
        2 => MediaStatus.completed,
        3 => MediaStatus.hiatus,
        4 => MediaStatus.cancelled,
        _ => MediaStatus.unknown,
      };
    }
    final text = _text(raw)?.toLowerCase() ?? '';
    if (text.contains('ongoing') || text.contains('publishing')) {
      return MediaStatus.ongoing;
    }
    if (text.contains('completed') || text.contains('complete')) {
      return MediaStatus.completed;
    }
    if (text.contains('hiatus') || text.contains('paused')) {
      return MediaStatus.hiatus;
    }
    if (text.contains('dropped') || text.contains('cancel')) {
      return MediaStatus.cancelled;
    }
    return MediaStatus.unknown;
  }

  List<Episode> _chapters(Object? raw) {
    if (raw is! List) return const [];
    final out = <Episode>[];
    final seen = <String>{};
    for (final entry in raw) {
      if (out.length >= maxChapters) break;
      if (entry is! Map) continue;
      final link = _text(entry['link'] ?? entry['url'] ?? entry['id']);
      if (link == null ||
          link.length > maxLinkLength ||
          !seen.add(link)) {
        continue;
      }
      final index = out.length;
      final order = entry['order'] ?? entry['number'] ?? entry['release'];
      final number = order is num
          ? order.toDouble()
          : order is String
          ? double.tryParse(order.trim())
          : null;
      final resolvedNumber =
          (number != null && number.isFinite && number >= 0)
          ? number
          : (index + _startIndex).toDouble();
      final title =
          _text(entry['title'] ?? entry['name']) ??
          'Chapter ${resolvedNumber == resolvedNumber.roundToDouble() ? resolvedNumber.toInt() : resolvedNumber}';
      out.add(
        Episode(
          id: EntityId(link),
          title: _clip(title),
          number: resolvedNumber,
          url: WebUrl(_ref(kind: 'chapter', link: link, title: _clip(title))),
        ),
      );
    }
    return out;
  }

  Future<String> _expand(String link, int type, String profileId) async {
    try {
      final raw = await _manager.callExtension(repo, script, 'expandURL', [
        link,
        type,
      ], profileId: profileId);
      final expanded = _text(raw);
      if (expanded != null && expanded.length <= maxLinkLength) {
        return expanded;
      }
    } catch (_) {
      // expandURL is optional sugar; the raw link is the
      // honest fallback.
    }
    return link;
  }

  Future<({Map<dynamic, dynamic>? info, List<Episode> chapters})>
  _parseNovel(String link, String profileId) async {
    final expanded = await _expand(link, 1, profileId);
    final raw = await _manager.callExtension(repo, script, 'parseNovel', [
      expanded,
      true,
    ], profileId: profileId);
    if (raw is! Map) return (info: null, chapters: const <Episode>[]);
    return (info: raw, chapters: _chapters(raw['chapters']));
  }

  @override
  Future<MediaDetail> getDetail(
    WebUrl url, {
    String category = 'sub',
  }) async {
    final profileId = _manager.currentProfileId;
    final ref = _parseRef(url);
    final link = ref?.link ?? url;
    final fallbackTitle = (ref?.title.isNotEmpty ?? false)
        ? ref!.title
        : script.name;
    try {
      final parsed = await _parseNovel(link, profileId);
      final info = parsed.info;
      if (info == null) {
        return MediaDetail(
          id: EntityId(link),
          title: fallbackTitle,
          url: url,
          cover: _cover(ref?.cover),
          episodes: const [],
          type: ProviderType.novel,
          sourceId: sourceId,
          isAdult: script.isNsfw,
        );
      }
      return MediaDetail(
        id: EntityId(link),
        title: _clip(
          _text(info['title'] ?? info['name']) ?? fallbackTitle,
        ),
        url: url,
        cover:
            _cover(info['imageURL'] ?? info['cover'] ?? info['image']) ??
            _cover(ref?.cover),
        description: _text(info['description'] ?? info['summary']),
        status: _status(info['status']),
        genres: _stringList(info['genres'] ?? info['tags']),
        studios: _stringList(info['authors'] ?? info['author']),
        episodes: parsed.chapters,
        type: ProviderType.novel,
        sourceId: sourceId,
        isAdult: script.isNsfw,
      );
    } catch (_) {
      // Detail failure keeps the listing's title/cover with no
      // chapters — an honest empty, not a crash.
      return MediaDetail(
        id: EntityId(link),
        title: fallbackTitle,
        url: url,
        cover: _cover(ref?.cover),
        episodes: const [],
        type: ProviderType.novel,
        sourceId: sourceId,
        isAdult: script.isNsfw,
      );
    }
  }

  @override
  Future<List<Episode>> getEpisodes(
    WebUrl url, {
    String category = 'sub',
  }) async {
    final profileId = _manager.currentProfileId;
    final ref = _parseRef(url);
    final parsed = await _parseNovel(ref?.link ?? url, profileId);
    return parsed.chapters;
  }

  @override
  Future<List<VideoSource>> getVideoSources(
    EpisodeUrl episodeUrl, {
    bool fast = false,
  }) async => const [];

  @override
  Future<List<PageImage>> getPages(ChapterUrl chapterUrl) async {
    throw UnsupportedError('Shosetsu sources serve novel text, not pages.');
  }

  @override
  Future<ChapterText> getText(ChapterUrl chapterUrl) async {
    final profileId = _manager.currentProfileId;
    final ref = _parseRef(chapterUrl);
    final link = ref?.link ?? chapterUrl;
    final expanded = await _expand(link, 2, profileId);
    // Failure throws: a failed chapter is not an empty chapter.
    final raw = await _manager.callExtension(repo, script, 'getPassage', [
      expanded,
    ], profileId: profileId);
    if (raw is! String) {
      throw StateError('Shosetsu extension returned no chapter text.');
    }
    final html = _chapterType == 'HTML'
        ? sanitizeShosetsuChapterHtml(raw)
        : shosetsuPlainTextToHtml(raw);
    return ChapterText(html: html, title: ref?.title);
  }
}
