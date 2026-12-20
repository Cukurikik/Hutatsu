// God-file ronde 4: anggota statis diekstrak jadi top-level di
// library terpisah, tanpa perubahan perilaku.
import 'dart:async';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../../core/di/injector.dart';
import '../../core/stremio/stremio_ref.dart';
import '../../core/download/download_manager.dart';
import '../../core/repository/catalogue_repository.dart';
import '../../core/live_activity/local_live_activity.dart';
import '../../core/models/episode.dart';
import '../../core/models/episode_title.dart' show episodeNumberInt;
import '../../core/models/video_source.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/resume_store.dart';
import '../../core/playback/subtitle_language.dart';
import '../../core/playback/subtitle_shift.dart';
import '../../core/playback/subtitle_translate_service.dart';
import '../../core/ui/subtitle_language_picker.dart';
import '../../core/playback/watch_history.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/global_messenger.dart';
import 'next_up_helpers.dart';
import 'player_controls_config.dart';
import 'player_engine_fallback.dart';
import 'player_lifecycle.dart';
import 'player_screen.dart'
    show
        openSubtitleStyleSheet,
        showOnlineSubtitleSheet,
        showTranslateLanguageSheet;
import 'subtitle_style.dart';
import 'in_app_mini_player.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'phone_playback_launch.dart';
import 'phone_playback_args.dart';
import 'phone_native_state.dart';
import 'phone_native_call.dart';
import 'phone_native_resolve.dart';
import 'ass_live_apply.dart';

Future<void> phoneNativeDockCommand(String method, int session) async {
  await phoneNativeCh.invokeMethod<bool>(method, {'sessionId': session});
}
Future<void> phoneNativeCloseDockedPlayback() async {
  final session = dockedSession;
  if (session == null) return;
  final closed = phoneNativeClosed;
  final closing = await phoneNativeCh.invokeMethod<bool>('closeDock', {
    'sessionId': session,
  });
  if (closing == true) {
    await closed?.future;
  } else {
    phoneNativeHideDock(session);
  }
}
void phoneNativeHideDock(int session, {bool restoreRoute = false}) {
  if (dockedSession != session) return;
  dockedSession = null;
  dockFrame = null;
  if (restoreRoute) restoreDockRoute?.call();
  restoreDockRoute = null;
  if (dockedPlayer.value?.key == ValueKey(session)) {
    dockedPlayer.value = null;
  }
}
List<VideoSource> phoneNativeRememberEngineSources(
  int index,
  List<VideoSource> sources, {
  required int session,
  required String category,
}) {
  if (session != phoneNativeSessionId ||
      category != phoneNativeCategory ||
      phoneNativeClosed?.isCompleted != false) {
    return sources;
  }
  engineSources[index] = sources;
  return phoneNativeBlockedFiltered(index, sources);
}
List<VideoSource> phoneNativeBlockedFiltered(
  int index,
  List<VideoSource> sources,
) {
  final blocked = sl<PlaybackPrefs>().autoPlayerFallback
      ? phoneNativeEngineFallback?.blockedUrls(EpisodeUrl(phoneNativeEpisodes[index].url), phoneNativeCategory) ??
            const <String>{}
      : const <String>{};
  return blocked.isEmpty
      ? sources
      : sources.where((source) => !blocked.contains(source.url)).toList();
}
/// What's already resolved for [index], if the episode's own open/switch
/// already fetched it — null only before anything has resolved at all.
List<VideoSource>? phoneNativeCachedSourcesFor(int index) {
  final raw = engineSources[index];
  if (raw == null || raw.isEmpty) return null;
  return raw;
}
/// Returns false when the Activity cannot be started; stream errors are
/// shown inside the native player so the user can retry or leave.
Future<bool> phoneNativePlay({
  required SourceId sourceId,
  required List<Episode> episodes,
  required int startIndex,
  required ResumeStore resume,
  required Future<List<VideoSource>> Function(EpisodeUrl episodeUrl)
  resolveSources,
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
  NextUpThemePalette? nextUpPalette,
  Map<String, String>? nextUpStrings,
}) async {
  if (startIndex < 0 || startIndex >= episodes.length) return false;
  await phoneNativeCloseDockedPlayback();
  final dock = dockedPlayer.value;
  if (dock != null) {
    dock.onClose();
    await WidgetsBinding.instance.endOfFrame;
    await playerRouteTeardownBarrier.waitUntilIdle();
  }
  phoneNativeOnDocked = onDocked;
  phoneNativeOnMinimizing = onMinimizing;
  phoneNativeEngineFallback = engineFallback;
  phoneNativeOnEngineFallback = onEngineFallback;
  phoneNativeForceInitialResume = forceInitialResume;
  pendingEngineFailure = null;
  engineSources.clear();
  mirrorPollScope = null;
  resolve = resolveSources;
  phoneNativeResolveDownloaded = resolveDownloadedSources;
  phoneNativePollSources = pollSources;
  phoneNativePeek = peek;
  phoneNativeEpisodes = episodes;
  phoneNativeSourceId = sourceId;
  phoneNativeShowUrl = showUrl;
  phoneNativeShowId = ShowId(showUrl ?? sourceId);
  phoneNativeDownloadShowId = downloadShowId;
  phoneNativeAllowDownloads = allowDownloads;
  downloadChoice = null;
  downloadToken++;
  phoneNativeShowTitle = showTitle ?? '';
  phoneNativeProvenSafeTitle = provenSafeTitle(
    genres: showGenres,
    isAdult: showIsAdult,
  );
  phoneNativeCover = cover;
  phoneNativeCoverHeaders = coverHeaders;
  phoneNativeMalId = malId;
  phoneNativeScrobbleTitle = scrobbleTitle;
  phoneNativeTmdbId = tmdbId;
  phoneNativeTmdbIsTv = tmdbIsTv;
  phoneNativeImdbId = imdbId;
  phoneNativeCategory = category;
  phoneNativeAvailableCategories = availableCategories;
  phoneNativeShowDescription = showDescription;
  SessionId((SessionId((SessionId((phoneNativeSessionId++ as num).toInt()) as num).toInt()) as num).toInt());
  prefetchedEpisodes.clear();
  phoneNativeIsMovie = isMovie;
  phoneNativeResume = resume;
  phoneNativeHistory = history;
  if (!handlerBound) {
    phoneNativeCh.setMethodCallHandler(phoneNativeOnNativeCall);
    handlerBound = true;
  }

  final ep = phoneNativeEpisodes[startIndex];
  final prefs = sl<PlaybackPrefs>();
  phoneNativeAutoResume = prefs.autoResume;
  seedSource = initialSource;
  stremioSources.clear();
  phoneNativeStartIndex = startIndex;
  resumeOverride = resumePosition;
  seedUsed = false;
  scrobbledEpisodes.clear();
  markedWatching = false;
  simklPlayback?.stop();
  simklPlayback = null;
  simklIndex = -1;
  final subFontPath = await phoneNativePhoneNativeStageSubtitleFont(prefs.subtitleFont);
  final args = phonePlayerArgs(
    title: phoneNativeShowTitle,
    episodeLabel: phoneNativePhoneNativeEpisodeLabel(ep),
    episodeLabels: [for (final e in phoneNativeEpisodes) phoneNativePhoneNativeEpisodeLabel(e)],
    isMovie: phoneNativeIsMovie,
    stremioSubtitles: phoneNativeSourceId == stremioSourceId,
    autoPlayerFallback:
        engineFallback != null &&
        onEngineFallback != null &&
        prefs.autoPlayerFallback,
    ambientPlayer: prefs.ambientPlayer,
    startIndex: startIndex,
    accentColor: AppColors.accent.toARGB32(),
    softwareDecoding: prefs.videoDecoder == 'sw',
    decoderMode: prefs.videoDecoder,
    nativeCacheEnabled: prefs.phoneNativeCacheEnabled,
    // 0 = automatic (half the safe limit); Custom buffer sets its own.
    nativeCacheMb: prefs.customBufferEnabled ? prefs.customBufMemoryMb : 0,
    diskCacheEnabled: prefs.phoneDiskCacheEnabled,
    diskCacheGb: prefs.phoneDiskCacheGb,
    autoPip: prefs.autoPip,
    inAppMiniPlayer: prefs.inAppMiniPlayer,
    defaultSpeed: prefs.defaultSpeed,
    holdSpeed: prefs.holdSpeed,
    bufferParams: prefs.exoBufferParams,
    subtitleScale: prefs.subtitleScale,
    subtitleFgColor: parseSubtitleHex(
      prefs.subtitleColorHex,
      opacity: prefs.subtitleTextOpacity,
    ).toARGB32(),
    subtitleBgColor: parseSubtitleHex(
      '#000000',
      opacity: prefs.subtitleBgOpacity,
    ).toARGB32(),
    subtitleOutlineType: prefs.subtitleOutlineType,
    subtitleOutlineWidth: prefs.subtitleOutlineWidth,
    subtitleEdgeColor: parseSubtitleHex(
      prefs.subtitleOutlineColorHex,
    ).toARGB32(),
    subtitlePreference: phoneNativeResolvedSubtitlePreference(),
    subtitlePosition: prefs.subtitlePosition,
    autoResume: prefs.autoResume,
    keepScreenOn: prefs.keepScreenOn,
    autoplayNext: prefs.autoplayNext,
    showNextEpisodePopup: prefs.showNextEpisodePopup,
    nextEpisodeCountdownSeconds: prefs.nextEpisodeCountdownSeconds,
    seekSeconds: prefs.seekSeconds,
    megaSkip: prefs.megaSkip,
    megaSkipSeconds: prefs.megaSkipSeconds,
    subtitleFontPath: subFontPath,
    cover: phoneNativeCover,
    coverHeaders: phoneNativeCoverHeaders,
    loadingArtwork: ImageUrl.fromNullable([
      ep.thumbnail,
      loadingArtwork,
      cover,
    ].whereType<String>().where((url) => url.trim().isNotEmpty).firstOrNull),
    loadingLogo: loadingLogo,
    playerOrientation: prefs.playerOrientation,
    portraitVideoEdgeToEdge: prefs.portraitVideoEdgeToEdge,
    controlLayout: {
      'top': prefs.playerBarTop ?? PlayerControlsConfig.defaultTop,
      'left': prefs.playerBarLeft ?? PlayerControlsConfig.defaultLeft,
      'right': prefs.playerBarRight ?? PlayerControlsConfig.defaultRight,
    },
    watchData: {
      ...phoneWatchPageData(
        episodes: phoneNativeEpisodes,
        showTitle: phoneNativeShowTitle,
        showDescription: phoneNativeShowDescription,
        cover: phoneNativeCover,
        isWatched: (ep) =>
            phoneNativeResume?.get(phoneNativeSourceId, phoneNativeShowId, EpisodeId(ep.id))?.finished ?? false,
        isMovie: phoneNativeIsMovie,
      ),
      'coverHeaders': phoneNativeCoverHeaders ?? const <String, String>{},
      'canDownload':
          phoneNativeAllowDownloads &&
          (phoneNativeShowUrl?.isNotEmpty ?? false) &&
          !phoneNativePeek &&
          sl.isRegistered<DownloadManager>() &&
          !ep.url.startsWith('file:') &&
          !ep.url.startsWith('content:'),
      'surface': AppColors.surface2.toARGB32(),
      'episodeSurface': AppColors.surface.toARGB32(),
      'episodeDialogSurface': AppColors.bg.toARGB32(),
      'episodeForeground': AppColors.textPrimary.toARGB32(),
      'downloadSurface': AppColors.surface.toARGB32(),
      'secondary': AppColors.textSecondary.toARGB32(),
    },
    showDescription: phoneNativeShowDescription,
    availableCategories: phoneNativeAvailableCategories,
    category: phoneNativeCategory,
    // Only for the Up Next card, and the show cover is not repeated per
    // episode (the player falls back to it), so a long series stays small.
    episodeThumbs: !prefs.showNextEpisodePopup
        ? null
        : [
            for (final e in phoneNativeEpisodes)
              (e.thumbnail?.trim().isNotEmpty ?? false)
                  ? e.thumbnail!.trim()
                  : '',
          ],
    episodeNumbers: !prefs.showNextEpisodePopup
        ? null
        : [
            for (var i = 0; i < phoneNativeEpisodes.length; i++)
              episodeNumberInt(phoneNativeEpisodes[i]) ?? (i + 1),
          ],
    episodeCleanTitles: !prefs.showNextEpisodePopup
        ? null
        : [
            for (var i = 0; i < phoneNativeEpisodes.length; i++)
              cleanNextEpisodeTitleText(
                episode: phoneNativeEpisodes[i],
                index: i,
                showTitle: phoneNativeShowTitle,
              ),
          ],
    nextUpColors: (nextUpPalette ?? NextUpThemePalette.defaults())
        .toNativeMap(),
    nextUpStrings: nextUpStrings,
    sessionId: phoneNativeSessionId,
  );

  phoneNativeStarted.value = false;
  phoneNativeInFront.value = false;
  phoneNativeClosed = Completer<Map<String, dynamic>?>();
  final launched = await phoneNativeCh.invokeMethod<bool>('launch', args) ?? false;
  if (!launched) {
    phoneNativeClosed = null;
    return false;
  }
  // Entries without a snapshot (anything but Details) enrich once, lazily:
  // the show page is already up, and a changed show or a local file skips.
  unawaited(phoneNativePushShowDescription(phoneNativeSessionId));
  await phoneNativeClosed!.future;
  return true;
}
/// One lazy synopsis fetch per session, pushed to the live player only if
/// it is still the session that asked. Local files never trigger resolution.
Future<void> phoneNativePushShowDescription(int session) async {
  if ((phoneNativeShowDescription?.trim().isNotEmpty ?? false)) return;
  final url = phoneNativeShowUrl;
  if (url == null || url.isEmpty) return;
  final seed = seedSource?.url ?? '';
  if (seed.startsWith('file://') || seed.startsWith('content://')) return;
  try {
    final desc =
        (await sl<CatalogueRepository>().detail(
          WebUrl(url),
          sourceId: phoneNativeSourceId,
        )).description?.trim() ??
        '';
    if (desc.isEmpty || session != phoneNativeSessionId) return;
    phoneNativeShowDescription = desc;
    await phoneNativeCh.invokeMethod('updateMetadata', {
      'sessionId': session,
      'showDescription': desc,
    });
  } catch (_) {
    // No synopsis is a hidden section, never a failed launch.
  }
}
/// Push the saved subtitle style to the live native player. Shared by
/// the style sheet and ASS live adoption, so both send the identical
/// payload (including the staged font path — a null fontPath would
/// reset the native typeface).
Future<void> phoneNativePushSubtitleStyle(SessionId sessionId) async {
  if (sessionId != phoneNativeSessionId) return;
  final prefs = sl<PlaybackPrefs>();
  final path = await phoneNativePhoneNativeStageSubtitleFont(
    prefs.subtitleFont,
  );
  if (sessionId != phoneNativeSessionId) return;
  await phoneNativeCh.invokeMethod('updateSubtitleStyle', {
    'sessionId': sessionId,
    'scale': prefs.subtitleScale,
    'position': prefs.subtitlePosition,
    'foreground': parseSubtitleHex(
      prefs.subtitleColorHex,
      opacity: prefs.subtitleTextOpacity,
    ).toARGB32(),
    'background': parseSubtitleHex(
      '#000000',
      opacity: prefs.subtitleBgOpacity,
    ).toARGB32(),
    'outlineType': prefs.subtitleOutlineType,
    'outlineWidth': prefs.subtitleOutlineWidth,
    'edgeColor': parseSubtitleHex(
      prefs.subtitleOutlineColorHex,
    ).toARGB32(),
    'fontPath': path,
  });
}

Future<void> phoneNativeShowSubtitleStyle(SessionId sessionId) async {
  final navigator = rootNavigatorKey.currentState;
  if (navigator == null || subtitleStyleOpen) return;
  subtitleStyleOpen = true;
  // Only the sheet and its scrim should paint over the native video.
  final cover = AppRoutes.coverRoute();
  unawaited(navigator.push(cover));
  String? stagedFont;
  Future<String?>? fontPath;
  var revision = 0;
  try {
    await openSubtitleStyleSheet(
      navigator.context,
      null,
      () {},
      onRoute: (route) => subtitleStyleRoute = route,
      onStyleChanged: () async {
        final current = ++revision;
        final prefs = sl<PlaybackPrefs>();
        final family = prefs.subtitleFont;
        if (family != stagedFont) {
          stagedFont = family;
          fontPath = phoneNativePhoneNativeStageSubtitleFont(family);
        }
        await fontPath;
        if (current != revision || sessionId != phoneNativeSessionId) return;
        await phoneNativePushSubtitleStyle(sessionId);
      },
    );
    await subtitleStyleRoute?.completed;
  } finally {
    subtitleStyleRoute = null;
    subtitleStyleOpen = false;
    if (navigator.mounted && cover.isActive) navigator.removeRoute(cover);
  }
}
/// Same Flutter picker the MPV sheet uses, shown over the native player.
Future<void> phoneNativePickSubtitleLanguage(SessionId sessionId) async {
  final navigator = rootNavigatorKey.currentState;
  if (navigator == null || subtitleStyleOpen) return;
  subtitleStyleOpen = true;
  final cover = AppRoutes.coverRoute();
  unawaited(navigator.push(cover));
  try {
    final prefs = sl<PlaybackPrefs>();
    final picked = await showSubtitleLanguagePicker(
      navigator.context,
      prefs.subtitlePreference,
      onRoute: (route) => subtitleStyleRoute = route,
    );
    if (picked != null && sessionId == phoneNativeSessionId) {
      await prefs.setSubtitlePreference(picked);
      await phoneNativeCh.invokeMethod('setSubtitlePreference', {
        'sessionId': sessionId,
        'value': picked,
      });
    }
  } finally {
    subtitleStyleRoute = null;
    subtitleStyleOpen = false;
    if (navigator.mounted && cover.isActive) navigator.removeRoute(cover);
  }
}
/// Online subtitle search over the native player; the chosen file is handed
/// back to the player as a new track.
Future<void> phoneNativeSearchSubtitlesOnline(SessionId sessionId) async {
  final navigator = rootNavigatorKey.currentState;
  if (navigator == null || subtitleStyleOpen) return;
  subtitleStyleOpen = true;
  final cover = AppRoutes.coverRoute();
  unawaited(navigator.push(cover));
  try {
    final title = phoneNativeShowTitle.trim().isNotEmpty
        ? phoneNativeShowTitle.trim()
        : (phoneNativeScrobbleTitle?.trim() ?? '');
    await showOnlineSubtitleSheet(
      navigator.context,
      initialQuery: title,
      imdbId: phoneNativeImdbId,
      tmdbId: phoneNativeTmdbId,
      onRoute: (route) => subtitleStyleRoute = route,
      onApply: (path) async {
        if (sessionId != phoneNativeSessionId) return;
        final name = path.split(RegExp(r'[\\/]')).last;
        final dot = name.lastIndexOf('.');
        await phoneNativeCh.invokeMethod('addLocalSubtitle', {
          'sessionId': sessionId,
          'path': path,
          'label': dot > 0 ? name.substring(0, dot) : name,
        });
        // ASS/SSA: adopt the file's own style and push it to the live
        // native player now (previously the style was never applied
        // on this path at all). Fail-closed gate inside.
        await applyAssStyleLive(
          path: path,
          prefs: sl<PlaybackPrefs>(),
          writeAllowed: assStyleWriteAllowedNow,
          onApplied: () => phoneNativePushSubtitleStyle(sessionId),
        );
      },
    );
  } finally {
    subtitleStyleRoute = null;
    subtitleStyleOpen = false;
    if (navigator.mounted && cover.isActive) navigator.removeRoute(cover);
  }
}
Future<void> phoneNativeToastNative(SessionId sessionId, String text) async {
  if (sessionId != phoneNativeSessionId) return;
  try {
    await phoneNativeCh.invokeMethod('showToast', {
      'sessionId': sessionId,
      'text': text,
    });
  } catch (e) {
    ErrorReporting.warning('native toast failed: $e', context: 'player');
  }
}
/// Asks for a language over the native player, then translates [url] in the
/// background and hands the result back as a new track.
Future<void> phoneNativeTranslateSubtitle(SessionId sessionId, WebUrl url) async {
  final navigator = rootNavigatorKey.currentState;
  if (navigator == null || subtitleStyleOpen) return;
  subtitleStyleOpen = true;
  final cover = AppRoutes.coverRoute();
  unawaited(navigator.push(cover));
  String? iso;
  try {
    iso = await showTranslateLanguageSheet(
      navigator.context,
      current: sl<PlaybackPrefs>().translateSubtitleTo,
      onRoute: (route) => subtitleStyleRoute = route,
    );
  } finally {
    subtitleStyleRoute = null;
    subtitleStyleOpen = false;
    if (navigator.mounted && cover.isActive) navigator.removeRoute(cover);
  }
  if (iso == null || sessionId != phoneNativeSessionId) return;
  unawaited(sl<PlaybackPrefs>().setTranslateSubtitleTo(iso));
  unawaited(phoneNativeRunTranslation(sessionId, url, iso));
}
/// The text of a subtitle the native player is showing: a cached file, or a
/// web address.
Future<String> phoneNativeReadSubtitleText(WebUrl url) async {
  final uri = Uri.parse(url);
  if (uri.scheme == 'file') return File(uri.toFilePath()).readAsString();
  final response = await sl<Dio>().get<String>(
    url,
    options: Options(
      responseType: ResponseType.plain,
      validateStatus: (_) => true,
    ),
  );
  return response.data ?? '';
}
/// A copy of the subtitle at [url] moved by [deltaMs], as a local file path
/// (null when it can't be read).
Future<String?> phoneNativeShiftedSubtitle(WebUrl url, int deltaMs) async {
  try {
    final shifted = shiftSubtitle(await phoneNativeReadSubtitleText(url), deltaMs);
    if (shifted.trim().isEmpty) return null;
    final dir = await getTemporaryDirectory();
    final path = Uri.parse(url).path;
    final dot = path.lastIndexOf('.');
    final ext = dot > 0 && path.length - dot <= 5
        ? path.substring(dot + 1)
        : 'srt';
    final out = File(
      '${dir.path}/shifted_${DateTime.now().millisecondsSinceEpoch}.$ext',
    );
    await out.writeAsString(shifted, flush: true);
    return out.path;
  } catch (e) {
    ErrorReporting.debug('[subtitle-shift] failed: $e');
    return null;
  }
}
Future<void> phoneNativeRunTranslation(
  SessionId sessionId,
  WebUrl url,
  String iso,
) async {
  final String content;
  try {
    content = await phoneNativeReadSubtitleText(url);
  } catch (_) {
    await phoneNativeToastNative(sessionId, "Couldn't load the subtitle");
    return;
  }
  if (content.trim().isEmpty) {
    await phoneNativeToastNative(sessionId, 'Subtitle is empty');
    return;
  }
  await phoneNativeToastNative(sessionId, 'Translating subtitles…');
  try {
    var lastTenth = -1;
    final srt = await SubtitleTranslateService.instance.translate(
      content,
      iso,
      onProgress: (p) {
        final tenth = (p * 10).floor();
        if (tenth != lastTenth && tenth > 0 && tenth < 10) {
          lastTenth = tenth;
          unawaited(phoneNativeToastNative(sessionId, 'Translating… ${tenth * 10}%'));
        }
      },
    );
    if (sessionId != phoneNativeSessionId) return;
    final dir = await getTemporaryDirectory();
    final out = File('${dir.path}/translated_${iso}_$sessionId.srt');
    await out.writeAsString(srt, flush: true);
    await phoneNativeCh.invokeMethod('addLocalSubtitle', {
      'sessionId': sessionId,
      'path': out.path,
      'label': 'Translated (${languageByPref(iso)?.name ?? iso})',
      'language': iso,
    });
    await phoneNativeToastNative(sessionId, 'Subtitles translated');
  } catch (e) {
    ErrorReporting.debug(
      '[subtitle-translate] failed: $e '
      '(starts "${content.trimLeft().substring(0, content.trimLeft().length.clamp(0, 12))}")',
    );
    await phoneNativeToastNative(sessionId, "Couldn't translate subtitles");
  }
}
