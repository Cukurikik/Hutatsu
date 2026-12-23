// God-file ronde 4: anggota statis diekstrak jadi top-level di
// library terpisah, tanpa perubahan perilaku.
import 'dart:async';
import 'package:flutter/services.dart';
import '../../core/di/injector.dart';
import '../../core/stremio/stremio_ref.dart';
import '../../core/discord/discord_rpc.dart';
import '../../core/live_activity/local_live_activity.dart';
import '../../core/discord/discord_presence.dart';
import '../../core/share/share_link.dart';
import '../../core/models/provider_info.dart';
import '../../core/models/episode.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/title_prefs.dart';
import '../../core/playback/source_selection.dart';
import '../../core/playback/subtitle_download_service.dart';
import '../../core/playback/subtitle_language.dart';
import '../../core/playback/subtitle_encode_skew.dart';
import '../../core/playback/subtitle_font_stage.dart';
import '../../core/playback/tv_track_helpers.dart';
import '../../core/playback/watch_history.dart';
import '../../core/theme/subtitle_font_service.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'phone_playback_launch.dart';
import 'phone_playback_args.dart';
import 'phone_native_state.dart';
import 'phone_native_play.dart';

void phoneNativePushDiscordPresence(Map<String, dynamic>? args) {
  if (phoneNativeClosed?.isCompleted != false ||
      phoneNativePeek ||
      args == null ||
      !sl.isRegistered<DiscordRpc>()) {
    return;
  }
  final index = (args['index'] as num?)?.toInt() ?? -1;
  final duration = (args['durationMs'] as num?)?.toInt() ?? 0;
  final title = phoneNativeShowTitle.isNotEmpty ? phoneNativeShowTitle : phoneNativeScrobbleTitle ?? '';
  if (index < 0 ||
      index >= phoneNativeEpisodes.length ||
      duration <= 0 ||
      title.isEmpty) {
    return;
  }
  unawaited(
    sl<DiscordRpc>().setWatching(
      title: title,
      episodeLabel: discordEpisodeLabel(
        phoneNativeEpisodes[index],
        fallbackNumber: index + 1,
      ),
      posterUrl: phoneNativeCover,
      position: Duration(
        milliseconds: ((args['positionMs'] as num?)?.toInt() ?? 0).clamp(
          0,
          1 << 62,
        ),
      ),
      duration: Duration(milliseconds: duration),
      playing: args['playing'] == true,
      openUrl: WebUrl.fromNullable(ShareLink.watchUrl(
        sourceId: phoneNativeSourceId,
        url: WebUrl.fromNullable(phoneNativeShowUrl),
        title: title,
        type: (phoneNativeScrobbleTitle != null || phoneNativeMalId != null)
            ? ProviderType.anime
            : ProviderType.movie,
        cover: phoneNativeCover,
      )),
    ),
  );
}
/// Ronde 72: feed the local-playback Live Activity. provenSafe comes
/// from the genre/adult evidence threaded from the detail screen;
/// entry points without that data stay generic even opted in.
void phoneNativePushLocalLiveActivity(Map<String, dynamic>? args) {
  if (phoneNativeClosed?.isCompleted != false ||
      phoneNativePeek ||
      args == null ||
      !sl.isRegistered<LocalLiveActivity>()) {
    return;
  }
  final index = (args['index'] as num?)?.toInt() ?? -1;
  if (index < 0 || index >= phoneNativeEpisodes.length) return;
  sl<LocalLiveActivity>().onPlaybackChanged(
    PlaybackActivityInput(
      title: phoneNativeShowTitle.isNotEmpty ? phoneNativeShowTitle : phoneNativeScrobbleTitle ?? '',
      episodeLabel:
          discordEpisodeLabel(phoneNativeEpisodes[index], fallbackNumber: index + 1) ??
          '',
      playing: args['playing'] == true,
      positionMs: ((args['positionMs'] as num?)?.toInt() ?? 0).clamp(
        0,
        1 << 62,
      ),
      durationMs: (args['durationMs'] as num?)?.toInt() ?? 0,
      provenSafe: phoneNativeProvenSafeTitle,
    ),
  );
}
Map<String, dynamic>? phoneNativeCallArgs(MethodCall call) {
  final raw = call.arguments;
  return raw is Map ? raw.cast<String, dynamic>() : null;
}
Future<Map<String, dynamic>?> phoneNativeResolveEpisode(int index) async {
  final session = phoneNativeSessionId;
  final category = phoneNativeCategory;
  final ep = phoneNativeEpisodes[index];
  final seed = !seedUsed && seedSource != null && index == phoneNativeStartIndex
      ? seedSource
      : null;
  if (seed != null) seedUsed = true;
  final sources = seed == null
      ? await phoneNativePhoneNativeResolveSources(ep)
      : <VideoSource>[seed];
  final prepared = phoneNativeRememberEngineSources(
    index,
    await phoneNativePrepareSources(sources),
    session: session,
    category: category,
  );
  if (session != phoneNativeSessionId || category != phoneNativeCategory || prepared.isEmpty) {
    return null;
  }
  if (phoneNativeSourceId == stremioSourceId) stremioSources[index] = prepared;
  final src0 = seed == null ? phoneNativePickSource(prepared, ep) : prepared.first;
  if (src0 == null) return null;
  var src = src0;
  // Keyless auto-download for subtitle-less sources: the native player has
  // no fetch of its own, so mirror the built-in player's silent fallback
  // here at resolve time (URL-handed, like the TV player — no temp files).
  final scheme = Uri.tryParse(src.url)?.scheme;
  if ((scheme == 'http' || scheme == 'https') &&
      src.subtitles.isEmpty &&
      sl<PlaybackPrefs>().autoDownloadSubtitles) {
    final prefLang = languageByPref(
      sl<PlaybackPrefs>().preferredSubtitleLanguage,
    );
    if (prefLang != null) {
      final epNum = ep.number?.toInt();
      final dl = await autoDownloadedPhoneSubtitle(
        existing: src.subtitles,
        autoDownload: true,
        hasIdentifiers:
            (phoneNativeImdbId?.isNotEmpty ?? false) ||
            phoneNativeTmdbId != null ||
            phoneNativeShowTitle.isNotEmpty,
        iso2: prefLang.iso2,
        label: prefLang.name,
        fetch: () => SubtitleDownloadService().find(
          imdbId: phoneNativeImdbId,
          tmdbId: phoneNativeTmdbId,
          isTv: phoneNativeTmdbIsTv,
          season: phoneNativeTmdbIsTv ? 1 : null,
          episode: phoneNativeTmdbIsTv ? epNum : null,
          title: phoneNativeShowTitle.isNotEmpty ? phoneNativeShowTitle : null,
          iso2: prefLang.iso2,
          iso1: prefLang.iso1,
        ),
      );
      if (session != phoneNativeSessionId || category != phoneNativeCategory) return null;
      if (dl != null) src = src.withSubtitles([dl]);
    }
  }
  final position = index == phoneNativeStartIndex && phoneNativeForceInitialResume
      ? resumeOverride
      : index == phoneNativeStartIndex
      ? (phoneNativeAutoResume
            ? (resumeOverride > 0 ? resumeOverride : phoneNativePhoneNativeResumePosition(ep))
            : 0)
      : phoneNativePhoneNativeResumePosition(ep);
  if (index == phoneNativeStartIndex) phoneNativeForceInitialResume = false;
  return {
    ...phoneSourceMap(src, seed == null ? phoneNativeIndexOfSource(prepared, src) : 0),
    'positionMs': position,
    'episodeLabel': phoneNativePhoneNativeEpisodeLabel(ep),
  };
}
VideoSource? phoneNativePickSource(List<VideoSource> sources, Episode episode) {
  if (phoneNativeSourceId == stremioSourceId && sl.isRegistered<TitlePrefsStore>()) {
    final saved = sl<TitlePrefsStore>().preferredStremioLink(
      EpisodeUrl(episode.url),
      sources,
      showUrl: phoneNativeShowUrl,
    );
    if (saved != null) return saved;
  }
  return pickDefault(
    sources,
    prefer: phoneNativeCategory == 'dub' ? AudioKind.dub : AudioKind.sub,
    preferQuality: phoneNativePreferredQuality(),
  );
}
String phoneNativePreferredQuality() {
  final url = phoneNativeShowUrl;
  return (url != null && url.isNotEmpty && sl.isRegistered<TitlePrefsStore>()
          ? sl<TitlePrefsStore>().quality(phoneNativeSourceId, url)
          : null) ??
      sl<PlaybackPrefs>().defaultQuality;
}
String phoneNativeResolvedSubtitlePreference() {
  final show = phoneNativeShowUrl;
  if (show != null && show.isNotEmpty && sl.isRegistered<TitlePrefsStore>()) {
    final remembered = sl<TitlePrefsStore>().subtitleChoice(phoneNativeSourceId, show);
    if (remembered != null) return remembered;
  }
  return sl<PlaybackPrefs>().subtitlePreference;
}
void phoneNativePreheatNearEnd(Map<String, dynamic>? args) {
  if (phoneNativePeek || phoneNativeClosed?.isCompleted != false || args == null) return;
  final index = (args['index'] as num?)?.toInt() ?? -1;
  final position = (args['positionMs'] as num?)?.toInt() ?? 0;
  final duration = (args['durationMs'] as num?)?.toInt() ?? 0;
  if (index < 0 ||
      index + 1 >= phoneNativeEpisodes.length ||
      duration <= 0 ||
      position < duration * 0.85) {
    return;
  }
  phoneNativePrefetchNext(index);
}
/// Resolves the next episode's links ahead of time, once per episode. Runs
/// near the end of an episode and when the viewer taps Next.
void phoneNativePrefetchNext(int index) {
  if (phoneNativePeek ||
      phoneNativeClosed?.isCompleted != false ||
      index < 0 ||
      index + 1 >= phoneNativeEpisodes.length) {
    return;
  }
  if (!prefetchedEpisodes.add((index, phoneNativeCategory))) return;
  final next = phoneNativeEpisodes[index + 1];
  final session = phoneNativeSessionId;
  unawaited(
    phoneNativePhoneNativeResolveSources(next)
        .catchError((_) => const <VideoSource>[])
        .then((sources) => phoneNativeWarmNextEpisode(sources, next, session)),
  );
}
/// Optional early start: once the next episode's links are in, hand the link
/// Play will pick (same picker) to the native side to download its first
/// bytes. Off unless the user turned it on; never changes the choice.
Future<void> phoneNativeWarmNextEpisode(
  List<VideoSource> sources,
  Episode next,
  int session,
) async {
  try {
    if (sources.isEmpty ||
        session != phoneNativeSessionId ||
        phoneNativeClosed?.isCompleted != false ||
        !sl<PlaybackPrefs>().cacheNextEpisodeEarly) {
      return;
    }
    final request = nextEpisodePrecacheRequest(phoneNativePickSource(sources, next));
    if (request != null) await phoneNativeCh.invokeMethod('precacheNext', request);
  } catch (_) {
    // Best effort: Play resolves and starts exactly as it would without this.
  }
}
int phoneNativeIndexOfSource(List<VideoSource> sources, VideoSource target) {
  final index = sources.indexWhere((source) => source.url == target.url);
  return index < 0 ? 0 : index;
}
Future<void> phoneNativePollLateMirrors(
  (int, int, String, Episode) scope,
) async {
  final (session, index, category, episode) = scope;
  final poll = phoneNativePollSources;
  if (poll == null) return;
  final url = tvEpisodeUrl(episode.url, category);
  bool current() =>
      mirrorPollScope == scope &&
      phoneNativeSessionId == session &&
      phoneNativeClosed?.isCompleted == false &&
      phoneNativeCategory == category &&
      index < phoneNativeEpisodes.length &&
      identical(phoneNativeEpisodes[index], episode);
  const delays = [
    900,
    1000,
    2000,
    3000,
    5000,
    8000,
    10000,
    10000,
    10000,
    10000,
  ];
  try {
    for (final delay in delays) {
      await Future<void>.delayed(Duration(milliseconds: delay));
      if (!current()) return;
      final snapshot = await poll(EpisodeUrl(url));
      if (!current()) return;
      final seen = (engineSources[index] ?? const <VideoSource>[])
          .map((source) => source.url)
          .toSet();
      final extra = snapshot.sources
          .where((source) => seen.add(source.url))
          .toList();
      if (extra.isNotEmpty) {
        final additions = await phoneNativePrepareSources(extra);
        if (!current()) return;
        phoneNativeAppendMirrorSources(index, additions);
      }
      if (snapshot.done) return;
    }
  } catch (_) {
    // The first batch remains available if the background resolve fails.
  }
}
List<VideoSource> phoneNativeAppendMirrorSources(
  int index,
  List<VideoSource> additions,
) {
  final current = engineSources[index] ?? const <VideoSource>[];
  final seen = current.map((source) => source.url).toSet();
  return engineSources[index] = [
    ...current,
    ...additions.where((source) => seen.add(source.url)),
  ];
}
Future<List<VideoSource>> phoneNativePhoneNativeResolveSources(
  Episode ep, {
  bool preferPolled = false,
}) async {
  final url = tvEpisodeUrl(ep.url, phoneNativeCategory);
  final resolveDownloaded = phoneNativeResolveDownloaded;
  if (resolveDownloaded != null) {
    final session = phoneNativeSessionId;
    final category = phoneNativeCategory;
    final downloaded = await resolveDownloaded(EpisodeUrl(ep.url));
    if (session != phoneNativeSessionId || category != phoneNativeCategory) return const [];
    if (downloaded != null && downloaded.isNotEmpty) return downloaded;
  }
  if (preferPolled && phoneNativePollSources != null) {
    try {
      final deadline = DateTime.now().add(const Duration(seconds: 3));
      var latest = const <VideoSource>[];
      while (true) {
        final polled = await phoneNativePollSources!(EpisodeUrl(url));
        latest = polled.sources;
        if (polled.done || DateTime.now().isAfter(deadline)) {
          if (latest.isNotEmpty) return latest;
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }
    } catch (e) {
      ErrorReporting.debug('[PhoneNativePlayer] poll failed · $e');
    }
  }
  try {
    return await resolve!(EpisodeUrl(url));
  } catch (e) {
    ErrorReporting.debug('[PhoneNativePlayer] resolve failed · $e');
    return const [];
  }
}
Future<List<VideoSource>> phoneNativePrepareSources(
  List<VideoSource> sources,
) async {
  final prepared = <VideoSource>[];
  for (final source in sources) {
    if ((source.subtitleSkewSeconds ?? 0).abs() < 0.05) {
      prepared.add(source);
    } else {
      prepared.add(await materializeSkewedSubtitles(source));
    }
  }
  return prepared;
}
Future<String?> phoneNativePhoneNativeStageSubtitleFont(String family) async {
  if (family.isEmpty) return null;
  if (!await SubtitleFontService.instance.ensure(family)) return null;
  return stageSubtitleFont(family);
}
int phoneNativePhoneNativeResumePosition(Episode ep) {
  if (!phoneNativeAutoResume) return 0;
  return phoneNativeResume?.get(phoneNativeSourceId, phoneNativeShowId, EpisodeId(ep.id))?.position.inMilliseconds ??
      0;
}
Future<void> phoneNativeSaveProgress(
  Map<String, dynamic>? args, {
  required bool flush,
}) async {
  if (args == null || phoneNativePeek) return;
  final index = (args['index'] ?? args['episodeIndex']) as num?;
  final position = args['positionMs'] as num?;
  final duration = args['durationMs'] as num?;
  if (index == null || position == null) return;
  final i = index.toInt();
  if (i < 0 || i >= phoneNativeEpisodes.length) return;
  final positionMs = position.toInt().clamp(0, 1 << 62);
  final durationMs = duration?.toInt().clamp(0, 1 << 62) ?? 0;
  if (durationMs <= 0 && positionMs <= 0) return;
  final ep = phoneNativeEpisodes[i];
  await phoneNativeResume?.save(
    phoneNativeSourceId,
    phoneNativeShowId,
    EpisodeId(ep.id),
    Duration(milliseconds: positionMs),
    Duration(milliseconds: durationMs),
  );
  if (phoneShouldScrobbleOnProgress(
    playerOpen: phoneNativeClosed?.isCompleted == false,
    peek: phoneNativePeek,
    alreadyScrobbled: scrobbledEpisodes.contains(i),
    positionMs: positionMs,
    durationMs: durationMs,
    ended: args['ended'] == true,
  )) {
    scrobbledEpisodes.add(i);
    unawaited(
      phoneScrobbleOnLaunch(
        episode: ep,
        episodes: phoneNativeEpisodes,
        malId: phoneNativeMalId,
        scrobbleTitle: phoneNativeScrobbleTitle,
        tmdbId: phoneNativeTmdbId,
        tmdbIsTv: phoneNativeTmdbIsTv,
        imdbId: phoneNativeImdbId,
        // Simkl follows the live session already; a second write would
        // count the episode twice.
        simklLive: simklPlayback != null && durationMs > 0,
      ),
    );
  }
  final history = phoneNativeHistory;
  if (history != null && phoneNativeShowTitle.isNotEmpty) {
    unawaited(
      history.save(
        HistoryEntry(
          sourceId: phoneNativeSourceId,
          showId: ShowId(phoneNativeShowId),
          showTitle: phoneNativeShowTitle,
          cover: phoneNativeCover,
          coverHeaders: phoneNativeCoverHeaders,
          thumbnail: ep.thumbnail,
          showUrl: ShowUrl(phoneNativeShowUrl ?? ''),
          category: phoneNativeCategory,
          episodeId: EpisodeId(ep.id),
          episodeNumber: ep.number,
          episodeUrl: EpisodeUrl(ep.url),
          position: Duration(milliseconds: positionMs),
          duration: Duration(milliseconds: durationMs),
          updatedAt: DateTime.now().millisecondsSinceEpoch,
          malId: phoneNativeMalId,
        ),
        flush: flush,
      ),
    );
  }
}
String phoneNativePhoneNativeEpisodeLabel(Episode ep) {
  if (phoneNativeIsMovie) {
    if (phoneNativeEpisodes.length == 1 && phoneNativeShowTitle.trim().isNotEmpty) {
      return phoneNativeShowTitle.trim();
    }
    final t = ep.title.trim();
    return t.isNotEmpty ? t : phoneNativeShowTitle;
  }
  final n = ep.number;
  final base = n == null ? '' : 'Episode ${n % 1 == 0 ? n.toInt() : n}';
  // Episode.title is non-nullable (episode.dart:31) but can be empty.
  final t = ep.title.trim();
  final lower = t.toLowerCase();
  if (t.isEmpty ||
      lower == base.toLowerCase() ||
      lower == phoneNativeShowTitle.trim().toLowerCase()) {
    return base;
  }
  return base.isEmpty ? t : '$base · $t';
}
