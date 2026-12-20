// God-file ronde 4: diekstrak jadi library terpisah, tanpa
// perubahan perilaku.
import 'dart:async';
import 'package:flutter/material.dart';
import 'playback_loading_title.dart' show playbackArtworkHeaders;
import '../../core/di/injector.dart';
import '../../core/models/episode.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/resume_store.dart';
import '../../core/playback/subtitle_download_service.dart';
import '../../core/playback/watch_history.dart';
import '../../core/playback/tv_playback_helpers.dart' show shouldScrobble;
import '../../core/tracker/tracker_hub.dart';
import 'next_up_helpers.dart';
import 'player_controls_config.dart';
import 'player_engine_fallback.dart';
import 'watch_page_info.dart';
import '../../core/models/episode_season.dart' show seasonOf;
import 'package:hutatsu/core/types/id_url_types.dart';
import 'phone_playback_launch.dart';

/// True once the native player has put its first frame on screen. The loading
/// cover Flutter keeps underneath it is only needed until then; afterwards it
/// would show through the player's see-through window while it is dragged.
final phoneNativeStarted = ValueNotifier<bool>(false);
/// True while the native player is the screen in front of the app (not docked,
/// not closed). The app behind it can stop animating then.
final phoneNativeInFront = ValueNotifier<bool>(false);
/// Rejects stale sessions and malformed writes before touching saved controls.
PlayerControlsConfig? phoneControlLayoutForSave(
  Map<String, dynamic>? args, {
  required SessionId sessionId,
  required bool playerOpen,
}) {
  if (!playerOpen || args?['sessionId'] != sessionId) return null;
  List<String>? read(String key) {
    final value = args?[key];
    if (value is! List || value.any((item) => item is! String)) return null;
    return value.cast<String>();
  }

  final top = read('top');
  final left = read('left');
  final right = read('right');
  if (top == null || left == null || right == null) return null;
  return PlayerControlsConfig(top: top, left: left, right: right).sanitised();
}
/// Display-only rows retain the original index used by native episode taps.
Map<String, dynamic> phoneWatchPageData({
  required List<Episode> episodes,
  String? showTitle,
  String? showDescription,
  ImageUrl? cover,
  bool Function(Episode)? isWatched,
  bool isMovie = false,
}) {
  final rows = watchPageEpisodes(
    episodes: episodes,
    currentIndex: -1,
    isMovie: isMovie,
    showTitle: showTitle,
    coverFallback: cover,
    isWatched: isWatched,
  );
  return {
    'isMovie': isMovie,
    'episodes': rows.map((row) {
      final ep = episodes[row.index];
      final header = resolveWatchPageHeader(
        episode: ep,
        showTitle: showTitle,
        showDescription: showDescription,
        isMovie: isMovie,
      );
      return <String, dynamic>{
        'index': row.index,
        'watched': row.watched,
        'heading': row.heading,
        'label': row.label,
        'thumb': row.thumb,
        'meta': row.meta,
        'synopsis': row.synopsis,
        'number': row.number,
        'season': seasonOf(ep),
        'unavailable': row.unavailableReason,
        'title': header.title,
        'subtitle': header.subtitle,
      };
    }).toList(),
  };
}
int? phoneWatchActionIndex(
  Map<String, dynamic>? args, {
  required SessionId sessionId,
  required int episodeCount,
  required bool playerOpen,
}) {
  final index = args?['index'];
  if (!playerOpen ||
      args?['sessionId'] != sessionId ||
      index is! int ||
      index < 0 ||
      index >= episodeCount) {
    return null;
  }
  return index;
}
/// Container → MIME hint. A tokenised url carries no extension, so without an
/// explicit MIME ExoPlayer builds the wrong MediaSource and never starts.
String? phoneMimeFor(VideoSource source) {
  final u = source.url.toLowerCase();
  if (source.container == SourceContainer.hls || u.contains('.m3u8')) {
    return 'application/x-mpegURL';
  }
  if (u.contains('.mpd')) return 'application/dash+xml';
  if (u.contains('.mp4')) return 'video/mp4';
  return null;
}
String phoneSubtitleMime(String? format, WebUrl url) {
  final f = (format ?? '').toLowerCase();
  final u = url.toLowerCase();
  if (f == 'vtt' || f == 'webvtt') return 'text/vtt';
  if (f == 'ass' || f == 'ssa') return 'text/x-ssa';
  if (f == 'ttml' || f == 'dfxp') return 'application/ttml+xml';
  if (f == 'srt' || f == 'subrip') return 'application/x-subrip';
  if (u.contains('.vtt')) return 'text/vtt';
  if (u.contains('.ass') || u.contains('.ssa')) return 'text/x-ssa';
  if (u.contains('.ttml') || u.contains('.dfxp')) {
    return 'application/ttml+xml';
  }
  if (u.contains('.srt')) return 'application/x-subrip';
  return 'text/vtt';
}
/// The provider's own name, else the quality, else a number — never blank.
String phoneMirrorLabel(VideoSource src, int i) {
  final l = src.label?.trim();
  if (l != null && l.isNotEmpty) return l;
  final q = src.quality?.trim();
  if (q != null && q.isNotEmpty) return q;
  return 'Server ${i + 1}';
}
Map<String, dynamic> phoneSubtitlePayload(VideoSource source) {
  return <String, dynamic>{
    'subUrls': [for (final s in source.subtitles) s.url],
    'subLangs': [for (final s in source.subtitles) s.lang],
    'subLabels': [for (final s in source.subtitles) s.displayLabel],
    'subFormats': [for (final s in source.subtitles) s.format ?? ''],
    'subDefaults': [for (final s in source.subtitles) s.isDefault],
  };
}
/// Auto-downloaded subtitle for a native-player source that carries none.
///
/// Mirrors the built-in player's keyless fallback and the TV player's
/// download-and-attach: the same [SubtitleDownloadService], remote-URL
/// handoff, no temp files. [fetch] is the service call pre-bound by the
/// caller so tests can substitute canned results.
Future<Subtitle?> autoDownloadedPhoneSubtitle({
  required List<Subtitle> existing,
  required bool autoDownload,
  required bool hasIdentifiers,
  required String iso2,
  String? label,
  required Future<List<({String lang, WebUrl url})>> Function() fetch,
}) async {
  if (existing.isNotEmpty || !autoDownload || !hasIdentifiers) return null;
  late final List<({String lang, WebUrl url})> found;
  try {
    found = await fetch();
  } catch (_) {
    return null;
  }
  if (found.isEmpty) return null;
  final url = found.first.url.trim();
  if (url.isEmpty) return null;
  final lang = found.first.lang.trim();
  final u = url.toLowerCase();
  final format = u.contains('.vtt')
      ? 'vtt'
      : u.contains('.ass') || u.contains('.ssa')
      ? 'ass'
      : 'srt';
  return Subtitle(
    url: WebUrl(url),
    lang: lang.isNotEmpty ? lang : iso2,
    label: label ?? (lang.isNotEmpty ? lang : iso2),
    format: format,
    isDefault: true,
  );
}
/// What the native early start needs for [pick], or null when it can't help:
/// nothing picked, not a plain web link, torrent, or protected content.
Map<String, dynamic>? nextEpisodePrecacheRequest(VideoSource? pick) {
  if (pick == null || pick.isDrm || pick.container == SourceContainer.torrent) {
    return null;
  }
  final scheme = Uri.tryParse(pick.url)?.scheme;
  if (scheme != 'http' && scheme != 'https') return null;
  return <String, dynamic>{
    'url': pick.url,
    'headers': pick.headers ?? const <String, String>{},
    'mimeType': ?phoneMimeFor(pick),
  };
}
Map<String, dynamic> phoneSourceMap(VideoSource source, int index) {
  return <String, dynamic>{
    'label': phoneMirrorLabel(source, index),
    'url': source.url,
    'headers': source.headers ?? const <String, String>{},
    'mimeType': ?phoneMimeFor(source),
    'quality': source.quality ?? '',
    'kind': source.kind.name,
    'audioLang': source.audioLang ?? '',
    // ClearKey: the native player has to be told the key to decrypt.
    if (source.isDrm) ...{'drmKid': source.drmKid, 'drmKey': source.drmKey},
    ...phoneSubtitlePayload(source),
  };
}
/// Everything [PhonePlayerActivity] needs for one launch, as a flat map.
///
/// Flat on purpose: the Kotlin side reads each value straight off the method
/// call, and [bufferParams] is spread in rather than nested so BufferPresets
/// can read it without knowing this function exists.
Map<String, dynamic> phonePlayerArgs({
  VideoSource? source,
  int positionMs = 0,
  required String title,
  required String episodeLabel,
  required List<String> episodeLabels,
  required int startIndex,
  required int accentColor,
  required bool softwareDecoding,
  String? decoderMode,
  bool nativeCacheEnabled = false,
  int nativeCacheMb = 0,
  bool diskCacheEnabled = false,
  int diskCacheGb = 2,
  bool autoPip = false,
  bool inAppMiniPlayer = true,
  required double defaultSpeed,
  bool holdSpeed = true,
  required Map<String, dynamic> bufferParams,
  required double subtitleScale,
  required int subtitleFgColor,
  required int subtitleBgColor,
  String subtitleOutlineType = 'soft',
  double subtitleOutlineWidth = 2.0,
  required int subtitleEdgeColor,
  required String subtitlePreference,
  int subtitlePosition = 95,
  required bool autoResume,
  required bool keepScreenOn,
  required bool autoplayNext,
  bool showNextEpisodePopup = true,
  int nextEpisodeCountdownSeconds = PlaybackPrefs.nextEpisodeCountdownDefault,
  required int seekSeconds,
  bool isMovie = false,
  bool stremioSubtitles = false,
  bool autoPlayerFallback = false,
  bool ambientPlayer = true,
  bool megaSkip = true,
  int megaSkipSeconds = 85,
  String? subtitleFontPath,
  ImageUrl? cover,
  Map<String, String>? coverHeaders,
  ImageUrl? loadingArtwork,
  ImageUrl? loadingLogo,
  String playerOrientation = 'landscape',
  bool portraitVideoEdgeToEdge = false,
  Map<String, List<String>>? controlLayout,
  Map<String, dynamic>? watchData,
  String? showDescription,
  List<String>? availableCategories,
  String category = 'sub',
  List<String>? episodeThumbs,
  List<int>? episodeNumbers,
  List<String>? episodeCleanTitles,
  Map<String, int>? nextUpColors,
  Map<String, String>? nextUpStrings,
  SessionId sessionId = const SessionId(0),
}) {
  final mime = source == null ? null : phoneMimeFor(source);
  return <String, dynamic>{
    if (stremioSubtitles) 'stremioSubtitles': true,
    if (autoPlayerFallback) 'autoPlayerFallback': true,
    'ambientPlayer': ambientPlayer,
    // No url: the Activity opens on its loading screen and asks Dart for the
    // episode over the channel, so the user never waits on a blank route.
    if (source != null) ...{
      'url': source.url,
      'headers': source.headers ?? const <String, String>{},
      'mimeType': ?mime,
      if (source.isDrm) ...{'drmKid': source.drmKid, 'drmKey': source.drmKey},
      'positionMs': positionMs,
      ...phoneSubtitlePayload(source),
    },
    'title': title,
    'episodeLabel': episodeLabel,
    'episodeLabels': episodeLabels,
    'episodeCount': episodeLabels.length,
    'isMovie': isMovie,
    'startIndex': startIndex,
    'accentColor': accentColor,
    'softwareDecoding': softwareDecoding,
    'decoderMode': decoderMode ?? (softwareDecoding ? 'sw' : 'auto'),
    'nativeCacheEnabled': nativeCacheEnabled,
    'nativeCacheMb': nativeCacheMb.clamp(0, 2000),
    'diskCacheEnabled': diskCacheEnabled,
    'diskCacheGb': diskCacheGb.clamp(1, 20),
    'defaultSpeed': defaultSpeed,
    'holdSpeed': holdSpeed,
    ...bufferParams,
    'autoResume': autoResume,
    'keepScreenOn': keepScreenOn,
    'autoPip': autoPip,
    'inAppMiniPlayer': inAppMiniPlayer,
    'autoplayNext': autoplayNext,
    'showNextEpisodePopup': showNextEpisodePopup,
    'nextEpisodeCountdownSeconds': nextEpisodeCountdownSeconds.clamp(
      PlaybackPrefs.nextEpisodeCountdownMin,
      PlaybackPrefs.nextEpisodeCountdownMax,
    ),
    'seekSeconds': seekSeconds,
    'megaSkip': megaSkip,
    'megaSkipSeconds': megaSkipSeconds.clamp(
      PlaybackPrefs.megaSkipMin,
      PlaybackPrefs.megaSkipMax,
    ),
    'subtitleScale': subtitleScale,
    'subtitleFgColor': subtitleFgColor,
    'subtitleBgColor': subtitleBgColor,
    'subtitleOutlineType': subtitleOutlineType,
    'subtitleOutlineWidth': subtitleOutlineWidth,
    'subtitleEdgeColor': subtitleEdgeColor,
    'subtitlePreference': subtitlePreference,
    'subtitlePosition': subtitlePosition.clamp(0, 100),
    'subtitleFontPath': ?subtitleFontPath,
    'cover': ?cover,
    'loadingArtwork': ?loadingArtwork,
    'loadingArtworkHeaders': ?playbackArtworkHeaders(
      loadingArtwork,
      cover,
      coverHeaders,
    ),
    'loadingLogo': ?loadingLogo,
    'coverHeaders': coverHeaders ?? const <String, String>{},
    'playerOrientation': playerOrientation,
    'portraitVideoEdgeToEdge': portraitVideoEdgeToEdge,
    'controlLayout': ?controlLayout,
    'watchData': ?watchData,
    'showDescription': ?showDescription,
    'availableCategories': availableCategories ?? const <String>[],
    'category': category,
    'episodeThumbs': ?episodeThumbs,
    'episodeNumbers': ?episodeNumbers,
    'episodeCleanTitles': ?episodeCleanTitles,
    'nextUpColors': ?nextUpColors,
    'nextUpStrings': ?nextUpStrings,
    'sessionId': sessionId,
  };
}
Future<void> phoneScrobbleOnLaunch({
  required Episode episode,
  required List<Episode> episodes,
  MalId? malId,
  String? scrobbleTitle,
  TmdbId? tmdbId,
  bool tmdbIsTv = false,
  ImdbId? imdbId,
  bool peek = false,
  bool auto = true,
  bool simklLive = false,
}) async {
  if (peek) return;
  final number = episode.number;
  if (number == null ||
      !number.isFinite ||
      number <= 0 ||
      number != number.truncateToDouble()) {
    return;
  }
  if (!sl.isRegistered<TrackerHub>()) return;
  unawaited(
    sl<TrackerHub>().scrobble(
      malId: malId,
      title: scrobbleTitle,
      tmdbId: tmdbId,
      tmdbIsTv: tmdbIsTv,
      imdbId: imdbId,
      episode: number.toInt(),
      season: episode.season,
      seasonEpisode: seasonEpisodeOf(episodes, episode),
      auto: auto,
      simklLive: simklLive,
    ),
  );
}
/// Whether the episode now counts as watched on AniList / MAL: the same rule
/// the MPV and TV players use. Past 92%, or the stream ended on its own (covers
/// streams that never report a length). Once per episode, never while peeking.
bool phoneShouldScrobbleOnProgress({
  required bool playerOpen,
  required bool peek,
  required bool alreadyScrobbled,
  required int positionMs,
  required int durationMs,
  required bool ended,
}) =>
    playerOpen &&
    !peek &&
    !alreadyScrobbled &&
    (ended ||
        shouldScrobble(
          positionMs: positionMs,
          durationMs: durationMs,
          alreadyScrobbled: false,
        ));
typedef PhoneSourcesPoll =
    Future<({List<VideoSource> sources, bool done})> Function(
      EpisodeUrl episodeUrl,
    );
typedef PhonePlaybackFailure = ({
  List<Episode> episodes,
  int index,
  VideoSource source,
  Duration position,
  String category,
});
/// Opens the native phone player for [episodes] starting at [startIndex].
///
/// Same argument list as the TV launcher so the call site barely changes, but
/// a separate function with its own behaviour: it is laid out for touch, it
/// rotates, and it says so on screen when it has to change source.
Future<bool> launchPhonePlayback({
  required BuildContext context,
  required SourceId sourceId,
  required List<Episode> episodes,
  required int startIndex,
  required ResumeStore resume,
  required Future<List<VideoSource>> Function(EpisodeUrl episodeUrl) resolveSources,
  Future<List<VideoSource>?> Function(EpisodeUrl episodeUrl)?
  resolveDownloadedSources,
  PhoneSourcesPoll? pollSources,
  int resumePosition = 0,
  bool peek = false,
  ShowUrl? showUrl,
  ShowId? downloadShowId,
  bool allowDownloads = true,
  String? showTitle,
  List<String> showGenres = const [],
  bool showIsAdult = false,
  ImageUrl? cover,
  Map<String, String>? coverHeaders,
  ImageUrl? loadingArtwork,
  ImageUrl? loadingLogo,
  String category = 'sub',
  List<String> availableCategories = const [],
  String? showDescription,
  WatchHistory? history,
  VideoSource? initialSource,
  MalId? malId,
  String? scrobbleTitle,
  TmdbId? tmdbId,
  bool tmdbIsTv = false,
  ImdbId? imdbId,
  bool isMovie = false,
  PlayerEngineFallback? engineFallback,
  void Function(PhonePlaybackFailure)? onEngineFallback,
  bool forceInitialResume = false,
  ({Widget content, VoidCallback restore})? Function()? onDocked,
  void Function(bool reveal)? onMinimizing,
}) async {
  return PhoneNativePlayer.play(
    sourceId: sourceId,
    episodes: episodes,
    startIndex: startIndex,
    resume: resume,
    resolveSources: resolveSources,
    resolveDownloadedSources: resolveDownloadedSources,
    pollSources: pollSources,
    resumePosition: resumePosition,
    peek: peek,
    showUrl: showUrl,
    downloadShowId: downloadShowId,
    allowDownloads: allowDownloads,
    showTitle: showTitle,
    showGenres: showGenres,
    showIsAdult: showIsAdult,
    cover: cover,
    coverHeaders: coverHeaders,
    loadingArtwork: loadingArtwork,
    loadingLogo: loadingLogo,
    category: category,
    availableCategories: availableCategories,
    showDescription: showDescription,
    history: history,
    initialSource: initialSource,
    malId: malId,
    scrobbleTitle: scrobbleTitle,
    tmdbId: tmdbId,
    tmdbIsTv: tmdbIsTv,
    imdbId: imdbId,
    isMovie: isMovie,
    engineFallback: engineFallback,
    onEngineFallback: onEngineFallback,
    forceInitialResume: forceInitialResume,
    onDocked: onDocked,
    onMinimizing: onMinimizing,
    nextUpPalette: nextUpPaletteFor(context),
    nextUpStrings: nextUpStringsMap(nextUpL10nFor(context)),
  );
}
