// God-file ronde 4: anggota statis diekstrak jadi top-level di
// library terpisah, tanpa perubahan perilaku.
import 'dart:async';
import '../../core/di/injector.dart';
import '../../core/discord/discord_presence.dart';
import '../../core/discord/discord_rpc.dart';
import '../../core/metadata/episode_metadata_service.dart';
import '../../core/models/episode.dart';
import '../../core/models/episode_title.dart';
import '../../core/models/provider_info.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/filler_service.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/title_prefs.dart';
import '../../core/playback/source_selection.dart';
import '../../core/ui/data_saver_prefs.dart';
import '../../core/playback/subtitle_encode_skew.dart';
import '../../core/repository/catalogue_repository.dart';
import '../../core/repository/source_repository.dart';
import '../../core/stremio/stremio_ref.dart';
import '../../core/tv/tv_playback_failure.dart';
import '../../core/zmode/playback_resolver.dart';
import '../../core/zmode/source_matcher.dart';
import '../../core/playback/tv_track_helpers.dart';
import '../../core/playback/watch_history.dart';
import '../../core/torrent/torrent_prefs.dart';
import '../../core/torrent/torrent_service.dart';
import '../../core/torrent/torrent_util.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'tv_native_state.dart';

/// The running resolve's snapshot first, so the picker doesn't start a new
/// lookup (that replaces the plugin's link session and kills the mirrors
/// still arriving). Falls back to a resolve only when the snapshot is empty.
Future<List<VideoSource>> tvNativeSnapshotOrResolve(WebUrl url) async {
  if (sl.isRegistered<CatalogueRepository>()) {
    try {
      final polled = await sl<CatalogueRepository>()
          .polledSources(EpisodeUrl(url), sourceId: tvNativeSourceId)
          .timeout(pollSnapshotTimeout);
      if (polled.sources.isNotEmpty) return polled.sources;
    } catch (_) {
      // Resolve below.
    }
  }
  return resolve!(EpisodeUrl(url));
}
/// Bakes a provider's subtitle timing skew into local files, as the phone
/// player does. A failure keeps the raw source.
Future<VideoSource> tvNativeWithSkewedSubtitles(VideoSource src) async {
  if ((src.subtitleSkewSeconds ?? 0).abs() < 0.05) return src;
  try {
    return await materializeSkewedSubtitles(src);
  } catch (e) {
    ErrorReporting.debug('[TvNativePlayer] subtitle skew failed · $e');
    return src;
  }
}
Future<List<VideoSource>> tvNativePrepareSources(
  List<VideoSource> sources,
) =>
    // In parallel: the native mirror walk waits at most 30 s on this list,
    // and each skewed mirror may download several subtitle files.
    Future.wait([for (final source in sources) tvNativeWithSkewedSubtitles(source)]);
/// Human label for a mirror in the Server picker, built like the phone and
/// PC Sources sheet: the provider's own name (else "Server N"), then Sub /
/// Dub / Raw with the audio language when known, then the resolution. Two
/// servers with the same name ("Vidstream") then read "Vidstream · Sub" and
/// "Vidstream · Dub". Parts the name already contains are not repeated.
String tvNativeServerLabel(VideoSource src, int i) {
  final name = src.label?.trim();
  final base = (name != null && name.isNotEmpty) ? name : 'Server ${i + 1}';
  final lower = base.toLowerCase();
  final parts = <String>[base];
  final audio = tvNativeAudioTag(src);
  if (audio != null && !tvNativeContainsWord(lower, audio.toLowerCase())) {
    parts.add(audio);
  }
  final q = src.quality?.trim() ?? '';
  if (q.isNotEmpty &&
      q.toLowerCase() != 'auto' &&
      !lower.contains(q.toLowerCase())) {
    parts.add(q);
  }
  return parts.join(' · ');
}
/// "Sub", "Dub" or "Raw" for [src], with its audio language in brackets
/// when the provider gave one ("Dub (English)", "Dub (EN)"). Null when the
/// source says nothing about its audio.
String? tvNativeAudioTag(VideoSource src) {
  final kind = switch (src.kind) {
    AudioKind.sub => 'Sub',
    AudioKind.dub => 'Dub',
    AudioKind.raw => 'Raw',
    AudioKind.unknown => null,
  };
  final rawLang = src.audioLang?.trim() ?? '';
  final lang = rawLang.length <= 3 ? rawLang.toUpperCase() : rawLang;
  if (kind == null) return lang.isEmpty ? null : lang;
  return lang.isEmpty ? kind : '$kind ($lang)';
}
/// Whether [word] (lower case) appears in [text] (lower case) as a whole
/// word, so "Dub" is found in "HD-1 (Dub)" but not in "Dubai".
bool tvNativeContainsWord(String text, String word) {
  // Only the first word of the tag ("dub" of "dub (english)") matters.
  final head = word.split(' ').first;
  return RegExp('\\b${RegExp.escape(head)}\\b').hasMatch(text);
}
Map<String, dynamic> tvNativeSrcMap(VideoSource src) => {
  'url': src.url,
  'headers': src.headers ?? const <String, String>{},
  'mimeType': tvNativeMimeFor(src),
  // The mobile Quality menu keys off per-source quality; carry it through so
  // the native Quality menu can list distinct resolutions.
  'quality': src.quality ?? '',
  // Shown by the native Info panel: the server's own name and its audio
  // ("Sub", "Dub (English)"); empty when the source doesn't say.
  'serverName': src.label?.trim() ?? '',
  'audioTag': tvNativeAudioTag(src) ?? '',
  // Sub/Dub of this mirror, for the phone remote's Sources list.
  if (src.kind != AudioKind.unknown) 'kind': src.kind.name,
  'subtitleSkewSeconds': src.subtitleSkewSeconds ?? 0.0,
  'subtitleSkewAfterSeconds': src.subtitleSkewAfterSeconds ?? 0.0,
  // ClearKey DRM (base64url kid/key) for encrypted CENC/DASH channels; the
  // native TV player builds an ExoPlayer clearkey session when present.
  if (src.isDrm) 'drmKid': src.drmKid,
  if (src.isDrm) 'drmKey': src.drmKey,
  'subtitles': [
    for (final s in src.subtitles)
      {'url': s.url, 'lang': s.lang, 'label': s.label ?? s.lang},
  ],
};
/// Swap `tvNativeEpisodes` to [category] when URL rewrite can't express the cut.
/// Returns the index to resolve (clamped if the other list is shorter).
Future<int> tvNativeEnsureEpisodesForCategory(
  int index,
  String category,
) async {
  if (index < 0 || index >= tvNativeEpisodes.length) return index;
  final current = tvNativeEpisodes[index];
  if (!categorySwitchNeedsEpisodeRefetch(current.url, category)) {
    return index;
  }
  if (tvNativeShowUrl == null) return index;
  try {
    final other = await sl<CatalogueRepository>().episodes(
      WebUrl(tvNativeShowUrl!),
      category: category,
      sourceId: tvNativeSourceId,
    );
    if (other.isEmpty) return index;
    tvNativeEpisodes = await tvNativeEnrichEpisodes(other);
    return index < tvNativeEpisodes.length ? index : 0;
  } catch (_) {
    return index;
  }
}
Future<VideoSource?> tvNativeResolveSource(
  Episode ep, {
  String? category,
}) async {
  final session = tvNativeSession;
  final cat = category ?? tvNativeCategory;
  try {
    final url = tvEpisodeUrl(ep.url, cat);
    final progressive = progressiveSources;
    final sources = progressive != null
        ? await progressive.first(WebUrl(url), cat)
        : await resolve!(EpisodeUrl(url));
    if (tvNativeSession != session) return null;
    // A Stremio title replays the link the viewer picked last time.
    final saved =
        tvNativeSourceId == stremioSourceId && sl.isRegistered<TitlePrefsStore>()
        ? sl<TitlePrefsStore>().preferredStremioLink(
            EpisodeUrl(ep.url),
            sources,
            showUrl: tvNativeShowUrl,
          )
        : null;
    final picked =
        saved ??
        pickDefault(
          sources,
          prefer: cat == 'dub' ? AudioKind.dub : AudioKind.sub,
          preferQuality: DataSaverPrefs.effectiveQuality(
            (tvNativeShowUrl != null && sl.isRegistered<TitlePrefsStore>()
                    ? sl<TitlePrefsStore>().quality(
                        tvNativeSourceId,
                        tvNativeShowUrl!,
                      )
                    : null) ??
                sl<PlaybackPrefs>().defaultQuality,
          ),
        );
    if (picked == null && sources.isEmpty) {
      lastFailureState ??= const TvPlaybackLoadFailure(
        TvPlaybackLoadFailureKind.episodeNotAvailable,
      );
    }
    return picked;
  } on NoSourceMatch catch (e) {
    if (tvNativeSession != session) return null;
    lastFailureState ??= classifyPlaybackError(
      e,
      mode: playbackContentMode(showUrl: tvNativeShowUrl),
    );
    rethrow;
  } on EpisodeNotAvailable catch (e) {
    if (tvNativeSession != session) return null;
    lastFailureState ??= classifyPlaybackError(
      e,
      mode: playbackContentMode(showUrl: tvNativeShowUrl),
    );
    rethrow;
  } catch (_) {
    if (tvNativeSession != session) return null;
    lastFailureState ??= TvPlaybackLoadFailure(
      TvPlaybackLoadFailureKind.generic,
      mode: playbackContentMode(showUrl: tvNativeShowUrl),
    );
    rethrow;
  }
}
void tvNativeStopProgressiveSources() {
  final lookup = progressiveSources;
  progressiveSources = null;
  if (lookup != null) unawaited(lookup.dispose());
}
/// A URL ExoPlayer can tvNativePlay: a magnet/.torrent is streamed through the shared
/// [TorrentService] (libtorrent → a local http:// stream) exactly like the phone
/// player does; anything else passes through unchanged. Returns null on
/// torrent failure / Wi-Fi-only.
Future<String?> tvNativePlayableUrl(
  WebUrl url, {
  int? fileIndex,
  int? episode,
}) async {
  if (!isTorrentUrl(url)) return url;
  final session = tvNativeSession;
  tvNativeStopTorrent();
  try {
    final torrents = sl<TorrentService>();
    final t = await torrents.startStream(
      ResourceUri(url),
      allowMobileData: DataSaverPrefs.effectiveAllowMobileData(
        sl<TorrentPrefs>().allowMobileData,
      ),
      fileIndex: fileIndex,
      episode: episode,
    );
    if (tvNativeSession != session) {
      await torrents.stop(t.id);
      return null;
    }
    torrentId = TorrentId(t.id);
    return t.localUrl;
  } catch (_) {
    return null;
  }
}
void tvNativeStopTorrent() {
  final id = torrentId;
  if (id != null) {
    sl<TorrentService>().stop(EntityId(id));
    torrentId = null;
  }
}
Map<String, dynamic> tvNativeStreamPayload(VideoSource src, int positionMs) =>
    {...tvNativeSrcMap(src), 'positionMs': positionMs};
void tvNativeSaveProgress(
  int index,
  int posMs,
  int durMs, {
  bool completed = false,
}) {
  if (index < 0 || index >= tvNativeEpisodes.length || durMs <= 0 || posMs <= 0) {
    return;
  }
  final ep = tvNativeEpisodes[index];
  tvNativeResume?.save(
    tvNativeSourceId,
    tvNativeShowId,
    EpisodeId(ep.id),
    Duration(milliseconds: posMs),
    Duration(milliseconds: durMs),
  );
  sl<WatchHistory>().save(
    HistoryEntry(
      sourceId: tvNativeSourceId,
      showId: ShowId(tvNativeShowId),
      showTitle: tvNativeShowTitle,
      cover: tvNativeCover,
      coverHeaders: tvNativeCoverHeaders,
      showUrl: ShowUrl(tvNativeShowUrl ?? ''),
      category: tvNativeCategory,
      episodeId: EpisodeId(ep.id),
      episodeNumber: ep.number,
      episodeUrl: EpisodeUrl(ep.url),
      position: Duration(milliseconds: posMs),
      duration: Duration(milliseconds: durMs),
      updatedAt: DateTime.now().millisecondsSinceEpoch,
      malId: tvNativeMalId,
    ),
    flush: true,
  );
  tracker?.maybeScrobble(
    index: index,
    episode: ep,
    positionMs: posMs,
    durationMs: durMs,
    force: completed,
  );
  ErrorReporting.debug('[TvNativePlayer] saved ep=${ep.id} pos=$posMs');
}
/// Push a "Watching" Discord presence (show + episode) for [ep]. The native
/// TV Activity can't reach Discord itself, so the Dart isolate announces on
/// launch and on every episode switch — same shape as the phone player
/// (player_controller.dart). No-op when Discord isn't wired up / a title is
/// missing; the service itself also drops it when disabled/incognito.
void tvNativeAnnounceWatching(
  Episode ep, {
  int positionMs = 0,
  int durationMs = 0,
  bool playing = true,
}) {
  if (tvNativeShowTitle.isEmpty || !sl.isRegistered<DiscordRpc>()) return;
  if (durationMs <= 0) return;
  unawaited(
    sl<DiscordRpc>().setWatching(
      title: tvNativeShowTitle,
      episodeLabel: discordEpisodeLabel(ep),
      posterUrl: tvNativeCover,
      position: Duration(milliseconds: positionMs),
      duration: Duration(milliseconds: durationMs),
      playing: playing,
    ),
  );
}
/// Drop Watching when the player exits so the profile status actually
/// disappears (the detail screen underneath will not re-fire browsing).
void tvNativeAnnounceBrowsing() {
  if (!sl.isRegistered<DiscordRpc>()) return;
  sl<DiscordRpc>().clear(delay: DiscordRpc.playerExitClearDelay);
}
/// Display name of the provider that actually serves episode [index] in
/// [category]: under Z Mode that is the resolver's winner, not 'zm'. Same
/// lookup the phone player's info overlay uses. Falls back to the raw id.
String tvNativeProviderName(int index, String category) {
  var id = tvNativeSourceId;
  try {
    if (sl.isRegistered<PlaybackResolver>() &&
        index >= 0 &&
        index < tvNativeEpisodes.length) {
      final winner = sl<PlaybackResolver>().resolvedSourceId(
        EpisodeUrl(tvEpisodeUrl(tvNativeEpisodes[index].url, category)),
        category: category,
      );
      if (winner != null && winner.isNotEmpty) id = SourceId(winner);
    }
    if (sl.isRegistered<SourceRepository>()) {
      final name = sl<SourceRepository>().displayName(id);
      if (name.isNotEmpty) return name;
    }
  } catch (e) {
    ErrorReporting.warning('source display name failed: $e', context: 'player');
  }
  return id;
}
/// Top-left label under the show title, e.g. "Episode 3 · Real Name".
String tvNativeTvNativeEpisodeLabel(Episode ep) => episodePresenceDetails(ep) ?? '';
/// Per-index filler flags for the native player (source flags and Tenrai episode numbers).
List<bool> tvNativeTvNativeFillerFlags(List<Episode> episodes, Set<int> fillers) => [
  for (final episode in episodes) isFillerEpisode(episode, fillers),
];
Future<List<Episode>> tvNativeEnrichEpisodes(
  List<Episode> episodes, {
  MalId? malId,
  TmdbId? tmdbId,
  bool tmdbIsTv = false,
  bool anime = false,
}) async {
  if (!sl.isRegistered<EpisodeMetadataService>()) return episodes;
  try {
    // Playback waits on this (the native Activity gets its episode labels
    // once, at open), so keep it short — a cold cache on a slow TV would
    // otherwise sit on a black screen. Timing out throws into the catch
    // below and we tvNativePlay with the source's own titles.
    return await sl<EpisodeMetadataService>()
        .enrich(
          episodes: episodes,
          type: anime ? ProviderType.anime : ProviderType.movie,
          malId: malId,
          tmdbId: tmdbId,
          tmdbIsTv: tmdbIsTv,
        )
        .timeout(metaWait);
  } catch (_) {
    return episodes;
  }
}
/// Same container→MIME hinting the Flutter player uses (tokenized URLs have no
/// extension, so an explicit MIME builds the right MediaSource).
String? tvNativeMimeFor(VideoSource src) {
  final u = src.url.toLowerCase();
  if (src.container == SourceContainer.hls || u.contains('.m3u8')) {
    return 'application/x-mpegURL';
  }
  if (u.contains('.mpd')) return 'application/dash+xml';
  if (u.contains('.mp4')) return 'video/mp4';
  return null;
}
