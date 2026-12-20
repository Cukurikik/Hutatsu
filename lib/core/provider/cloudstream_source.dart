import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';


import '../platform/platform_info.dart';
import '../models/episode.dart';
import '../models/home_section.dart';
import '../models/media_detail.dart';
import '../models/media_extras.dart';
import '../models/media_item.dart';
import '../models/search_quality.dart';
import '../models/provider_info.dart';
import '../models/video_source.dart';
import 'base_provider.dart';
import 'link_patience.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/null_if_empty.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'cloudstream_channel.dart';

/// CloudStream source types that map to the [ProviderType.anime] bucket.
/// Everything else (Movie, TvSeries, AsianDrama, etc.) is treated as
/// [ProviderType.movie] — the catalog's non-anime value.
const Set<String> _kAnimeTypes = {'Anime', 'AnimeMovie', 'OVA'};

/// Maps a CloudStream type string to the app's [ProviderType]. Returns null
/// when there's no usable hint so callers can fall back to a per-source default.
ProviderType? _typeFromCsType(String? csType) {
  if (csType == null || csType.isEmpty) return null;
  return _kAnimeTypes.contains(csType)
      ? ProviderType.anime
      : ProviderType.movie;
}

/// A single installed CloudStream source, adapted to the app's [BaseProvider]
/// contract so it routes through [SourceRepository] exactly like a JS provider.
///
/// Identified by `cs:<name>` where `<name>` is the CloudStream source name with
/// NO prefix — the native side keys plugins by that bare name, so every channel
/// call passes [name] (not [sourceId]).
/// CloudStream's `Qualities.Unknown.value` — the sentinel an extractor sets
/// when it could not determine a resolution.
const int _csQualityUnknown = 400;

class CloudStreamProvider implements BaseProvider {
  CloudStreamProvider({
    required this.name,
    required this.lang,
    required this.types,
    this.sourcePlugin,
    this.disambiguate = false,
    this.repoLabel,
    this.mainUrl = const WebUrl(''),
    PlatformInfo? platform,
  }) : _platform = platform ?? PlatformInfo.system();

  final PlatformInfo _platform;

  /// The bare CloudStream source name (no `cs:` prefix).
  final String name;
  final String lang;
  final List<String> types;

  /// The plugin's own site (`MainAPI.mainUrl`), e.g. `https://example.com`.
  /// Empty when the plugin genuinely doesn't declare one — [SourceRepository.
  /// baseUrlFor] treats that the same as any other sourceless id (Cloudflare
  /// solve / open-in-browser stay hidden rather than offering a dead control).
  /// Unlike Mihon/Aniyomi, CS item urls are already absolute, so this is
  /// display/action-only — never prepended to an item url.
  final WebUrl mainUrl;

  /// The `.cs3` file id (`internalName@version`) that registered this source.
  /// Used to group it under (and delete it with) its repo. Null for sources
  /// loaded by an older build that didn't stamp it.
  final String? sourcePlugin;

  /// True when ANOTHER installed source shares this [name] (e.g. two "MovieBox"
  /// forks from different repos). Such a source identifies itself by its unique
  /// `.cs3` file id instead of its name, so the two don't collapse into one
  /// entry (install/uninstall/enable one without touching the other).
  final bool disambiguate;

  /// A short repo label shown after the name to tell same-named sources apart
  /// (e.g. "MovieBox (cncverse)"). Null → fall back to the file tag.
  final String? repoLabel;

  /// Delimiter joining the `.cs3` file id and the source name in [hostKey]. A
  /// control char that can't appear in a plugin file id or a source name, so the
  /// native host can split it back apart unambiguously.
  static const String keySep = '\u0001';

  /// The key the native host resolves a call against. A "bundle" plugin
  /// registers SEVERAL sources under ONE `.cs3` file id, so the file id alone is
  /// ambiguous — we send `"<fileId><name>"` and the host matches BOTH,
  /// landing on the exact source. Sources with no file id (unique `cs:<name>`
  /// sources) fall back to the bare name, which the host still accepts.
  String get hostKey => (sourcePlugin != null && sourcePlugin!.isNotEmpty)
      ? '${sourcePlugin!}$keySep$name'
      : name;

  bool get isNsfw => types.any((t) => t.toUpperCase() == 'NSFW');

  @override
  SourceId get sourceId =>
      SourceId((disambiguate && sourcePlugin != null && sourcePlugin!.isNotEmpty)
      ? 'cs:${sourcePlugin!}'
      : 'cs:$name');

  @override
  String get displayName {
    final base = _prettyName(name);
    return disambiguate
        ? '$base (${repoLabel ?? sourcePlugin!.split('@').last})'
        : base;
  }

  /// A readable label for [n]. Some plugins (e.g. StremioX) register an added
  /// addon as a source named with whatever went in its "name" field — and users
  /// often paste the addon's full URL there, which makes a giant unusable label
  /// in the picker. Show just the host for a URL-like name. Identity ([sourceId])
  /// still uses the raw [name], so this is display-only.
  static String _prettyName(String n) {
    if (n.startsWith('http://') || n.startsWith('https://')) {
      try {
        final host = Uri.parse(n).host;
        if (host.isNotEmpty) return host;
      } catch (_) {}
    }
    return n;
  }

  /// Whether ANY of this source's advertised types is anime; drives the
  /// provider-level [ProviderType] and the default for items without a type.
  ProviderType get _providerType => types.any(_kAnimeTypes.contains)
      ? ProviderType.anime
      : ProviderType.movie;

  /// Public type accessor (anime vs movie/series) for UI bucketing — e.g. the
  /// home source switcher.
  ProviderType get providerType => _providerType;

  /// Item-level type. An anime-ONLY source (every advertised type is anime)
  /// serves nothing but anime, so a coarse per-item TvType — many plugins tag
  /// anime as "TvSeries"/"Movie" — must not downgrade it to movie. Mixed and
  /// non-anime sources keep the existing per-item hint (falling back to the
  /// source default), so their behaviour is unchanged.
  ProviderType itemType(String? csType) {
    if (types.isNotEmpty && types.every(_kAnimeTypes.contains)) {
      return ProviderType.anime;
    }
    return _typeFromCsType(csType) ?? _providerType;
  }

  @override
  Future<ProviderInfo> getInfo() async => ProviderInfo(
    name: name,
    lang: lang,
    baseUrl: BaseUrl(mainUrl),
    type: _providerType,
  );

  @override
  Future<List<MediaItem>> search(
    String query,
    int page, {
    String category = '',
  }) async {
    if (!_platform.isAndroid) return const [];
    try {
      final raw = await csChannel.invokeMethod<List<dynamic>>('search', {
        'name': hostKey,
        'query': query,
      });
      return (raw ?? const []).map(_mediaItemFromMap).toList();
    } catch (e) {
      ErrorReporting.debug('[cloudstream] search failed for $name: $e');
      return const [];
    }
  }

  /// Status-reporting search for the source-health feature. The plain [search]
  /// above swallows errors to `[]`, so a caller can't tell a timed-out / broken
  /// source from an honest empty result. This routes to the native `searchStatus`
  /// handler, which returns `{items, error?}` — `error` is "timeout" / "missing"
  /// / a message when the source failed, absent when it responded (even with 0
  /// hits). The CF solver stays suppressed natively (searchDepth), like search.
  /// Throws on a hard channel failure so callers record it as an error.
  Future<({List<MediaItem> items, String? error})> searchWithStatus(
    String query,
  ) async {
    if (!_platform.isAndroid) return (items: const <MediaItem>[], error: null);
    final raw = await csChannel.invokeMethod<Map<dynamic, dynamic>>(
      'searchStatus',
      {'name': hostKey, 'query': query},
    );
    final m = _asMap(raw);
    final items =
        (m['items'] as List?)?.map(_mediaItemFromMap).toList() ??
        const <MediaItem>[];
    final error = (m['error'] as String?)?.isNotEmpty == true
        ? m['error'] as String
        : null;
    return (items: items, error: error);
  }

  @override
  Future<MediaDetail> getDetail(WebUrl url, {String category = 'sub'}) async {
    if (!_platform.isAndroid) {
      return MediaDetail(
        id: EntityId(url),
        title: '',
        url: url,
        type: _providerType,
        sourceId: sourceId,
      );
    }
    final raw = await csChannel.invokeMethod<Map<dynamic, dynamic>>('load', {
      'name': hostKey,
      'url': url,
      // Anime sources key episodes by Sub/Dub; the native side returns the
      // requested category's list (the Sub/Dub toggle re-fetches with 'dub').
      'category': category,
    });
    final m = _asMap(raw);
    final episodesRaw = m['episodes'];
    final episodes = <Episode>[];
    if (episodesRaw is List) {
      for (final e in episodesRaw) {
        episodes.add(_episodeFromMap(_asMap(e)));
      }
    }
    final csType = m['type'] as String?;
    final ids = _parseSyncIds(m['syncData']);
    return MediaDetail(
      id: EntityId((m['url'] ?? url).toString()),
      title: (m['name'] ?? '').toString(),
      cover: (ImageUrl.fromNullable(m['posterUrl'] as String?)),
      url: WebUrl((m['url'] ?? url).toString()),
      description: (m['plot'] as String?),
      episodes: episodes,
      year: (m['year'] as num?)?.toInt().toString(),
      type: itemType(csType),
      sourceId: sourceId,
      isLive: csType == 'Live' || m['live'] == true,
      // Sub/Dub episode counts → drive the app's Sub/Dub toggle (download +
      // player). Both are reported regardless of the requested category.
      subCount: (m['subCount'] as num?)?.toInt(),
      dubCount: (m['dubCount'] as num?)?.toInt(),
      // Ids drive tracker sync (AniList/MAL/Simkl) + id-based Cast/Relations.
      malId: ids.malId,
      tmdbId: ids.tmdbId,
      tmdbIsTv: _csTypeIsTv(csType),
      imdbId: ids.imdbId,
      // Cast/Relations straight from the provider (works without ids).
      castMembers: _castFrom(m['actors']),
      relations: _relationsFrom(m['recommendations']),
    );
  }

  /// Extracts the ids a CloudStream provider stamped into `syncData`. Keys vary
  /// by version (e.g. `mal`, `anilist`, `imdb`, `tmdb`), so match by substring.
  ({MalId? malId, TmdbId? tmdbId, ImdbId? imdbId}) _parseSyncIds(dynamic raw) {
    MalId? malId;
    TmdbId? tmdbId;
    ImdbId? imdbId;
    if (raw is Map) {
      raw.forEach((k, v) {
        final key = k.toString().toLowerCase();
        final val = v?.toString() ?? '';
        if (val.isEmpty) return;
        if (key.contains('imdb')) {
          imdbId = ImdbId(val);
        } else if (key.contains('tmdb')) {
          tmdbId = TmdbId.fromNullable(int.tryParse(val) ?? tmdbId);
        } else if (key.contains('anilist')) {
          // No anilist-id field on MediaDetail; AniList sync keys off malId.
        } else if (key.contains('mal')) {
          malId = MalId.fromNullable(int.tryParse(val) ?? malId);
        }
      });
    }
    return (malId: malId, tmdbId: tmdbId, imdbId: imdbId);
  }

  /// True for CloudStream types that map to TMDB's `tv` namespace (series),
  /// false for movies — picks the right Simkl/TMDB lookup for [MediaDetail].
  bool _csTypeIsTv(String? csType) => switch (csType) {
    'Movie' || 'AnimeMovie' || 'Torrent' => false,
    _ => true, // TvSeries, Anime, OVA, Cartoon, AsianDrama, Documentary…
  };

  List<CastMember> _castFrom(dynamic raw) {
    if (raw is! List) return const [];
    final out = <CastMember>[];
    for (final a in raw) {
      final am = _asMap(a);
      final name = (am['name'] ?? '').toString();
      if (name.isEmpty) continue;
      out.add(
        CastMember(
          name: name,
          role: (am['role'] as String?)?.isNotEmpty == true
              ? am['role'] as String
              : null,
          photo: (am['image'] as String?)?.isNotEmpty == true
              ? am['image'] as String
              : null,
        ),
      );
    }
    return out;
  }

  List<MediaRelation> _relationsFrom(dynamic raw) {
    if (raw is! List) return const [];
    final out = <MediaRelation>[];
    for (final r in raw) {
      final rm = _asMap(r);
      final title = (rm['name'] ?? '').toString();
      if (title.isEmpty) continue;
      out.add(
        MediaRelation(
          title: title,
          cover: (ImageUrl.fromNullable(rm['posterUrl'] as String?)),
          relation: 'Recommended',
        ),
      );
    }
    return out;
  }

  @override
  Future<List<Episode>> getEpisodes(
    WebUrl url, {
    String category = 'sub',
  }) async {
    final detail = await getDetail(url, category: category);
    return detail.episodes;
  }

  @override
  Future<List<VideoSource>> getVideoSources(
    EpisodeUrl episodeUrl, {
    bool fast = false,
  }) async {
    if (!_platform.isAndroid) return const [];
    final key = '$hostKey|$episodeUrl';
    _inFlightLinks.add(key);
    try {
      final raw = await csChannel.invokeMethod<Map<dynamic, dynamic>>(
        'loadLinks',
        {'name': hostKey, 'data': episodeUrl, 'fast': fast},
      );
      final first = _sourcesFromResult(raw);
      // A fast call stops waiting after a few seconds natively, but the resolve
      // keeps running. A slow source (XD Movies needs ~30s: a session per link,
      // with retries) then looked like "0 links" and was written off while its
      // links were still on the way. Keep reading the running resolve until a
      // link lands or it finishes. Only for a source the viewer picked (see
      // [patientLinksKey]); the caller's own time budget bounds the wait.
      final patient = Zone.current[patientLinksKey] == true;
      if (fast && patient && first.isEmpty && _asMap(raw)['done'] == false) {
        for (var i = 0; i < 150; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 400));
          final polled = await pollVideoSources(episodeUrl);
          if (polled.sources.isNotEmpty || polled.done) return polled.sources;
        }
      }
      return first;
    } finally {
      _inFlightLinks.remove(key);
    }
  }

  /// Hunts this provider started that haven't answered yet. The viewer walking
  /// away (back during "Finding…") cancels them natively — otherwise dead
  /// servers hold pool threads to their cap long after the screen is gone.
  static final Set<String> _inFlightLinks = {};

  /// Tells native to drop every in-flight links hunt. Best-effort and
  /// idempotent: unknown/finished keys are a no-op there, and a hunt that
  /// answers between the send and the cancel simply resolves normally.
  static Future<void> cancelInFlightLinks({PlatformInfo? platform}) async {
    if (!((platform ?? PlatformInfo.system()).isAndroid) || _inFlightLinks.isEmpty) {
      return;
    }
    final keys = _inFlightLinks.toList();
    _inFlightLinks.clear();
    for (final key in keys) {
      final sep = key.indexOf('|');
      if (sep <= 0) continue;
      try {
        await csChannel.invokeMethod('cancelLinks', {
          'name': key.substring(0, sep),
          'data': key.substring(sep + 1),
        });
      } catch (_) {
        // Best-effort: a failed cancel just lets that hunt run its cap out.
      }
    }
  }

  /// The links resolved so far for [episodeUrl], plus whether more may still
  /// arrive.
  ///
  /// A fast [getVideoSources] returns on the first usable link, but the resolve
  /// keeps running natively instead of being cancelled — so mirrors that need an
  /// extra round-trip (whole quality tiers, on some providers) land shortly
  /// after playback has already started. This reads that growing set. Purely a
  /// read: it never starts a resolve, so calling it is cheap and safe to repeat.
  Future<({List<VideoSource> sources, bool done})> pollVideoSources(
    EpisodeUrl episodeUrl,
  ) async {
    if (!_platform.isAndroid) {
      return (sources: const <VideoSource>[], done: true);
    }
    final raw = await csChannel.invokeMethod<Map<dynamic, dynamic>>(
      'pollLinks',
      {'name': hostKey, 'data': episodeUrl},
    );
    return (
      sources: _sourcesFromResult(raw),
      // Absent/!=false means "assume finished", so an older native side that
      // doesn't send the flag simply stops the polling instead of looping.
      done: _asMap(raw)['done'] != false,
    );
  }

  /// True when [url] is an address mpv (or the native players) can open:
  /// http(s), magnet, torrent file, local file. Rejects junk bodies plugins
  /// sometimes return instead of a link (e.g. the literal "Ok").
  static bool _isPlayableUrl(WebUrl url) {
    final lower = url.toLowerCase();
    return lower.startsWith('http://') ||
        lower.startsWith('https://') ||
        lower.startsWith('magnet:') ||
        lower.startsWith('file:') ||
        lower.endsWith('.torrent');
  }

  /// Maps a native links payload into [VideoSource]s. Shared by the one-shot
  /// resolve and the poll above so the two can never drift apart.
  @visibleForTesting
  List<VideoSource> sourcesFromResult(Object? raw) => _sourcesFromResult(raw);

  List<VideoSource> _sourcesFromResult(Object? raw) {
    final m = _asMap(raw);

    // Subtitles are shared across every stream for this episode.
    final subtitles = <Subtitle>[];
    final subsRaw = m['subtitles'];
    if (subsRaw is List) {
      for (final s in subsRaw) {
        final sm = _asMap(s);
        final subUrl = (sm['url'] ?? '').toString();
        if (subUrl.isEmpty) continue;
        subtitles.add(
          Subtitle(url: WebUrl(subUrl), lang: (sm['lang'] ?? '').toString()),
        );
      }
    }

    final sources = <VideoSource>[];
    final srcRaw = m['sources'];
    if (srcRaw is List) {
      for (final s in srcRaw) {
        final sm = _asMap(s);
        final streamUrl = (sm['url'] ?? '').toString();
        if (streamUrl.isEmpty) continue;
        // A plugin sometimes answers with a junk body ("Ok") instead of a
        // link. Only real addresses pass — bare words would otherwise ride all
        // the way to mpv ("No host specified in URI Ok") and stall playback.
        if (!_isPlayableUrl(WebUrl(streamUrl))) continue;
        // Torrents / magnet links now stream via the native engine (Phase 1),
        // so keep them — tagged as torrent so the player routes them there.
        final lower = streamUrl.toLowerCase();
        final isTorrent =
            lower.startsWith('magnet:') || lower.endsWith('.torrent');

        final quality = (sm['quality'] as num?)?.toInt() ?? 0;
        final isM3u8 = sm['isM3u8'] == true;
        var referer = (sm['referer'] ?? '').toString();
        // Some Cloudflare-fronted CDNs (e.g. mewstream/nekostream behind the
        // MegaPlay/Vidtube embeds) run a WAF rule that 403s a bare-origin
        // Referer ("https://host") but serves 200 for the "https://host/" a
        // real browser always sends. Normalize a scheme+host-only Referer to
        // include that trailing slash so these HLS streams play. Harmless for
        // every other source (servers treat the two forms identically).
        if (RegExp(r'^https?://[^/]+$').hasMatch(referer)) {
          referer = '$referer/';
        }
        final headers = <String, String>{};
        final rawHeaders = sm['headers'];
        if (rawHeaders is Map) {
          rawHeaders.forEach((k, v) => headers['$k'] = '$v');
        }
        if (referer.isNotEmpty) headers['Referer'] = referer;

        // ClearKey DRM (CNC/PlayzTV live channels): mpv can't decrypt these, so
        // carry the key id/key through and let the player route them to the
        // native ExoPlayer. Empty/absent for every ordinary source.
        final drmKid = (sm['drmKid'] as String?)?.trim();
        final drmKey = (sm['drmKey'] as String?)?.trim();

        sources.add(
          VideoSource(
            url: WebUrl(streamUrl),
            // 0 is CloudStream's "Auto"; 400 is its `Qualities.Unknown`,
            // which CloudStream's own UI renders as blank. Passing 400 through
            // invented a "400p" that no stream has, and it then sorted as if it
            // sat between 360p and 480p.
            quality: switch (quality) {
              0 => 'auto',
              _csQualityUnknown => null,
              _ => '${quality}p',
            },
            label: (sm['name'] as String?),
            container: isTorrent
                ? SourceContainer.torrent
                : (isM3u8 ? SourceContainer.hls : SourceContainer.mp4),
            // A magnet needs no HTTP headers.
            headers: (isTorrent || headers.isEmpty) ? null : headers,
            subtitles: subtitles,
            drmKid: (drmKid?.isNotEmpty ?? false) ? drmKid : null,
            drmKey: (drmKey?.isNotEmpty ?? false) ? drmKey : null,
          ),
        );
      }
    }
    return sources;
  }

  @override
  Future<List<MediaItem>> popular({
    String category = 'sub',
    int dateRange = 7,
    int page = 1,
  }) async {
    // CloudStream's home feed is surfaced via [getHome]; there's no separate
    // popular endpoint on the channel.
    return const [];
  }

  /// In-flight getHome, shared so concurrent callers (e.g. the home screen's
  /// initState load AND the source-switch listener firing for the same source)
  /// collapse into ONE native fetch instead of two.
  Future<List<HomeSection>?>? _inflightHome;

  @override
  Future<List<HomeSection>?> getHome({String category = 'sub'}) {
    return _inflightHome ??= _fetchHome().whenComplete(
      () => _inflightHome = null,
    );
  }

  /// Static so it can run inside a `compute` isolate (off the UI thread).
  static List<dynamic> _decodeJsonList(String s) =>
      jsonDecode(s) as List<dynamic>;

  Future<List<HomeSection>?> _fetchHome() async {
    if (!_platform.isAndroid) return null;
    // Native returns the feed as a JSON STRING (serialized on its background
    // thread). Handing Flutter a nested List<Map> would make the platform
    // channel encode it on the UI thread — which skips frames on big feeds like
    // MovieBox. Decode it OFF the UI thread (compute) when it's large.
    final jsonStr = await csChannel.invokeMethod<String>('getHome', {
      'name': hostKey,
    });
    if (jsonStr == null || jsonStr.isEmpty || jsonStr == '[]') return null;
    final List<dynamic> raw = jsonStr.length > 20000
        ? await compute(_decodeJsonList, jsonStr)
        : _decodeJsonList(jsonStr);
    if (raw.isEmpty) return null;
    final sections = <HomeSection>[];
    for (final r in raw) {
      final m = _asMap(r);
      final items =
          (m['items'] as List?)?.map(_mediaItemFromMap).toList() ??
          const <MediaItem>[];
      if (items.isEmpty) continue;
      // The native host (getHome) stamps each row with the mainPage category
      // identifiers so the "See all" grid can page further. When they're
      // absent (older native build) leave `more` null → the row stays a fixed
      // list, exactly as before.
      final catName = (m['categoryName'] as String?) ?? '';
      final catData = (m['categoryData'] as String?) ?? '';
      final more = catName.isEmpty
          ? null
          : BrowseMore(
              sourceId: sourceId,
              kind: 'cs_mainpage',
              categoryId: CategoryId(csMainPageCategoryId(catName, catData)),
            );
      sections.add(
        HomeSection(
          title: (m['title'] ?? '').toString(),
          items: items,
          more: more,
        ),
      );
    }
    return sections.nullIfEmpty;
  }

  /// One further page of a CloudStream `mainPage` category, for the "See all"
  /// browse grid's infinite scroll. [categoryId] preserves both category fields
  /// produced in [_fetchHome]; [page] is 1-based. Android-only; returns `[]` on
  /// any error (never throws) so a failed page just stops the scroll.
  Future<List<MediaItem>> browseMainPage(CategoryId categoryId, int page) async {
    if (!_platform.isAndroid) return const [];
    final (:name, :data) = csMainPageCategory(EntityId(categoryId));
    try {
      final raw = await csChannel.invokeMethod<List<dynamic>>(
        'getMainPagePaged',
        {'apiName': hostKey, 'name': name, 'data': data, 'page': page},
      );
      return (raw ?? const []).map(_mediaItemFromMap).toList();
    } catch (e) {
      ErrorReporting.debug('[cloudstream] browseMainPage failed for $name p$page: $e');
      return const [];
    }
  }

  // ── mapping helpers ───────────────────────────────────────────────────────

  Map<String, dynamic> _asMap(dynamic raw) {
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return const {};
  }

  MediaItem _mediaItemFromMap(dynamic raw) {
    final m = _asMap(raw);
    final url = (m['url'] ?? '').toString();
    Map<String, String>? coverHeaders;
    final ph = m['posterHeaders'];
    if (ph is Map) {
      coverHeaders = ph.map((k, v) => MapEntry('$k', '$v'));
    }
    return MediaItem(
      id: EntityId(url),
      title: (m['name'] ?? '').toString(),
      cover: (ImageUrl.fromNullable(m['posterUrl'] as String?)),
      coverHeaders: coverHeaders,
      url: WebUrl(url),
      type: itemType(m['type'] as String?),
      sourceId: sourceId,
      // Only CloudStream reports this, and plenty of its providers don't set
      // it either — null just means no badge.
      quality: qualityBadgeLabel(m['quality'] as String?),
      // Anime listings only; movies and TV have no dub notion at all.
      dubBadge: dubBadgeLabel(
        (m['dubStatus'] as List?)?.map((e) => '$e').toList(),
      ),
    );
  }

  Episode _episodeFromMap(Map<String, dynamic> e) {
    final season = (e['season'] as num?)?.toInt();
    final episode = (e['episode'] as num?)?.toInt();
    final id = (season != null || episode != null)
        ? 'S${season ?? 0}E${episode ?? 0}'
        : (e['data'] ?? '').toString();
    return Episode(
      id: EntityId(id),
      title: (e['name'] ?? '').toString(),
      number: episode?.toDouble(),
      // The opaque CloudStream dataUrl — passed straight back to loadLinks.
      url: WebUrl((e['data'] ?? '').toString()),
      thumbnail: (ImageUrl.fromNullable(e['posterUrl'] as String?)),
      // CloudStream reports the season per episode; keep it so the season
      // selector works even when the title has no "S1"-style prefix.
      season: season,
    );
  }
}
