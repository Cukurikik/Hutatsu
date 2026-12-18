import '../profiles/profile_scope.dart';
import '../profiles/profile_sources.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:hutatsu/core/hive/safe_box.dart';

import 'package:flutter/foundation.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:flutter/services.dart';
import 'package:hive/hive.dart';

import 'package:dio/dio.dart';

import '../cache/index_cache.dart';
import '../dexgate/dex_install.dart';
import '../time/clock.dart';
import '../dexgate/dex_trust.dart';
import '../di/injector.dart';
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
import 'cf_solve_needed.dart';
import 'link_patience.dart';
import 'cs_repo_url.dart';
import '../../features/sources/suggested_repos.dart'
    show SuggestedRepoFormat, equivalentStoredRepoUrl;
import '../app_mode.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/null_if_empty.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

part 'cloudstream_provider.g.dart';

/// Native MethodChannel bridging to the CloudStream plugin host. All methods
/// are async, Android-only, and return JSON-shaped collections. Every call is
/// guarded by [PlatformInfo.isAndroid] at the call site; the channel itself never
/// throws past the guards below (failures degrade to empty/safe values).
const MethodChannel _csChannel = MethodChannel('zangetsu/cloudstream');

/// Keeps the provider's category name and opaque data intact for pagination.
CategoryId csMainPageCategoryId(String name, String data) =>
    CategoryId(jsonEncode([name, data]));

({String name, String data}) csMainPageCategory(EntityId id) {
  try {
    final parts = jsonDecode(id);
    if (parts is List &&
        parts.length == 2 &&
        parts[0] is String &&
        parts[1] is String) {
      return (name: parts[0] as String, data: parts[1] as String);
    }
  } on FormatException {
    // Accept category IDs produced by older app builds.
  }
  final separator = id.indexOf(' ');
  return (
    name: separator < 0 ? id : id.substring(0, separator),
    data: separator < 0 ? '' : id.substring(separator + 1),
  );
}

/// Whether the CloudStream source [apiName] exposes its OWN settings UI
/// (the plugin's `openSettings`, e.g. AnimePahe's server picker). Android-only;
/// any failure degrades to `false`.
Future<bool> csPluginHasSettings(
  String apiName, {
  PlatformInfo? platform,
}) async {
  if (!((platform ?? PlatformInfo.system()).isAndroid)) return false;
  try {
    return await _csChannel.invokeMethod<bool>('hasPluginSettings', {
          'name': apiName,
        }) ??
        false;
  } catch (_) {
    return false;
  }
}

/// Opens the CloudStream source [apiName]'s OWN settings UI in the native host
/// activity (the plugin renders its bottom sheet / dialog). Android-only; safe
/// no-op on failure or other platforms.
Future<void> csPluginOpenSettings(
  String apiName, {
  PlatformInfo? platform,
}) async {
  if (!((platform ?? PlatformInfo.system()).isAndroid)) return;
  try {
    await _csChannel.invokeMethod('openPluginSettings', {'name': apiName});
  } catch (_) {}
}

/// Clears the CloudStream source [apiName]'s OWN stored state — its
/// DataStore-backed settings and any cookies for its site — without touching
/// any other plugin. Android-only; returns false on any failure or other
/// platform, so a caller can tell "nothing to clear" and "couldn't clear"
/// apart from a genuine success.
Future<bool> csPluginResetData(
  String apiName, {
  PlatformInfo? platform,
}) async {
  if (!((platform ?? PlatformInfo.system()).isAndroid)) return false;
  try {
    return await _csChannel.invokeMethod<bool>('resetPluginData', {
          'name': apiName,
        }) ??
        false;
  } catch (_) {
    return false;
  }
}

/// The CloudStream source [apiName]'s CURRENT `MainAPI.mainUrl`, read fresh
/// off the loaded native plugin — NOT the value captured when the source was
/// last listed. `mainUrl` is mutable; a plugin rewrites it in place once it
/// resolves its live domain (e.g. by fetching a redirect list at runtime), so
/// the listing-time snapshot a [CloudStreamProvider] carries can point at a
/// domain the plugin has already moved off by the time the user acts on it.
/// No native solver on this platform (iOS / not wired) or the plugin isn't
/// loaded → the channel throws/answers null, same as [ProviderManager]'s own
/// Cloudflare channel call — this degrades to null either way, and callers
/// fall back to the cached listing value.
Future<String?> csPluginLiveMainUrl(String apiName) async {
  try {
    final url = await _csChannel.invokeMethod<String>('liveMainUrl', {
      'name': apiName,
    });
    return (url != null && url.isNotEmpty) ? url : null;
  } catch (_) {
    return null;
  }
}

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

/// Per-repo cache-file tag — derived from the REPOSITORY URL the user added
/// (NOT the .cs3 file URL), exactly like CloudStream keys its plugin folders on
/// the repo url. This is what lets two repos that serve the SAME plugin file
/// (same internalName, even the same .cs3 URL) install independently: different
/// repo url → different tag → different cache file. MUST match the native
/// `RepoManager.repoTag` (Java `String.hashCode` then `Integer.toHexString`).
String _csRepoTag(RepoUrl repoUrl) {
  final s = repoUrl.toLowerCase();
  var h = 0;
  for (var i = 0; i < s.length; i++) {
    h = (31 * h + s.codeUnitAt(i)) & 0xFFFFFFFF; // 32-bit wrap, like Java int
  }
  return h.toRadixString(
    16,
  ); // unsigned hex, lowercase — like Integer.toHexString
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

  /// Whether this loaded source advertises the NSFW TvType.
  bool get isNsfw => types.any((t) => t.toUpperCase() == 'NSFW');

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
      final raw = await _csChannel.invokeMethod<List<dynamic>>('search', {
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
    final raw = await _csChannel.invokeMethod<Map<dynamic, dynamic>>(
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
    final raw = await _csChannel.invokeMethod<Map<dynamic, dynamic>>('load', {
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
      final raw = await _csChannel.invokeMethod<Map<dynamic, dynamic>>(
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
        await _csChannel.invokeMethod('cancelLinks', {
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
    final raw = await _csChannel.invokeMethod<Map<dynamic, dynamic>>(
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
    final jsonStr = await _csChannel.invokeMethod<String>('getHome', {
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
      final raw = await _csChannel.invokeMethod<List<dynamic>>(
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
      releaseYear: parseReleaseYear(year: m['year']),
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

/// One installable plugin from a repo's catalog (metadata only — installing it
/// downloads the `.cs3`). `id` is the file id ("internalName@version") used by
/// the host for download/grouping.
/// Only the writer is generated: [CsPluginMeta.fromMap] reads a native
/// channel map tolerantly (stringified fields, empty-string nulls),
/// which generated code cannot reproduce, so it stays manual.
@JsonSerializable(createFactory: false)
class CsPluginMeta {
  const CsPluginMeta({
    required this.internalName,
    required this.name,
    required this.url,
    required this.version,
    this.language,
    this.tvTypes = const [],
    this.iconUrl,
    this.integrityHash = const IntegrityField.absent(),
  }) : assert(version >= 0, 'plugin version is never negative');

  final String internalName;
  final String name;
  final WebUrl url; // the .cs3 download URL
  final int version;
  final String? language;
  final List<String> tvTypes;
  final ImageUrl? iconUrl;

  /// File hash declared by the plugin list, when present (none known
  /// today). Preserved so the DEX trust gate verifies it instead of
  /// dropping it; malformed stays malformed.
  @JsonKey(includeFromJson: false, includeToJson: false)
  final IntegrityField integrityHash;

  @JsonKey(includeFromJson: false, includeToJson: false)
  EntityId get id => EntityId('$internalName@$version');

  /// Whether the repo flags this plugin adult via its TvType list —
  /// the only NSFW signal a CloudStream plugin list carries (there is
  /// no dedicated field). The catalogue hides these while the general
  /// 18+ toggle is off; a plugin that serves adult content without
  /// the flag is not caught, so absence is not a clean claim.
  @JsonKey(includeFromJson: false, includeToJson: false)
  bool get isNsfw => tvTypes.any((t) => t.toUpperCase() == 'NSFW');

  factory CsPluginMeta.fromMap(Map<dynamic, dynamic> m) => CsPluginMeta(
    internalName: (m['internalName'] ?? '').toString(),
    name: (m['name'] ?? m['internalName'] ?? '').toString(),
    url: WebUrl((m['url'] ?? '').toString()),
    version: (m['version'] is num) ? (m['version'] as num).toInt() : 1,
    language: (m['language'] as String?)?.isNotEmpty == true
        ? m['language'] as String
        : null,
    tvTypes: (m['tvTypes'] is List)
        ? [for (final t in m['tvTypes'] as List) '$t']
        : const [],
    iconUrl: ImageUrl.fromNullable((m['iconUrl'] as String?)?.isNotEmpty == true
        ? m['iconUrl'] as String
        : null),
    integrityHash: IntegrityField.parse(
      m.containsKey('integrityHash')
          ? m['integrityHash']
          : m.containsKey('sha256')
          ? m['sha256']
          : m.containsKey('hash')
          ? m['hash']
          : m['checksum'],
    ),
  );

  Map<String, dynamic> toJson() => _$CsPluginMetaToJson(this);
}

/// An available update for an installed CloudStream plugin: the repo-scoped
/// plugin identity plus its installed vs online version. Produced by the
/// READ-ONLY [CloudStreamManager.checkRepoUpdates] native check (no download).
class CsUpdate {
  const CsUpdate({
    required this.internalName,
    required this.name,
    required this.url,
    required this.installedVersion,
    required this.onlineVersion,
    this.integrityHash = const IntegrityField.absent(),
  }) : assert(installedVersion >= 0 && onlineVersion >= 0,
            'plugin versions are never negative');

  final String internalName;
  final String name;
  final WebUrl url; // the NEW .cs3 download URL
  final int installedVersion;
  final int onlineVersion;

  /// Hash declared by the FRESH catalogue for the new version
  /// (ronde 55: carried on the update itself so the gate never
  /// reads it from a stale persisted catalogue).
  final IntegrityField integrityHash;

  /// Persisted form (ronde 55 fix): the update list survives a
  /// restart inside the repo record, so the TTL gate can never
  /// report a false "up to date" from an empty in-memory list.
  /// A malformed hash round-trips as malformed (empty string
  /// parses back malformed), never silently absent.
  Map<String, dynamic> toMap() => {
    'internalName': internalName,
    'name': name,
    'url': url.toString(),
    'installedVersion': installedVersion,
    'onlineVersion': onlineVersion,
    if (integrityHash.malformed)
      'integrityHash': ''
    else if (integrityHash.value != null)
      'integrityHash': integrityHash.value,
  };

  /// Same deferred/available update identity (plugin + online
  /// version + download URL), as the pending-trust dedupe uses.
  bool sameUpdateAs(CsUpdate other) =>
      internalName == other.internalName &&
      onlineVersion == other.onlineVersion &&
      url == other.url;

  factory CsUpdate.fromMap(Map<dynamic, dynamic> m) => CsUpdate(
    internalName: (m['internalName'] ?? '').toString(),
    name: (m['name'] ?? m['internalName'] ?? '').toString(),
    url: WebUrl((m['url'] ?? '').toString()),
    installedVersion: (m['installedVersion'] is num)
        ? (m['installedVersion'] as num).toInt()
        : 0,
    onlineVersion: (m['onlineVersion'] is num)
        ? (m['onlineVersion'] as num).toInt()
        : 0,
    integrityHash: IntegrityField.parse(
      m.containsKey('integrityHash')
          ? m['integrityHash']
          : m.containsKey('sha256')
          ? m['sha256']
          : m.containsKey('hash')
          ? m['hash']
          : m['checksum'],
    ),
  );
}

/// A persisted CloudStream repo, its installable catalog, and the loaded sources
/// that belong to it. Built by [CloudStreamManager.repoGroups] for the grouped
/// Providers/CloudStream UI.
///   * [url]    — the repo manifest URL (empty for the synthetic "Other" group).
///   * [name]   — the repo's advertised name.
///   * [owner]  — parsed from the URL (GitHub owner, else the host).
///   * [catalog]— every plugin the repo advertises (install one by one).
///   * [sources]— the loaded providers that belong to this repo.
class CsRepoGroup {
  const CsRepoGroup({
    required this.url,
    required this.name,
    required this.owner,
    required this.catalog,
    required this.sources,
  });

  final WebUrl url;
  final String name;
  final String owner;
  final List<CsPluginMeta> catalog;
  final List<CloudStreamProvider> sources;
}

/// Owns the set of installed CloudStream sources and the channel calls that
/// build them. Android-only: every method is a no-op (returns empty) elsewhere.
///
/// Repos added via [addRepo] are persisted to a small Hive box ([boxName]) so
/// the owner/repo grouping survives a restart even though the loaded sources
/// themselves are rebuilt from the native host each launch.
class CloudStreamManager extends ChangeNotifier {
  CloudStreamManager({
    this.profiles,
    PlatformInfo? platform,
    DexTrustPinStore? pinStore,
    Future<void> Function(WebUrl url, String savePath)? downloader,
    Directory? cs3Directory,
    Clock? clock,
    IndexCache? indexCache,
    Future<Map<dynamic, dynamic>?> Function(WebUrl url)? checkChannel,
  }) : _platform = platform ?? PlatformInfo.system(),
       _pinStore = pinStore,
       _downloader = downloader,
       _cs3Directory = cs3Directory,
       _clock = clock ?? const SystemClock(),
       _indexCache = indexCache,
       _checkChannel = checkChannel {
    // Switching profile or editing a list changes what every CS screen shows.
    profiles?.revision.addListener(notifyListeners);
  }

  /// Which profile has which plugin and repo. Null = one shared list (tests).
  /// The plugin files are installed once on the device; this only decides what
  /// each profile sees, has switched on, and may add or remove.
  final ProfileSources? profiles;

  final PlatformInfo _platform;
  final DexTrustPinStore? _pinStore;
  final Future<void> Function(WebUrl url, String savePath)? _downloader;
  final Directory? _cs3Directory;
  final Clock _clock;

  /// Ronde 55: host 429 cooldowns shared with the index cache.
  /// The catalogue fetch itself stays native (java.net) and so
  /// has no ETag — TTL/negative/cooldown gates in Dart are the
  /// compensation, stated honestly in the ronde report.
  final IndexCache? _indexCache;

  /// Test seam for the native check channel.
  final Future<Map<dynamic, dynamic>?> Function(WebUrl url)? _checkChannel;

  final Set<String> _checkFailed = {};
  bool checkFailedFor(WebUrl url) => _checkFailed.contains(url);

  DexTrustPinStore get _store => _pinStore ?? DexTrustPinStore.shared();

  /// Updates deferred by the trust gate (need explicit confirmation).
  final List<CsUpdate> _pendingTrust = [];
  List<CsUpdate> get pendingTrustConfirmations =>
      List.unmodifiable(_pendingTrust);

  /// Version-agnostic key of a plugin file: `internalName@repoTag`, or just the
  /// name for a legacy un-tagged file. The version is left out so an update
  /// (new version in the file id) keeps its owners.
  static String pluginKey(String sourcePlugin) {
    final parts = sourcePlugin.split('@');
    final tag = parts.length > 2 ? parts.sublist(2).join('@') : '';
    return tag.isEmpty ? parts[0] : '${parts[0]}@$tag';
  }

  String _ownKey(CloudStreamProvider p) =>
      (p.sourcePlugin != null && p.sourcePlugin!.isNotEmpty)
      ? pluginKey(p.sourcePlugin!)
      : p.sourceId;

  bool _owned(CloudStreamProvider p) =>
      profiles == null || profiles!.isVisible(ProfileSources.nsCs, _ownKey(p));

  bool _repoVisible(WebUrl url) =>
      profiles == null || profiles!.isVisible(ProfileSources.nsCsRepo, url);

  /// A profile on the main profile's list can look but not change it.
  void _requireOwnList() {
    if (profiles?.isLocked ?? false) throw const SourcesLockedException();
  }

  /// Hive box name for the persisted repo list.
  static const String boxName = 'cs_repos';
  static const String _reposKey = 'repos';
  static const String _disabledKey = 'disabled';
  static const String _notifyUpdatesKey = 'notifyUpdates';

  /// Opens the persisted-repo box. Safe on every platform (only the channel
  /// calls are Android-gated). Must be called before constructing the manager.
  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely(boxName);
    }
  }

  final Map<String, CloudStreamProvider> _providers = {};

  /// In-memory mirror of the persisted repo list: each entry is
  /// `{url, name, files:[...]}`. Loaded on [loadInstalled], upserted on
  /// [addRepo].
  final List<Map<String, dynamic>> _repos = [];

  /// sourceIds the user has toggled off. Persisted under [_disabledKey].
  final Set<String> _disabled = {};

  /// Repo url → its currently-known available plugin updates (from the last
  /// [checkRepoUpdates] / [checkAllUpdates]). Drives the "update available"
  /// badges and counts; cleared per-repo after a successful update.
  /// Persisted inside each repo record (`updates`/`pendingTrust`)
  /// and restored by [_loadRepos]: `checkedAtMs` was already
  /// persistent, so an in-memory-only list made the 12h TTL gate
  /// answer a false "up to date" after every restart and let a
  /// background run inside that window skip the day's update.
  final Map<String, List<CsUpdate>> _updates = {};

  /// When [checkAllUpdates] last ran, to debounce repeat checks (launch +
  /// manual taps) within [_updatesTtl].
  DateTime? _lastUpdateCheck;
  static const Duration _updatesTtl = Duration(minutes: 30);

  Box? get _box => Hive.isBoxOpen(boxName) ? Hive.box(boxName) : null;

  /// Total installed plugins (across all repos) with an available update.
  int get updateCount => _updates.entries
      .where((e) => _repoVisible(WebUrl(e.key)))
      .fold(0, (sum, e) => sum + e.value.length);

  /// Whether any installed plugin has an available update.
  bool get hasUpdates => updateCount > 0;

  /// The known available updates for a repo (empty when none / unchecked).
  List<CsUpdate> updatesFor(RepoUrl repoUrl) =>
      List.unmodifiable(_updates[repoUrl] ?? const []);

  /// The available update for a specific installed plugin, or null.
  CsUpdate? updateFor(String internalName, RepoUrl repoUrl) {
    for (final u in _updates[repoUrl] ?? const <CsUpdate>[]) {
      if (u.internalName == internalName) return u;
    }
    return null;
  }

  /// Parses a persisted update list tolerantly: entries that are
  /// not a real available update (blank identity/URL, online not
  /// strictly newer than installed — the native outdated rule)
  /// or duplicates by plugin are dropped, never resurrected.
  static List<CsUpdate> _parseStoredUpdates(Object? raw) {
    final out = <CsUpdate>[];
    if (raw is! List) return out;
    for (final e in raw) {
      if (e is! Map) continue;
      final u = CsUpdate.fromMap(e);
      if (u.internalName.isEmpty || u.url.isEmpty) continue;
      if (u.onlineVersion <= u.installedVersion) continue;
      if (out.any((o) => o.internalName == u.internalName)) continue;
      out.add(u);
    }
    return out;
  }

  /// Writes this repo's in-memory update/pending state back into
  /// its persisted record. Pending entries belong to the repo
  /// when they are in its update list or were already recorded
  /// for it (a partial check must not orphan a deferral).
  void _syncUpdateState(String url) {
    for (final repo in _repos) {
      if ((repo['url'] ?? '').toString() != url) continue;
      final updates = _updates[url] ?? const <CsUpdate>[];
      final storedPending = _parseStoredUpdates(repo['pendingTrust']);
      repo['updates'] = [for (final u in updates) u.toMap()];
      repo['pendingTrust'] = [
        for (final u in _pendingTrust)
          if (updates.any(u.sameUpdateAs) ||
              storedPending.any(u.sameUpdateAs))
            u.toMap(),
      ];
    }
    _persistRepos();
  }

  /// Drops available/pending updates for [internalName] that an
  /// install of [installedVersion] satisfies (or every one when
  /// [installedVersion] is null — uninstall), repo-scoped unless
  /// [repoUrl] is empty. Keeps persisted state from resurrecting
  /// an update that is already installed or gone.
  void _dropUpdatesFor(
    String internalName, {
    required RepoUrl repoUrl,
    int? installedVersion,
  }) {
    final urls = repoUrl.isEmpty
        ? _updates.keys.toList()
        : <String>[repoUrl.toString()];
    final dropped = <CsUpdate>[];
    for (final url in urls) {
      final list = _updates[url];
      if (list == null) continue;
      final before = list.length;
      list.removeWhere((u) {
        final hit =
            u.internalName == internalName &&
            (installedVersion == null ||
                installedVersion >= u.onlineVersion);
        if (hit) dropped.add(u);
        return hit;
      });
      if (list.length != before) {
        if (list.isEmpty) _updates.remove(url);
        _syncUpdateState(url);
      }
    }
    if (dropped.isNotEmpty) {
      _pendingTrust.removeWhere((u) => dropped.any(u.sameUpdateAs));
      for (final url in urls) {
        _syncUpdateState(url);
      }
    }
  }

  /// Whether to post a system notification when installed sources have updates
  /// (the launch check). Default true. Persisted in [boxName].
  bool get notifyUpdates =>
      _box?.get(_notifyUpdatesKey, defaultValue: true) as bool? ?? true;

  /// Toggle the launch "source updates available" notification (persisted).
  Future<void> setNotifyUpdates(bool value) async {
    await _box?.put(_notifyUpdatesKey, value);
    notifyListeners();
  }

  /// All installed CloudStream providers (enabled + disabled — for the
  /// Providers management UI).
  List<CloudStreamProvider> get all => _providers.values.toList();

  /// Only the enabled providers — for the home / active-source pickers.
  List<CloudStreamProvider> get enabled => _providers.values
      .where((p) => _owned(p) && isEnabled(p.sourceId))
      .toList();

  /// Source ids of installed plugins flagged NSFW — by the
  /// loaded source's own TvTypes or by its repo catalog entry
  /// ([CsPluginMeta.isNsfw], matched on internalName). Consumers
  /// that must hide adult sources while the 18+ toggle is off
  /// filter these out; absence of a flag is not a clean claim
  /// (a plugin can lie by omission).
  ///
  /// Enumerated over EVERY repo on the device
  /// ([repoGroupsAll]), never the active profile's view: an
  /// NSFW flag is a safety property, not a visibility one. A
  /// repo owned by profile A whose plugin is owned by profile
  /// B (types empty) still flags that source for B, and a
  /// same-internalName plugin flagged in a second repo is
  /// seen even when the first repo's group claimed the name.
  /// A tagged plugin file matches only its own repo's catalog;
  /// a legacy un-tagged file cannot be told apart by repo, so
  /// any repo flagging its internalName flags it (fail-closed
  /// hiding, never fail-open showing). A tagged file whose tag
  /// matches NO repo on the device (its repo was removed, then
  /// re-added under a different URL spelling, or it carries the
  /// `@legacy` tag) is in the same untellable position, so it
  /// is treated like a legacy file: any repo flagging its
  /// internalName flags it. Only a tagged file whose tag names
  /// a present repo is scoped to that repo's catalog, so a
  /// clean repo's copy is never flagged by another repo.
  Set<SourceId> nsfwSourceIds() {
    final ids = <SourceId>{
      for (final p in _providers.values)
        if (p.isNsfw) p.sourceId,
    };
    final groups = repoGroupsAll;
    final knownTags = <String>{
      for (final group in groups)
        if (group.url.isNotEmpty) _csRepoTag(RepoUrl(group.url)),
    };
    for (final group in groups) {
      final flagged = {
        for (final m in group.catalog)
          if (m.isNsfw) m.internalName.toLowerCase(),
      };
      if (flagged.isEmpty) continue;
      final repoTag = group.url.isEmpty
          ? null
          : _csRepoTag(RepoUrl(group.url));
      for (final p in _providers.values) {
        final sp = p.sourcePlugin;
        if (sp == null) continue;
        if (!flagged.contains(sp.split('@').first.toLowerCase())) {
          continue;
        }
        final tagged = '@'.allMatches(sp).length >= 2;
        // Scoped to its own repo only when the tag names a repo
        // still on the device; an unmatched tag (removed/re-
        // spelled repo, `@legacy`) falls back to the legacy
        // any-repo rule above instead of skipping every group.
        final tagKnown = tagged && knownTags.contains(sp.split('@').last);
        if (tagKnown && (repoTag == null || !sp.endsWith('@$repoTag'))) {
          continue;
        }
        ids.add(p.sourceId);
      }
    }
    return ids;
  }

  /// Provider for a `cs:<name>` source id, or null when not installed.
  BaseProvider? get(SourceId sourceId) => _providers[sourceId];

  /// Whether a repo equivalent to [url] has already been added and is
  /// visible to the active profile (used to show an "Added" state for
  /// recommended repos instead of a duplicate "Add", and to skip
  /// backup restores of a repo already present in another spelling).
  bool hasRepo(WebUrl url) => _repos.any((r) {
    final stored = (r['url'] ?? '').toString();
    return stored.isNotEmpty &&
        _repoVisible(WebUrl(stored)) &&
        equivalentStoredRepoUrl(
              SuggestedRepoFormat.cloudstream,
              url,
              [stored],
            ) !=
            null;
  });

  /// Resolve a provider for [sourceId], falling back to the provider's
  /// repo/version-agnostic IDENTITY (its internalName / name, ignoring the
  /// `@version@repoTag` suffix) when the exact tagged id isn't installed. Lets a
  /// Watch Together room created on one install resolve on another that has the
  /// SAME provider from a different repo or version. Exact match runs first, so
  /// normal playback is unaffected — the name fallback only triggers when the
  /// exact id is missing.
  BaseProvider? resolveCompatible(SourceId sourceId) {
    final exact = _providers[sourceId];
    if (exact != null) return exact;
    final wanted = _identity(sourceId);
    if (wanted.isEmpty) return null;
    CloudStreamProvider? fallback;
    for (final p in _providers.values) {
      final ids = <String>{
        _identity(p.sourceId),
        if (p.sourcePlugin != null && p.sourcePlugin!.isNotEmpty)
          p.sourcePlugin!.split('@').first.toLowerCase(),
        p.name.toLowerCase(),
      };
      if (!ids.contains(wanted)) continue;
      if (isEnabled(p.sourceId)) return p; // prefer an enabled match
      fallback ??= p;
    }
    return fallback;
  }

  /// Repo/version-agnostic identity token of a `cs:` source id — the
  /// internalName (first `@`-segment of the plugin id) or the bare name.
  static String _identity(SourceId sourceId) {
    final body = sourceId.startsWith('cs:') ? sourceId.substring(3) : sourceId;
    final at = body.indexOf('@');
    return (at >= 0 ? body.substring(0, at) : body).toLowerCase();
  }

  /// The origin repo's display name for an installed CS source, or null when it
  /// isn't attributable to a persisted repo (e.g. the synthetic "Other" group).
  /// Used to show "which repo" a source came from (detail screen, etc.).
  String? repoNameForSourceId(SourceId sourceId) {
    for (final g in _repoGroups(all: true)) {
      if (g.name.isEmpty) continue;
      if (g.sources.any((s) => s.sourceId == sourceId)) return g.name;
    }
    return null;
  }

  /// Whether a source is enabled (not toggled off by the user). The main
  /// profile's switches are the legacy [_disabled] set; another profile with
  /// its own list keeps its own.
  bool isEnabled(SourceId sourceId) {
    final p = profiles;
    if (p == null || p.effective() == kDefaultProfileId) {
      return !_disabled.contains(sourceId);
    }
    return !p.isOff(ProfileSources.nsCs, sourceId);
  }

  /// Toggle a source on/off (persisted). Disabled sources stay listed in the
  /// Providers screen but are hidden from the source pickers.
  Future<void> setEnabled(SourceId sourceId, bool value) async {
    final p = profiles;
    if (p != null && p.isLocked) return; // the main profile's to change
    if (p != null && p.effective() != kDefaultProfileId) {
      await p.setOff(ProfileSources.nsCs, sourceId, !value);
      notifyListeners();
      return;
    }
    if (value) {
      _disabled.remove(sourceId);
    } else {
      _disabled.add(sourceId);
    }
    _box?.put(_disabledKey, _disabled.toList());
    notifyListeners();
  }

  /// Remove a repo entirely: unregister + delete its cached `.cs3`s natively,
  /// drop the persisted record, and rebuild. No-op channel on non-Android.
  Future<void> deleteRepo(WebUrl url) async {
    _requireOwnList();
    final repo = _repos.firstWhere(
      (r) => (r['url'] ?? '').toString() == url,
      orElse: () => const {},
    );
    var files = <String>[
      for (final f in (repo['files'] as List? ?? const [])) '$f',
    ];
    var dropRecord = true;
    final p = profiles;
    if (p != null) {
      // Only this profile's copy goes; a file is deleted from the device only
      // when no profile has that plugin, and the repo record only when no
      // profile has the repo.
      final deletable = <String>[];
      for (final f in files) {
        if (await p.removeOwner(ProfileSources.nsCs, pluginKey(f))) {
          deletable.add(f);
        }
      }
      files = deletable;
      dropRecord = await p.removeOwner(ProfileSources.nsCsRepo, url);
    }
    if (_platform.isAndroid && files.isNotEmpty) {
      try {
        final raw = await _csChannel.invokeMethod<List<dynamic>>('deleteRepo', {
          'files': files,
        });
        _rebuildFrom(raw);
        for (final f in files) {
          final identity = cloudStreamIdentity('$f.cs3');
          await _store.removePin(identity);
          DexQuarantine.remove(identity);
        }
      } catch (e) {
        ErrorReporting.debug('[cloudstream] deleteRepo failed: $e');
      }
    }
    if (dropRecord) {
      final gone = <CsUpdate>[
        ...?_updates[url],
        ..._parseStoredUpdates(repo['pendingTrust']),
      ];
      _updates.remove(url);
      _pendingTrust.removeWhere((u) => gone.any(u.sameUpdateAs));
      _checkFailed.remove(url);
      _repos.removeWhere((r) => (r['url'] ?? '').toString() == url);
      _persistRepos();
    }
    notifyListeners();
  }

  /// Update a repo: re-fetch its manifest and re-download + load ONLY the
  /// installed plugins whose version changed (already-current ones are skipped
  /// natively). Updates the persisted record + rebuilds. Returns the number of
  /// plugins ACTUALLY updated (0 = already up to date). No-op on non-Android.
  Future<int> updateRepo(
    WebUrl url, {
    DexTrustConfirm? confirm,
    bool forceCheck = false,
  }) async {
    if (!_platform.isAndroid) return 0;
    final outdated = await checkRepoUpdates(url, force: forceCheck);
    var updated = 0;
    final remaining = <CsUpdate>[];
    for (final update in outdated) {
      // Ronde 55: an identical update already deferred by the
      // gate is not downloaded again on every background run;
      // it stays pending for explicit confirmation in Sources.
      if (confirm == null &&
          _pendingTrust.any(
            (u) =>
                u.internalName == update.internalName &&
                u.onlineVersion == update.onlineVersion &&
                u.url == update.url,
          )) {
        remaining.add(update);
        continue;
      }
      final meta = _metaForUpdate(update, url);
      try {
        await installPlugin(meta, repoUrl: RepoUrl(url), confirm: confirm);
        updated++;
        _pendingTrust.removeWhere(
          (u) => u.internalName == update.internalName,
        );
      } on DexTrustRefused {
        // Deferred, never installed silently: the update stays pending
        // until the user confirms it in the sources UI.
        remaining.add(update);
        if (!_pendingTrust.any(
          (u) => u.internalName == update.internalName,
        )) {
          _pendingTrust.add(update);
        }
      } catch (e) {
        ErrorReporting.debug('[cloudstream] updateRepo plugin failed: $e');
        remaining.add(update);
      }
    }
    if (remaining.isEmpty) {
      _updates.remove(url);
    } else {
      _updates[url] = remaining;
    }
    _syncUpdateState(url);
    notifyListeners();
    return updated;
  }

  CsPluginMeta _metaForUpdate(CsUpdate update, WebUrl repoUrl) {
    for (final repo in _repos) {
      if ((repo['url'] ?? '').toString() != repoUrl) continue;
      for (final meta in _catalogOf(repo)) {
        if (meta.internalName == update.internalName) {
          return CsPluginMeta(
            internalName: meta.internalName,
            name: update.name,
            url: update.url,
            version: update.onlineVersion,
            language: meta.language,
            tvTypes: meta.tvTypes,
            iconUrl: meta.iconUrl,
            integrityHash: update.integrityHash.malformed ||
                    update.integrityHash.value != null
                ? update.integrityHash
                : meta.integrityHash,
          );
        }
      }
    }
    return CsPluginMeta(
      internalName: update.internalName,
      name: update.name,
      url: update.url,
      version: update.onlineVersion,
      integrityHash: update.integrityHash,
    );
  }

  /// READ-ONLY: re-fetch [url]'s catalog natively and record which installed
  /// plugins have a newer version online — WITHOUT downloading anything (no disk
  /// or plugin-state mutation). Updates [_updates] for this repo + notifies.
  /// Returns the outdated list (empty off Android or on any error — never throws).
  Future<List<CsUpdate>> checkRepoUpdates(
    WebUrl url, {
    bool force = false,
  }) async {
    if (!_platform.isAndroid || url.isEmpty) return const [];
    final now = _clock.now();
    final record = _repos.firstWhere(
      (r) => (r['url'] ?? '').toString() == url,
      orElse: () => const {},
    );
    final checkedMs = record['checkedAtMs'] is num
        ? (record['checkedAtMs'] as num).toInt()
        : null;
    final failedMs = record['failedAtMs'] is num
        ? (record['failedAtMs'] as num).toInt()
        : null;
    // A failure NEWER than the last complete check owns the
    // status: inside its negative hour the answer is the
    // restored updates PLUS unknown, never a clean bill; once
    // the hour passes the check runs again instead of hiding
    // behind the older complete stamp's TTL.
    if (!force &&
        failedMs != null &&
        (checkedMs == null || failedMs > checkedMs)) {
      final age = now.difference(
        DateTime.fromMillisecondsSinceEpoch(failedMs),
      );
      if (!age.isNegative && age < const Duration(hours: 1)) {
        if (_checkFailed.add(url)) notifyListeners();
        return updatesFor(RepoUrl(url));
      }
    } else if (!force && checkedMs != null) {
      final age = now.difference(
        DateTime.fromMillisecondsSinceEpoch(checkedMs),
      );
      if (!age.isNegative && age < IndexCacheTtl.dexIndex) {
        // Proven complete inside the TTL; the update list was
        // restored from the record, so this is the real answer
        // (and a background update run consumes it) — not an
        // empty in-memory guess after a restart.
        if (_checkFailed.remove(url)) notifyListeners();
        return updatesFor(RepoUrl(url));
      }
    }
    final host = Uri.tryParse(url)?.host ?? '';
    final cooldown = _indexCache?.hostCooldownUntil(host);
    if (cooldown != null && now.isBefore(cooldown)) {
      _checkFailed.add(url);
      return updatesFor(RepoUrl(url));
    }
    try {
      final res = _checkChannel != null
          ? await _checkChannel(url)
          : await _csChannel.invokeMethod<Map<dynamic, dynamic>>(
              'checkRepoUpdates',
              {'url': url},
            );
      final raw = res?['outdated'];
      final list = <CsUpdate>[
        if (raw is List)
          for (final m in raw)
            if (m is Map) CsUpdate.fromMap(m),
      ];
      final failedLists = (res?['failedLists'] as num?)?.toInt() ?? 0;
      final plugins = res?['plugins'];
      final complete = failedLists == 0 && plugins is List && plugins.isNotEmpty;
      if (complete) {
        // Fresh proven catalogue replaces the persisted one
        // (hash included); a partial/empty one never does.
        _upsertRepo(
          {
            'name': res?['name'],
            'url': url,
            'plugins': plugins,
          },
          fallbackUrl: url,
          forceUrl: url,
          checkedAtMs: now.millisecondsSinceEpoch,
        );
        _checkFailed.remove(url);
      } else {
        // Partial catalogue: updates from the lists that DID
        // load are still real, but the check is not proven
        // complete — keep the old catalogue and say unknown.
        _checkFailed.add(url);
        _stampRepo(url, failedAtMs: now.millisecondsSinceEpoch);
      }
      if (complete) {
        // A deferral the fresh complete catalogue no longer
        // lists (installed meanwhile, withdrawn) is not pending
        // any more; a partial check keeps it (unknown, not gone).
        final old = _updates[url] ?? const <CsUpdate>[];
        _pendingTrust.removeWhere(
          (p) => old.any(p.sameUpdateAs) && !list.any(p.sameUpdateAs),
        );
      }
      if (list.isEmpty) {
        if (complete) _updates.remove(url);
      } else {
        _updates[url] = list;
      }
      _syncUpdateState(url);
      notifyListeners();
      return list;
    } catch (e) {
      // Failure keeps the previous updates + catalogue and is
      // reported as unknown, never as up-to-date. A native 429
      // records the shared host cooldown.
      if (e is PlatformException && e.details is Map) {
        final details = e.details as Map;
        if (details['status'] == 429) {
          final retry = (details['retryAfterSeconds'] as num?)?.toInt();
          await _indexCache?.recordHostRateLimited(
            host,
            retryAfter: retry == null ? null : Duration(seconds: retry),
          );
        }
      }
      _checkFailed.add(url);
      _stampRepo(url, failedAtMs: now.millisecondsSinceEpoch);
      _syncUpdateState(url);
      notifyListeners();
      return updatesFor(RepoUrl(url));
    }
  }

  void _stampRepo(String url, {int? checkedAtMs, int? failedAtMs}) {
    for (final repo in _repos) {
      if ((repo['url'] ?? '').toString() != url) continue;
      if (checkedAtMs != null) {
        repo['checkedAtMs'] = checkedAtMs;
        repo.remove('failedAtMs');
      }
      if (failedAtMs != null) repo['failedAtMs'] = failedAtMs;
    }
    _persistRepos();
  }

  /// Checks every repo VISIBLE to the active profile (ronde 55:
  /// boot/background never fetches another profile's repos).
  /// Debounced by the injected clock; the debounce only advances
  /// after at least one repo check was proven.
  Future<int> checkAllUpdates({bool force = false}) async {
    if (!_platform.isAndroid) return 0;
    final now = _clock.now();
    final last = _lastUpdateCheck;
    if (!force && last != null && now.difference(last) < _updatesTtl) {
      return updateCount;
    }
    final urls = <String>[
      for (final r in _repos)
        if ((r['url'] ?? '').toString().isNotEmpty &&
            _repoVisible(WebUrl((r['url']).toString())))
          (r['url']).toString(),
    ];
    var proven = urls.isEmpty;
    for (final url in urls) {
      await checkRepoUpdates(WebUrl(url), force: force);
      if (!_checkFailed.contains(url)) proven = true;
    }
    if (proven) _lastUpdateCheck = _clock.now();
    return updateCount;
  }

  /// Update ONE installed plugin to its available newer version (download + load
  /// the new `.cs3`, repo-scoped via [repoUrl]). On success the plugin is dropped
  /// from [_updates]. Rebuilds + notifies. No-op off Android; rethrows on failure.
  Future<void> updatePlugin(
    CsUpdate update, {
    required RepoUrl repoUrl,
    DexTrustConfirm? confirm,
  }) async {
    if (!_platform.isAndroid) return;
    await installPlugin(
      _metaForUpdate(update, WebUrl(repoUrl)),
      repoUrl: repoUrl,
      confirm: confirm,
    );
    final list = _updates[repoUrl];
    if (list != null) {
      list.removeWhere((u) => u.internalName == update.internalName);
      if (list.isEmpty) _updates.remove(repoUrl);
    }
    _pendingTrust.removeWhere((u) => u.internalName == update.internalName);
    _syncUpdateState(repoUrl);
    notifyListeners();
  }

  /// The loaded sources grouped by their origin repo (for the grouped UI).
  ///
  /// For each persisted repo, [CsRepoGroup.sources] are the loaded providers
  /// whose `sourcePlugin` file id is in that repo's `files`
  /// (case-insensitive). Any loaded providers not matched to a persisted repo
  /// are collected into a trailing synthetic "Other" group (only when present)
  /// — this covers sources loaded from the host cache before persistence.
  List<CsRepoGroup> get repoGroups => _repoGroups(all: false);

  /// Every repo and plugin on the device, whoever has it (for a backup).
  List<CsRepoGroup> get repoGroupsAll => _repoGroups(all: true);

  /// [all] true = every repo and plugin on the device, whoever has it (for
  /// attributing a source to its repo); false = the active profile's view.
  List<CsRepoGroup> _repoGroups({required bool all}) {
    final groups = <CsRepoGroup>[];
    final claimed = <String>{}; // sourceIds already placed in a repo group

    for (final repo in _repos) {
      final repoUrl = (repo['url'] ?? '').toString();
      if (!all && !_repoVisible(WebUrl(repoUrl))) continue;
      final repoTag = _csRepoTag(RepoUrl(repoUrl));
      final files = <String>{};
      final rawFiles = repo['files'];
      if (rawFiles is List) {
        for (final f in rawFiles) {
          files.add('$f');
        }
      }
      final catalog = _catalogOf(repo);
      // A repo's plugins by internalName (catalog + legacy file ids) — used to
      // attribute LEGACY (un-tagged) sources, where we can't tell repos apart.
      final internalNames = <String>{
        for (final p in catalog) p.internalName,
        for (final f in files) f.split('@').first,
      };
      final sources = <CloudStreamProvider>[];
      for (final p in _providers.values) {
        final sp = p.sourcePlugin;
        if (sp == null || claimed.contains(p.sourceId)) continue;
        if (!all && !_owned(p)) continue;
        // Tagged file id → belongs to EXACTLY the repo whose url hashes to its
        // tag, so a same-named plugin from two repos no longer lands in both
        // groups (which made one toggle look like it moved the other). Legacy
        // un-tagged ids fall back to internalName matching.
        final tagged = '@'.allMatches(sp).length >= 2;
        final matches = tagged
            ? sp.endsWith('@$repoTag')
            : internalNames.contains(sp.split('@').first);
        if (matches) {
          sources.add(p);
          claimed.add(p.sourceId);
        }
      }
      groups.add(
        CsRepoGroup(
          url: WebUrl((repo['url'] ?? '').toString()),
          name: (repo['name'] ?? '').toString(),
          owner: _ownerOf(WebUrl((repo['url'] ?? '').toString())),
          catalog: catalog,
          sources: sources,
        ),
      );
    }

    final orphans = _providers.values
        .where((p) => !claimed.contains(p.sourceId) && (all || _owned(p)))
        .toList();
    if (orphans.isNotEmpty) {
      groups.add(
        CsRepoGroup(
          url: WebUrl(''),
          name: 'Other',
          owner: '',
          catalog: const [],
          sources: orphans,
        ),
      );
    }
    return groups;
  }

  /// The parsed catalog for a persisted repo record (empty if not fetched yet).
  List<CsPluginMeta> _catalogOf(Map<String, dynamic> repo) {
    final raw = repo['catalog'];
    if (raw is! List) return const [];
    return [
      for (final m in raw)
        if (m is Map) CsPluginMeta.fromMap(m),
    ];
  }

  /// Whether [internalName] from the repo at [repoUrl] is installed. With
  /// [repoUrl] the check is REPO-SCOPED — this repo's tagged `.cs3` file or a
  /// legacy un-tagged one — so a same-named plugin in ANOTHER repo stays its own
  /// separately (un)installable entry (that's what lets you install the second
  /// copy). Without [repoUrl] it's the legacy name-only check.
  bool isPluginInstalled(
    String internalName, {
    RepoUrl? repoUrl,
    bool anyProfile = false,
  }) => _matching(internalName, repoUrl).any((p) => anyProfile || _owned(p));

  /// Loaded providers that came from [internalName]'s plugin file for this repo
  /// (see [isPluginInstalled] for the legacy un-tagged rule).
  Iterable<CloudStreamProvider> _matching(
    String internalName,
    RepoUrl? repoUrl,
  ) {
    final tag = (repoUrl != null && repoUrl.isNotEmpty)
        ? _csRepoTag(repoUrl)
        : null;
    return _providers.values.where((p) {
      final sp = p.sourcePlugin;
      if (sp == null || sp.split('@').first != internalName) return false;
      if (tag == null) return true; // legacy: any same-name install counts
      // this repo's tagged id, or a legacy un-tagged "name@version" (one '@')
      return sp.endsWith('@$tag') || '@'.allMatches(sp).length == 1;
    });
  }

  /// Installs one plugin from a repo's catalog (download + load). [repoUrl] is
  /// the repository the user added — the cache file is tagged with it so the
  /// SAME plugin installed from two repos lands in two files. Rebuilds. No-op
  /// off Android.
  Future<void> installPlugin(
    CsPluginMeta plugin, {
    RepoUrl repoUrl = const RepoUrl(''),
    DexTrustConfirm? confirm,
  }) async {
    if (!_platform.isAndroid) return;
    _requireOwnList();
    if (!isSafeDexIdentityPart(plugin.internalName)) {
      throw DexTrustRefused(
        DexTrustReason.unreadable,
        displayName: plugin.name,
      );
    }
    final tag = repoUrl.isEmpty ? 'legacy' : _csRepoTag(repoUrl);
    final identity = dexIdentity(
      DexEcosystem.cloudstream,
      plugin.internalName,
      tag: tag,
    );
    await DexTrustLocks.run(identity, () async {
      final p = profiles;
      if (p != null) {
        final onDevice = _matching(plugin.internalName, repoUrl).toList();
        if (onDevice.isNotEmpty && !onDevice.any(_owned)) {
          // Already on the device for another profile: no download, but a
          // quarantined file must not slip in through the claim path.
          final quarantined = DexQuarantine.entriesFor(
            DexEcosystem.cloudstream,
          ).where((e) => e.identity == identity).firstOrNull;
          if (quarantined != null) {
            if (quarantined.reason == DexTrustReason.unreadable) {
              throw DexTrustRefused(
                quarantined.reason,
                displayName: plugin.name,
              );
            }
            final challenge = DexTrustChallenge(
              identity: identity,
              ecosystem: DexEcosystem.cloudstream,
              displayName: plugin.name,
              reason: quarantined.reason,
              oldCode: 0,
              newCode: quarantined.code,
              hash: quarantined.hash,
              signers: const [],
              permissions: const [],
            );
            if (confirm == null || !await confirm(challenge)) {
              throw DexTrustRefused(
                quarantined.reason,
                displayName: plugin.name,
              );
            }
            await acceptQuarantined(quarantined);
          }
          for (final provider in _matching(plugin.internalName, repoUrl)) {
            await p.addOwner(
              ProfileSources.nsCs,
              _ownKey(provider),
              alreadyOnDevice: true,
            );
          }
          notifyListeners();
          return;
        }
      }
      if (!plugin.url.startsWith('https://')) {
        throw DexTrustRefused(
          DexTrustReason.unreadable,
          displayName: plugin.name,
        );
      }
      final dir = await _cs3Dir();
      await dir.create(recursive: true);
      final fileName = '${plugin.internalName}@${plugin.version}@$tag.cs3';
      final finalFile = File('${dir.path}/$fileName');
      final staging = File('${finalFile.path}.part');
      if (await staging.exists()) {
        try {
          await staging.delete();
        } catch (_) {}
      }
      try {
        if (_downloader != null) {
          await _downloader(WebUrl(plugin.url), staging.path);
        } else {
          await _downloadCs3(WebUrl(plugin.url), staging.path);
        }
        final oldPin = await _store.pinFor(identity);
        final pin = await verifyStagedCs3(
          identity: identity,
          displayName: plugin.name,
          version: plugin.version,
          indexHash: plugin.integrityHash,
          staging: staging,
          store: _store,
          confirm: confirm,
          repoLabel: Uri.tryParse(repoUrl)?.host ?? '',
        );
        // Back up any previous version file of this identity, swap the
        // verified staging file in, pin, then load (native gate re-checks).
        final backups = <(File, File)>[]; // (backup, original)
        await for (final entity in dir.list()) {
          if (entity is! File || !entity.path.endsWith('.cs3')) continue;
          final name = entity.path.split('/').last;
          if (name == fileName) continue;
          if (cloudStreamIdentity(name) != identity) continue;
          final bak = File('${entity.path}.bak');
          if (await bak.exists()) await bak.delete();
          await entity.rename(bak.path);
          backups.add((bak, entity));
        }
        File? sameNameBackup;
        try {
          sameNameBackup = await swapStagedIntoPlace(staging, finalFile);
          await _store.putPin(pin);
          final raw = await _csChannel.invokeMethod<List<dynamic>>(
            'loadPluginFile',
            {'path': finalFile.path},
          );
          _rebuildFrom(raw);
          if (!_matching(plugin.internalName, repoUrl).isNotEmpty &&
              _providers.isEmpty) {
            // Load reported success but registered nothing we can see;
            // keep the file/pin (bundle plugins register lazily) — the
            // native gate already verified the exact bytes.
          }
        } catch (e) {
          await restoreAfterFailedLoad(finalFile, sameNameBackup);
          for (final (bak, original) in backups) {
            try {
              if (await bak.exists()) await bak.rename(original.path);
            } catch (_) {}
          }
          if (oldPin != null) {
            await _store.putPin(oldPin);
          } else {
            await _store.removePin(identity);
          }
          if (e is DexTrustRefused) rethrow;
          ErrorReporting.debug('[cloudstream] installPlugin failed: $e');
          rethrow;
        }
        await discardBackup(sameNameBackup);
        for (final (bak, _) in backups) {
          await discardBackup(bak);
        }
        DexQuarantine.remove(identity);
        _dropUpdatesFor(
          plugin.internalName,
          repoUrl: repoUrl,
          installedVersion: plugin.version,
        );
        if (p != null) {
          final keys = {
            for (final provider in _matching(plugin.internalName, repoUrl))
              _ownKey(provider),
          };
          for (final key in keys) {
            await p.addOwner(ProfileSources.nsCs, key, alreadyOnDevice: false);
          }
        }
        notifyListeners();
      } finally {
        try {
          if (await staging.exists()) await staging.delete();
        } catch (_) {}
      }
    });
  }

  Future<Directory> _cs3Dir() async {
    if (_cs3Directory != null) return _cs3Directory;
    final path = await _csChannel.invokeMethod<String>('cs3Dir');
    if (path == null || path.isEmpty) {
      throw StateError('cs3 directory unavailable');
    }
    return Directory(path);
  }

  Future<void> _downloadCs3(WebUrl url, String savePath) async {
    final dio = sl.get<Dio>();
    await downloadDexFileCapped(
      dio,
      url,
      savePath,
      options: Options(
        receiveTimeout: const Duration(minutes: 3),
        sendTimeout: const Duration(minutes: 3),
        connectTimeout: const Duration(seconds: 30),
      ),
    );
  }

  /// Explicit acceptance of a quarantined .cs3: pin as legacy-origin and
  /// load it. Rolls the pin back when the load fails.
  Future<void> acceptQuarantined(DexQuarantineEntry entry) async {
    if (entry.reason == DexTrustReason.unreadable || entry.hash.isEmpty) {
      throw DexTrustRefused(
        DexTrustReason.unreadable,
        displayName: entry.displayName,
      );
    }
    final oldPin = await _store.pinFor(entry.identity);
    await _store.putPin(
      DexTrustPin(
        identity: entry.identity,
        hash: entry.hash,
        signers: const [],
        code: entry.code,
        origin: entry.reason == DexTrustReason.legacyUnpinned ||
                entry.reason == DexTrustReason.pinStoreCorrupt
            ? DexTrustOrigin.legacy
            : DexTrustOrigin.userConfirmed,
        pinnedAtMs: _store.clock.now().millisecondsSinceEpoch,
      ),
    );
    try {
      final raw = await _csChannel.invokeMethod<List<dynamic>>(
        'loadPluginFile',
        {'path': entry.filePath},
      );
      _rebuildFrom(raw);
      DexQuarantine.remove(entry.identity);
      notifyListeners();
    } catch (e) {
      if (oldPin != null) {
        await _store.putPin(oldPin);
      } else {
        await _store.removePin(entry.identity);
      }
      rethrow;
    }
  }

  /// Uninstalls one plugin and its sources — repo-scoped via [repoUrl], so a
  /// same-named plugin from another repo is left intact. Rebuilds.
  Future<void> uninstallPlugin(
    CsPluginMeta plugin, {
    RepoUrl repoUrl = const RepoUrl(''),
  }) async {
    if (!_platform.isAndroid) return;
    _requireOwnList();
    final p = profiles;
    if (p != null) {
      // Take it off this profile; delete the file only when nobody has it left.
      final keys = {
        for (final provider in _matching(plugin.internalName, repoUrl))
          if (_owned(provider)) _ownKey(provider),
      };
      var lastOwner = keys.isEmpty;
      for (final key in keys) {
        if (await p.removeOwner(ProfileSources.nsCs, key)) lastOwner = true;
      }
      if (!lastOwner) {
        notifyListeners();
        return;
      }
    }
    try {
      final raw = await _csChannel.invokeMethod<List<dynamic>>(
        'uninstallPlugin',
        {
          'internalName': plugin.internalName,
          'url': plugin.url,
          'repoUrl': repoUrl,
        },
      );
      _rebuildFrom(raw);
      final tag = repoUrl.isEmpty ? 'legacy' : _csRepoTag(repoUrl);
      final identity = dexIdentity(
        DexEcosystem.cloudstream,
        plugin.internalName,
        tag: tag,
      );
      await _store.removePin(identity);
      DexQuarantine.remove(identity);
      _dropUpdatesFor(plugin.internalName, repoUrl: repoUrl);
      notifyListeners();
    } catch (e) {
      ErrorReporting.debug('[cloudstream] uninstallPlugin failed: $e');
      rethrow;
    }
  }

  /// Lazily fetches a repo's catalog if it isn't loaded yet (e.g. a repo added
  /// before per-plugin install existed). Best-effort; safe to call repeatedly.
  Future<void> ensureCatalog(WebUrl url) async {
    if (!_platform.isAndroid || url.isEmpty) return;
    final repo = _repos.firstWhere(
      (r) => (r['url'] ?? '').toString() == url,
      orElse: () => const {},
    );
    if (repo.isEmpty) return;
    if (_catalogOf(Map<String, dynamic>.from(repo)).isNotEmpty) return;
    try {
      final info = await _csChannel.invokeMethod<Map<dynamic, dynamic>>(
        'addRepo',
        {'url': url},
      );
      _upsertRepo(info, fallbackUrl: url);
      notifyListeners();
    } catch (e) {
      ErrorReporting.debug('[cloudstream] ensureCatalog failed: $e');
    }
  }

  /// Parses the repo owner from [url]: the GitHub owner for
  /// `raw.githubusercontent.com/<owner>/...` or `github.com/<owner>/...`,
  /// otherwise the URL host. Empty when unparseable.
  String _ownerOf(WebUrl url) {
    if (url.isEmpty) return '';
    final uri = Uri.tryParse(url);
    if (uri == null) return '';
    final host = uri.host.toLowerCase();
    if (host == 'raw.githubusercontent.com' ||
        host == 'github.com' ||
        host == 'www.github.com') {
      if (uri.pathSegments.isNotEmpty && uri.pathSegments.first.isNotEmpty) {
        return uri.pathSegments.first;
      }
    }
    return uri.host;
  }

  /// Adds a CloudStream repo by [url], fetching + persisting its catalog. Does
  /// NOT install anything — the user installs plugins one by one via
  /// [installPlugin]. Returns the number of installable plugins the repo
  /// advertises. No-op on non-Android.
  Future<int> addRepo(WebUrl rawUrl, {bool claim = true}) async {
    if (!_platform.isAndroid) return 0;
    // [claim] false is the mega-repo bridge: a plugin registering more repos
    // while it loads must not hand them to whoever is signed in.
    if (claim) _requireOwnList();
    // Tidy the paste first: a link copied out of chat or a browser arrives
    // wrapped in <>/quotes, with a trailing full stop, or with no scheme at
    // all — and the native fetch rejects anything java.net.URL won't parse.
    // A bare short code is resolved here too, so the URL that gets stored and
    // looked up below is the real repo URL (and an already-installed repo is
    // caught as a duplicate).
    final url = await resolveCsRepoUrl(rawUrl);
    try {
      // Equivalence-aware (ronde 46, the ronde-45 MEDIUM-2 lesson): the
      // same repository stored in another spelling — refs/heads vs
      // short branch, a CDN mirror, a wrapper, another profile's or a
      // mega-repo plugin's entry — is claimed under its STORED
      // spelling instead of fetching and storing a second catalogue.
      // An exact-spelling re-add keeps the old behaviour (refetch and
      // refresh the catalogue).
      final stored = equivalentStoredRepoUrl(
        SuggestedRepoFormat.cloudstream,
        url,
        [for (final r in _repos) (r['url'] ?? '').toString()],
      );
      if (stored != null && stored != url) {
        final existing = _repos.firstWhere(
          (r) => (r['url'] ?? '').toString() == stored,
          orElse: () => const {},
        );
        final known = _catalogOf(Map<String, dynamic>.from(existing));
        if (known.isNotEmpty) {
          if (claim) {
            await profiles?.addOwner(
              ProfileSources.nsCsRepo,
              stored,
              alreadyOnDevice: true,
            );
          }
          notifyListeners();
          return known.length;
        }
        // Stored but catalogue unknown (e.g. a mega-repo entry whose
        // fetch came back empty): fetch now, but upsert under the
        // stored spelling so the entry is not duplicated.
        final repo = await _csChannel.invokeMethod<Map<dynamic, dynamic>>(
          'addRepo',
          {'url': url},
        );
        _upsertRepo(repo, fallbackUrl: WebUrl(stored), forceUrl: stored);
        if (claim) {
          await profiles?.addOwner(
            ProfileSources.nsCsRepo,
            stored,
            alreadyOnDevice: true,
          );
        }
        notifyListeners();
        final added = _repos.firstWhere(
          (r) => (r['url'] ?? '').toString() == stored,
          orElse: () => const {},
        );
        return _catalogOf(Map<String, dynamic>.from(added)).length;
      }
      final repo = await _csChannel.invokeMethod<Map<dynamic, dynamic>>(
        'addRepo',
        {'url': url},
      );
      final existed = csRepoUrlIsInstalled(_repos, WebUrl(url));
      _upsertRepo(repo, fallbackUrl: WebUrl(url));
      if (claim) {
        await profiles?.addOwner(
          ProfileSources.nsCsRepo,
          url,
          alreadyOnDevice: existed,
        );
      }
      notifyListeners();
      final added = _repos.firstWhere(
        (r) => (r['url'] ?? '').toString() == url,
        orElse: () => const {},
      );
      return _catalogOf(Map<String, dynamic>.from(added)).length;
    } catch (e) {
      ErrorReporting.debug('[cloudstream] addRepo failed: $e');
      rethrow;
    }
  }

  /// Upserts a `{name, url, plugins}` repo map (the native catalog response) into
  /// the persisted list, replacing any existing entry with the same url. Keeps
  /// `files` as the UNION of any legacy file ids and the catalog's file ids so
  /// grouping/delete keep working across the migration. Tolerant of missing keys.
  void _upsertRepo(
    Map<dynamic, dynamic>? repo, {
    required WebUrl fallbackUrl,
    String? forceUrl,
    int? checkedAtMs,
  }) {
    final m = repo == null ? const {} : Map<String, dynamic>.from(repo);
    final repoUrl = forceUrl ?? (m['url'] ?? fallbackUrl).toString();

    final catalog = <Map<String, dynamic>>[];
    final rawPlugins = m['plugins'];
    if (rawPlugins is List) {
      for (final p in rawPlugins) {
        if (p is Map) catalog.add(CsPluginMeta.fromMap(p).toJson());
      }
    }

    // Preserve any legacy/installed file ids from the existing record, then add
    // the catalog's current file ids.
    final files = <String>{};
    final existing = _repos.firstWhere(
      (r) => (r['url'] ?? '').toString() == repoUrl,
      orElse: () => const {},
    );
    final exFiles = existing['files'];
    if (exFiles is List) {
      for (final f in exFiles) {
        files.add('$f');
      }
    }
    final repoTag = _csRepoTag(RepoUrl(repoUrl)); // tag derived from THIS repo's url
    for (final p in catalog) {
      final base = '${p['internalName']}@${p['version']}';
      files.add(
        base,
      ); // legacy un-tagged id (installs from before per-repo tagging)
      files.add('$base@$repoTag'); // current tagged id (this repo's copy)
    }
    // If the native response carried explicit file ids (legacy), keep them too.
    final rawFiles = m['files'];
    if (rawFiles is List) {
      for (final f in rawFiles) {
        files.add('$f');
      }
    }

    final entry = <String, dynamic>{
      'url': repoUrl,
      'name': (m['name'] ?? existing['name'] ?? '').toString(),
      'files': files.toList(),
      // Keep the prior catalog if the new response has none (defensive).
      'catalog': catalog.isNotEmpty
          ? catalog
          : (existing['catalog'] ?? const []),
      if (checkedAtMs != null || existing['checkedAtMs'] != null)
        'checkedAtMs': checkedAtMs ?? existing['checkedAtMs'],
      if (checkedAtMs == null && existing['failedAtMs'] != null)
        'failedAtMs': existing['failedAtMs'],
      if (existing['updates'] is List) 'updates': existing['updates'],
      if (existing['pendingTrust'] is List)
        'pendingTrust': existing['pendingTrust'],
    };
    _repos.removeWhere((r) => (r['url'] ?? '').toString() == repoUrl);
    _repos.add(entry);
    _persistRepos();
  }

  void _persistRepos() {
    _box?.put(
      _reposKey,
      _repos.map((r) => Map<String, dynamic>.from(r)).toList(),
    );
  }

  /// Reads the persisted repo list into [_repos]. Each entry is normalized to
  /// `{url, name, files:[String...]}`.
  void _loadRepos() {
    _repos.clear();
    _disabled.clear();
    _updates.clear();
    _pendingTrust.clear();
    final dis = _box?.get(_disabledKey);
    if (dis is List) {
      for (final d in dis) {
        _disabled.add('$d');
      }
    }
    final raw = _box?.get(_reposKey);
    if (raw is! List) return;
    for (final r in raw) {
      if (r is! Map) continue;
      final m = Map<String, dynamic>.from(r);
      final files = <String>[];
      final rawFiles = m['files'];
      if (rawFiles is List) {
        for (final f in rawFiles) {
          files.add('$f');
        }
      }
      final catalog = <Map<String, dynamic>>[];
      final rawCatalog = m['catalog'];
      if (rawCatalog is List) {
        for (final c in rawCatalog) {
          if (c is Map) catalog.add(Map<String, dynamic>.from(c));
        }
      }
      final repoUrl = (m['url'] ?? '').toString();
      final updates = _parseStoredUpdates(m['updates']);
      final pending = _parseStoredUpdates(m['pendingTrust']);
      _repos.add({
        'url': repoUrl,
        'name': (m['name'] ?? '').toString(),
        'files': files,
        'catalog': catalog,
        if (m['checkedAtMs'] is num) 'checkedAtMs': m['checkedAtMs'],
        if (m['failedAtMs'] is num) 'failedAtMs': m['failedAtMs'],
        'updates': [for (final u in updates) u.toMap()],
        'pendingTrust': [for (final u in pending) u.toMap()],
      });
      if (repoUrl.isNotEmpty && updates.isNotEmpty) {
        _updates[repoUrl] = updates;
      }
      for (final u in pending) {
        if (!_pendingTrust.any(u.sameUpdateAs)) _pendingTrust.add(u);
      }
    }
  }

  bool _bridgeWired = false;

  /// "Mega repo" plugins add a batch of repositories by calling the native
  /// RepositoryManager.addRepository during their load(); the native side
  /// forwards each URL here so it goes through the real [addRepo] (which
  /// dedupes, so re-adds on later boots are harmless).
  ///
  /// Also carries the Cloudflare-challenge push from PluginHost's shared-
  /// client interceptor (see `cfChallengeInterceptor` in PluginHost.kt): a CS
  /// source's HTTP runs through native OkHttp, invisible to the JS-provider
  /// `_looksLikeCfChallenge` check, so a CF-gated CS source used to just
  /// vanish from Z Mode matching with no icon and no way to solve. Feeding it
  /// into the SAME `CfSolveNeeded` latch that path uses means every UI that
  /// already reads that latch (Detail's blocked screen, the source picker's
  /// row shield, Z Mode's `cfBlockedUrl`) picks CS sources up for free.
  void _wireRepoAddedBridge() {
    if (_bridgeWired) return;
    _bridgeWired = true;
    _csChannel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'onRepoAdded':
          final url = call.arguments as String?;
          if (url != null && url.isNotEmpty) {
            try {
              await addRepo(WebUrl(url), claim: false);
            } catch (e) {
              ErrorReporting.debug('[cloudstream] mega-repo addRepo failed: $e');
            }
          }
          break;
        case 'onCfChallenge':
          final args = call.arguments;
          if (args is Map) handleCfChallenge(args);
          break;
      }
      return null;
    });
  }

  /// Handles PluginHost's native → Dart Cloudflare-challenge push (the
  /// `onCfChallenge` case above) — pulled out so a test can call it directly
  /// instead of simulating a full platform-channel round trip. Flags [args]'s
  /// host in the SAME `CfSolveNeeded` latch the JS-provider path uses, once
  /// its best-effort `sourceId` (PluginHost's native resolution key) is
  /// translated to the `cs:`-prefixed id Z Mode actually keys everything on.
  @visibleForTesting
  void handleCfChallenge(Map<dynamic, dynamic> args) {
    final host = args['host'] as String?;
    final url = args['url'] as String?;
    final apiKey = args['sourceId'] as String?;
    if (host == null || host.isEmpty || url == null || url.isEmpty) return;
    CfSolveNeeded.needsSolve(
      HostName(host),
      WebUrl(url),
      sourceId: SourceId.fromNullable(apiKey == null ? null : _sourceIdForHostKey(apiKey)),
    );
  }

  /// Reverses [CloudStreamProvider.hostKey] back to the `cs:`-prefixed
  /// [CloudStreamProvider.sourceId] Z Mode actually keys everything on.
  /// PluginHost.kt's `search()` only knows the native resolution key (the
  /// `hostKey` it was called with); it has no way to know the Dart-side id
  /// built from it. Null when nothing installed matches (source since
  /// uninstalled, or the challenge came from a call this bridge doesn't tag).
  String? _sourceIdForHostKey(String hostKey) {
    for (final p in _providers.values) {
      if (p.hostKey == hostKey) return p.sourceId;
    }
    return null;
  }

  /// Loads any cached/installed plugins into the provider set AND reads the
  /// persisted repo list into memory. No-op (channel) on non-Android; failures
  /// are swallowed so a missing native channel can't break startup.
  Future<void> loadInstalled() async {
    _loadRepos();
    if (!_platform.isAndroid) {
      notifyListeners();
      return;
    }
    _wireRepoAddedBridge();
    try {
      // DEX trust gate (ronde 52): verify every cached .cs3 against its
      // pin; legacy/mismatched files are quarantined, not loaded.
      final dir = await _cs3Dir();
      final verified = await verifyInstalledCs3Dir(dir: dir, store: _store);
      final raw = await _csChannel.invokeMethod<List<dynamic>>('listSources', {
        'files': [for (final f in verified) f.path.split('/').last],
      });
      _rebuildFrom(raw);
      _migrateLegacyRepo();
    } catch (e) {
      ErrorReporting.debug('[cloudstream] listSources failed: $e');
    }
    notifyListeners();
  }

  /// One-time migration for repos saved before file-based attribution existed:
  /// if there's exactly one persisted repo and it has no `files`, attribute all
  /// loaded sources to it (so they group under the real repo + get the ⋮ menu
  /// instead of falling into "Other"). Multi-repo legacy installs re-add to fix.
  void _migrateLegacyRepo() {
    if (_repos.length != 1) return;
    final files = _repos[0]['files'];
    if (files is List && files.isNotEmpty) return;
    final stamped = _providers.values
        .map((p) => p.sourcePlugin)
        .whereType<String>()
        .toList();
    if (stamped.isEmpty) return;
    _repos[0]['files'] = stamped;
    _persistRepos();
  }

  /// Rebuilds the provider set from a raw native `listSources`-shaped payload
  /// — pulled out so a test can call it directly instead of a full
  /// platform-channel round trip (native isn't reachable from a test host).
  @visibleForTesting
  void rebuildFromForTest(List<dynamic>? raw) => _rebuildFrom(raw);

  void _rebuildFrom(List<dynamic>? raw) {
    _providers.clear();
    final all = <Map<String, dynamic>>[
      for (final e in raw ?? const [])
        if (e is Map) Map<String, dynamic>.from(e),
    ];
    // Collapse stale duplicates: the same plugin (same internalName + same repo
    // tag) left on disk at multiple versions — e.g. an update whose old `.cs3`
    // wasn't cleaned up — would otherwise load twice and show as identical twins
    // in the picker. Keep only the HIGHEST version per (internalName, tag).
    // Entries without a file id (unique `cs:<name>` sources) pass through
    // untouched; a different repo (different tag) keeps its own copy, so
    // genuinely-distinct same-named sources from different repos still both show.
    final byIdentity = <String, Map<String, dynamic>>{};
    final entries = <Map<String, dynamic>>[];
    for (final m in all) {
      final sp = (m['sourcePlugin'] as String?) ?? '';
      if (sp.isEmpty) {
        entries.add(m);
        continue;
      }
      final parts = sp.split('@');
      final internal = parts.isNotEmpty ? parts[0] : sp;
      final ver = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
      final tag = parts.length > 2 ? parts.sublist(2).join('@') : '';
      // Group by the RESOLVED repo (what the user sees as the label), so two
      // copies that both read e.g. "(Phisher Repo)" collapse even when a past
      // update left them under slightly different file tags. Falls back to the
      // raw tag when no persisted repo claims the file — a genuinely different
      // repo resolves to a different label and is kept separately.
      final repo = _repoLabelFor(sp) ?? tag;
      // Include the source NAME in the key. A "bundle" plugin registers MANY
      // MainAPIs under ONE file id (e.g. CNC Verse → Netflix, Disney, Hotstar…);
      // keying by (internalName, repo) alone collapsed all of them to a single
      // entry. Keying by (internalName, repo, name) still collapses genuine
      // stale-version twins (same plugin file left on disk twice registers the
      // SAME names, so they still merge to the newest) while keeping a bundle's
      // distinct sources apart.
      final name = (m['name'] as String?) ?? '';
      final key = '$internal|$repo|$name';
      final existing = byIdentity[key];
      if (existing == null) {
        byIdentity[key] = m;
      } else {
        final eParts = ((existing['sourcePlugin'] as String?) ?? '').split('@');
        final eVer = eParts.length > 1 ? (int.tryParse(eParts[1]) ?? 0) : 0;
        if (ver > eVer) byIdentity[key] = m; // keep the newer of the two
      }
    }
    entries.addAll(byIdentity.values);
    // Count display-name occurrences first, so ONLY genuine collisions get the
    // file-id identity. Unique-named sources keep their `cs:<name>` id (and their
    // persisted enable/health/history state) completely untouched.
    final nameCounts = <String, int>{};
    for (final m in entries) {
      final n = (m['name'] ?? '').toString();
      if (n.isNotEmpty) nameCounts[n] = (nameCounts[n] ?? 0) + 1;
    }
    final isTv =
        sl.isRegistered<AppMode>() &&
        sl<AppMode>().isTv;
    for (final m in entries) {
      final name = (m['name'] ?? '').toString();
      if (name.isEmpty) continue;
      // The TV only plays video. Comic-site plugins that call themselves
      // Anime would otherwise be tried by Auto Resolve and open a comic page.
      if (isTv && _isComicSite(WebUrl((m['mainUrl'] ?? '').toString()))) continue;
      final types = <String>[];
      final rawTypes = m['types'];
      if (rawTypes is List) {
        for (final t in rawTypes) {
          types.add('$t');
        }
      }
      final sourcePlugin = (m['sourcePlugin'] as String?);
      // Disambiguate only when another installed source shares this name AND we
      // have a unique file id to identify it by.
      final dup =
          (nameCounts[name] ?? 0) > 1 &&
          sourcePlugin != null &&
          sourcePlugin.isNotEmpty;
      final provider = CloudStreamProvider(
        name: name,
        lang: (m['lang'] ?? '').toString(),
        types: types,
        sourcePlugin: sourcePlugin,
        disambiguate: dup,
        repoLabel: dup ? _repoLabelFor(sourcePlugin) : null,
        // Absent on an older native build (pre this field) → '', same as a
        // plugin that genuinely declares no mainUrl.
        mainUrl: WebUrl((m['mainUrl'] ?? '').toString()),
      );
      _providers[provider.sourceId] = provider;
    }
  }

  /// A short label for the repo owning [sourcePlugin] (matched via the persisted
  /// repo records' file ids), shown to tell same-named sources apart. Null when
  /// no persisted repo claims it — the UI then falls back to the file tag.
  String? _repoLabelFor(String? sourcePlugin) {
    if (sourcePlugin == null || sourcePlugin.isEmpty) return null;
    // Tagged file id ("name@version@tag"): the owning repo is the ONE whose url
    // hashes to that tag — not just any repo that lists the name. This is what
    // makes a phisher install read "Phisher", not whichever repo sorts first.
    if ('@'.allMatches(sourcePlugin).length >= 2) {
      final tag = sourcePlugin.substring(sourcePlugin.lastIndexOf('@') + 1);
      for (final r in _repos) {
        if (_csRepoTag(RepoUrl((r['url'] ?? '').toString())) == tag) {
          final nm = (r['name'] ?? '').toString();
          if (nm.isNotEmpty) return nm;
        }
      }
      return null;
    }
    // Legacy un-tagged id: best-effort first repo that lists it.
    for (final r in _repos) {
      final files = r['files'];
      if (files is List && files.any((f) => '$f' == sourcePlugin)) {
        final nm = (r['name'] ?? '').toString();
        if (nm.isNotEmpty) return nm;
      }
    }
    return null;
  }
}

/// Plugins for comic sites that declare a video type (Comix says Anime).
const _kComicHosts = {'comix.to'};

/// Whether [mainUrl] is one of [_kComicHosts] or a subdomain of one.
bool _isComicSite(WebUrl mainUrl) {
  final host = Uri.tryParse(mainUrl)?.host.toLowerCase() ?? '';
  return _kComicHosts.any((h) => host == h || host.endsWith('.$h'));
}
