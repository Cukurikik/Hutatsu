// God-file ronde 4: anggota statis diekstrak jadi top-level di
// library terpisah, tanpa perubahan perilaku.
import 'dart:async';
import 'dart:io';
import 'package:hutatsu/core/network/network_client.dart';
import 'package:flutter/services.dart';
import '../../core/di/injector.dart';
import '../../core/models/episode.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/filler_service.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/resume_store.dart';
import '../../core/playback/skip_service.dart';
import '../../core/playback/subtitle_font_stage.dart';
import '../../core/playback/subtitle_search_service.dart';
import '../../core/playback/subtitle_encode_skew.dart';
import '../../core/playback/title_prefs.dart';
import '../../core/playback/tv_playback_tracker.dart';
import '../../core/playback/tv_track_helpers.dart';
import '../../core/repository/catalogue_repository.dart';
import '../../core/theme/app_colors.dart';
import 'playback_loading_title.dart' show playbackArtworkHeaders;
import '../../core/theme/subtitle_font_service.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/live_activity/local_live_activity.dart'
    show provenSafeTitle;
import 'danmaku_avplayer_overlay.dart';
import 'danmaku_overlay.dart' show DanmakuGateContext;
import 'danmaku_provider.dart'
    show DanmakuProviderRegistry, DanmakuRequest;
import 'danmaku_quick_button.dart'
    show danmakuCanEnableNow, danmakuOptInOn, toggleDanmakuOptIn;
import 'danmaku_native_payload.dart';
import 'tv_av_native_state.dart';
import 'tv_av_native_probe.dart';

void tvAvNativeRememberSkew(VideoSource src) {
  subtitleSkewSeconds = src.subtitleSkewSeconds ?? 0;
  subtitleSkewAfterSeconds = src.subtitleSkewAfterSeconds ?? 0;
  if (subtitleSkewSeconds.abs() >= 0.05) {
    ErrorReporting.debug(
      '[hutatsu-sub-timing] pack skew '
      '${subtitleSkewSeconds.toStringAsFixed(3)}s after '
      '${subtitleSkewAfterSeconds.toStringAsFixed(3)}s',
    );
  }
}
Future<bool> tvAvNativePlay({
  required SourceId sourceId,
  required List<Episode> episodes,
  required int startIndex,
  required ResumeStore resume,
  required Future<List<VideoSource>> Function(EpisodeUrl episodeUrl)
  resolveSources,
  ShowUrl? showUrl,
  String? showTitle,
  ImageUrl? cover,
  Map<String, String>? coverHeaders,
  ImageUrl? loadingArtwork,
  ImageUrl? loadingLogo,
  void Function()? onOpeningPlayer,
  void Function()? onLaunched,
  String category = 'sub',
  List<String> availableCategories = const [],
  MalId? malId,
  String? scrobbleTitle,
  TmdbId? tmdbId,
  bool tmdbIsTv = false,
  ImdbId? imdbId,
  List<String> showGenres = const [],
  bool showIsAdult = false,
}) async {
  if (!Platform.isIOS) return false;
  if (startIndex < 0 || startIndex >= episodes.length) return false;
  lastFailureState = null;

  resolve = resolveSources;
  tvAvNativeEpisodes = await tvAvNativeEnrichEpisodes(
    episodes,
    malId: malId,
    tmdbId: tmdbId,
    tmdbIsTv: tmdbIsTv,
    anime: scrobbleTitle != null || malId != null,
  );
  tvAvNativeSourceId = sourceId;
  tvAvNativeShowUrl = showUrl;
  tvAvNativeShowId = ShowId(showUrl ?? sourceId);
  tvAvNativeShowTitle = showTitle ?? '';
  tvAvNativeCover = cover;
  tvAvNativeCoverHeaders = coverHeaders;
  tvAvNativeMalId = malId;
  skipTitle = scrobbleTitle;
  skipImdbId = imdbId;
  skipTmdbId = tmdbId;
  skipIsTv = tmdbIsTv;
  tvAvNativeCategory = category;
  tvAvNativeShowGenres = showGenres;
  tvAvNativeShowIsAdult = showIsAdult;
  tvAvNativeResume = resume;
  tracker = TvPlaybackTracker(
    malId: malId,
    scrobbleTitle: scrobbleTitle,
    tmdbId: tmdbId,
    tmdbIsTv: tmdbIsTv,
    imdbId: imdbId,
  );
  if (!handlerBound) {
    tvAvNativeCh.setMethodCallHandler(tvAvNativeOnNativeCall);
    handlerBound = true;
  }

  final ep = tvAvNativeEpisodes[startIndex];
  VideoSource? src;
  try {
    src = await tvAvNativeResolveSource(ep);
  } catch (_) {
    return false;
  }
  if (src == null) return false;
  tvAvNativeRememberSkew(src);
  // Magnets / torrents are not streamed on Apple TV.
  if (src.url.toLowerCase().startsWith('magnet:') ||
      src.url.toLowerCase().endsWith('.torrent')) {
    return false;
  }
  ErrorReporting.debug(
    '[hutatsu-sub-timing] launch cat=$category quality=${src.quality} '
    'kind=${src.kind} container=${src.container.name} '
    'subs=${src.subtitles.length} '
    'delayPrefs=${sl<PlaybackPrefs>().subtitleDelaySeconds.toStringAsFixed(3)} '
    'url=${src.url}',
  );
  for (var i = 0; i < src.subtitles.length; i++) {
    final s = src.subtitles[i];
    ErrorReporting.debug(
      '[hutatsu-sub-timing] sourceSub[$i] default=${s.isDefault} '
      'lang=${s.lang} label=${s.label} fmt=${s.format} url=${s.url}',
    );
  }

  final prefs = sl<PlaybackPrefs>();
  final subStyle = captionStyleFromPrefs(
    scale: prefs.subtitleScale,
    colorHex: prefs.subtitleColorHex,
    bgOpacity: prefs.subtitleBgOpacity,
    font: prefs.subtitleFont,
    outlineType: prefs.subtitleOutlineType,
  );
  final subFontPath = await () async {
    await SubtitleFontService.instance.ensure(prefs.subtitleFont);
    return stageSubtitleFont(prefs.subtitleFont);
  }();

  final mark = resume.get(sourceId, tvAvNativeShowId, EpisodeId(ep.id));
  tvAvNativeAnnounceWatching(
    ep,
    positionMs: mark?.position.inMilliseconds ?? 0,
    durationMs: mark?.duration.inMilliseconds ?? 0,
  );
  tracker?.maybeMarkWatching();

  final warm = malId != null ? FillerService.instance.peekCache(malId) : null;
  final fillerFlags = tvAvNativeTvAvNativeFillerFlags(tvAvNativeEpisodes, warm ?? const {});
  if (malId != null) {
    unawaited(
      FillerService.instance.fillerEpisodes(malId).then((s) async {
        if (s.isEmpty && warm == null) return;
        try {
          await tvAvNativeCh.invokeMethod<void>('setFillerInfo', {
            'fillerFlags': tvAvNativeTvAvNativeFillerFlags(tvAvNativeEpisodes, s),
            'autoSkipFiller': prefs.autoSkipFiller,
          });
        } catch (e) {
          ErrorReporting.warning('filler info failed: $e', context: 'player');
        }
      }),
    );
  }

  final startupArtwork = [
    ep.thumbnail,
    loadingArtwork,
    cover,
  ].whereType<String>().where((url) => url.trim().isNotEmpty).firstOrNull;
  // Danmaku overlay session for the native surface. Started just
  // before launch so an unplayable source never triggers a provider
  // load; the first push may land before the native player is
  // presented, so Swift also pulls `danmakuOverlayItems` on load.
  tvAvNativeStartDanmakuSession(startIndex);
  // Danmaku impor lokal user ke payload channel native (fail-closed),
  // dimulai sesudah sumber ter-resolve: sumber tak bisa diputar tidak
  // memicu payload. Native menarik awal lewat danmakuOverlayItems.
  final danmakuPayloadSession = startDanmakuNativePayload(
    channel: tvAvNativeCh,
    sourceId: sourceId,
    showUrl: showUrl,
    episodeIndex: startIndex,
    episodeId: ep.id,
  );
  Map<String, dynamic>? res;
  try {
    onOpeningPlayer?.call();
    // Source already resolved above; opening the native player on
    // it is the handoff. Fire launched now, not at session close.
    onLaunched?.call();
    res = await tvAvNativeCh.invokeMapMethod<String, dynamic>('launch', {
      ...tvAvNativeStreamPayload(src, mark?.position.inMilliseconds ?? 0),
      'playerMode': 'system',
      'title': tvAvNativeShowTitle,
      'loadingArtwork': startupArtwork,
      'loadingLogo': ?loadingLogo,
      'loadingArtworkHeaders': ?playbackArtworkHeaders(
        ImageUrl.fromNullable(startupArtwork),
        cover,
        coverHeaders,
      ),
      'episodeLabel': tvAvNativeTvAvNativeEpisodeLabel(ep),
      'episodeLabels': [for (final e in tvAvNativeEpisodes) tvAvNativeTvAvNativeEpisodeLabel(e)],
      'episodeCount': tvAvNativeEpisodes.length,
      'startIndex': startIndex,
      'category': category,
      'availableCategories': availableCategories,
      'accentColor': AppColors.accent.toARGB32(),
      'defaultSpeed': prefs.defaultSpeed,
      'subtitleScale': subStyle.scale,
      'subtitleFgColor': subStyle.fgColor,
      'subtitleBgColor': subStyle.bgColor,
      'subtitleEdge': subStyle.edge,
      'subtitleEdgeType': subStyle.edgeType,
      'subtitleColorHex': prefs.subtitleColorHex,
      'subtitleOutlineType': prefs.subtitleOutlineType,
      'subtitleFontFamily': prefs.subtitleFont,
      'subtitlePositionPref': prefs.subtitlePosition,
      'subtitleBgOpacity': prefs.subtitleBgOpacity,
      'subtitleDelaySeconds': prefs.subtitleDelaySeconds,
      'subtitleFontPath': ?subFontPath,
      'subtitleApiKeySet': prefs.subtitleApiKey.trim().isNotEmpty,
      'megaSkip': prefs.megaSkip,
      'megaSkipSeconds': prefs.megaSkipSeconds,
      'skipIntro': prefs.skipIntro,
      'autoSkipOp': prefs.autoSkipOp,
      'autoSkipEd': prefs.autoSkipEd,
      'autoSkipRecap': prefs.autoSkipRecap,
      'autoSkipFiller': prefs.autoSkipFiller,
      'fillerFlags': fillerFlags,
      ...tvAvNativeDanmakuState(),
    });
  } on PlatformException catch (e) {
    ErrorReporting.debug('[TvAvNativePlayer] launch failed: $e');
    tvAvNativeStopDanmakuSession();
    tvAvNativeAnnounceBrowsing();
    await stopDanmakuNativePayload(danmakuPayloadSession);
    return false;
  } on MissingPluginException {
    ErrorReporting.debug('[TvAvNativePlayer] native player plugin missing');
    tvAvNativeStopDanmakuSession();
    tvAvNativeAnnounceBrowsing();
    await stopDanmakuNativePayload(danmakuPayloadSession);
    return false;
  }
  tvAvNativeStopDanmakuSession();

  final index = (res?['episodeIndex'] as num?)?.toInt() ?? startIndex;
  final posMs = (res?['positionMs'] as num?)?.toInt() ?? 0;
  final durMs = (res?['durationMs'] as num?)?.toInt() ?? 0;
  tvAvNativeSaveProgress(index, posMs, durMs);
  tracker?.stopLive();
  tvAvNativeAnnounceBrowsing();
  await stopDanmakuNativePayload(danmakuPayloadSession);
  return true;
}

/// Danmaku state handed to the Apple TV native player (launch payload
/// and the `toggleDanmaku` reply). Same fail-closed gate as every
/// other surface: [canEnable] is the identity half (loaded identity,
/// non-Kids, incognito off) that decides whether the transport-menu
/// toggle may turn the opt-in ON; turning OFF is always allowed.
/// [displayAllowed] additionally requires the opt-in and the content
/// half (proven-safe title or the 18+ toggle), so the native AVPlayer
/// overlay can never show danmaku the Flutter overlay would hide.
/// The production provider registry is still empty, so even
/// display-allowed means an honest empty overlay until a real
/// source is chosen.
Map<String, bool> appleTvDanmakuPayload({
  required bool optIn,
  required bool canEnable,
  required bool provenSafe,
  required bool adultToggle,
}) => {
  'danmakuEnabled': optIn,
  'danmakuCanEnable': canEnable,
  'danmakuDisplayAllowed':
      optIn && canEnable && (provenSafe || adultToggle),
};

/// The stored 18+ toggle, read fail-closed: a wrong-typed stored
/// value hides danmaku, never crashes the player.
bool tvAvNativeAdultToggleOn() {
  try {
    return sl.isRegistered<PlaybackPrefs>() &&
        sl<PlaybackPrefs>().nsfwSources;
  } on Object {
    return false;
  }
}

/// Live danmaku state for the native transport menu, recomputed
/// from prefs/profile at call time (never cached across a profile
/// or incognito flip).
Map<String, bool> tvAvNativeDanmakuState() => appleTvDanmakuPayload(
  optIn: danmakuOptInOn(),
  canEnable: danmakuCanEnableNow(),
  provenSafe: provenSafeTitle(
    genres: tvAvNativeShowGenres,
    isAdult: tvAvNativeShowIsAdult,
  ),
  adultToggle: tvAvNativeAdultToggleOn(),
);

/// Full fail-closed gate for the overlay session, recomputed from
/// live profile/incognito/prefs state at call time. A profile store
/// that is not registered yet reads as unloaded identity + Kids.
DanmakuGateContext tvAvNativeDanmakuGate() => DanmakuGateContext(
  identityLoaded: tvAvNativeDanmakuStore?.isLoadedForCurrentUser ?? false,
  isKidsProfile: tvAvNativeDanmakuStore?.activeProfile.isKids ?? true,
  incognito: IncognitoMode.on,
  provenSafeContent: provenSafeTitle(
    genres: tvAvNativeShowGenres,
    isAdult: tvAvNativeShowIsAdult,
  ),
  adultToggleOn: tvAvNativeAdultToggleOn(),
);

void tvAvNativeBindDanmakuStore() {
  final store = sl.isRegistered<ViewerProfileStore>()
      ? sl<ViewerProfileStore>()
      : null;
  if (identical(store, tvAvNativeDanmakuStore)) return;
  tvAvNativeDanmakuStore?.active.removeListener(
    tvAvNativeRefreshDanmakuSession,
  );
  tvAvNativeDanmakuStore?.identityRevision.removeListener(
    tvAvNativeRefreshDanmakuSession,
  );
  tvAvNativeDanmakuStore = store;
  store?.active.addListener(tvAvNativeRefreshDanmakuSession);
  store?.identityRevision.addListener(tvAvNativeRefreshDanmakuSession);
}

void tvAvNativeStartDanmakuSession(int index) {
  tvAvNativeStopDanmakuSession();
  tvAvNativeDanmakuIndex = index;
  // The registry is read, never written: production stays empty
  // until a real source is chosen (honest empty overlay).
  final registry = sl.isRegistered<DanmakuProviderRegistry>()
      ? sl<DanmakuProviderRegistry>()
      : DanmakuProviderRegistry();
  tvAvNativeDanmakuSession = AvPlayerDanmakuSession(
    registry: registry,
    send: (payload) {
      final items = payload['items'];
      danmakuNativeProviderHasItems = items is List && items.isNotEmpty;
      if (!danmakuNativeProviderHasItems && danmakuNativeImportHasItems) {
        return Future<void>.value();
      }
      return tvAvNativeCh.invokeMethod<void>('setDanmakuOverlay', payload);
    },
  );
  IncognitoMode.notifier.addListener(tvAvNativeRefreshDanmakuSession);
  PlaybackPrefs.danmakuChanges.addListener(tvAvNativeRefreshDanmakuSession);
  PlaybackPrefs.nsfwSourcesChanges.addListener(
    tvAvNativeRefreshDanmakuSession,
  );
  tvAvNativeBindDanmakuStore();
  tvAvNativeRefreshDanmakuSession();
}

void tvAvNativeStopDanmakuSession() {
  IncognitoMode.notifier.removeListener(tvAvNativeRefreshDanmakuSession);
  PlaybackPrefs.danmakuChanges.removeListener(
    tvAvNativeRefreshDanmakuSession,
  );
  PlaybackPrefs.nsfwSourcesChanges.removeListener(
    tvAvNativeRefreshDanmakuSession,
  );
  tvAvNativeDanmakuStore?.active.removeListener(
    tvAvNativeRefreshDanmakuSession,
  );
  tvAvNativeDanmakuStore?.identityRevision.removeListener(
    tvAvNativeRefreshDanmakuSession,
  );
  tvAvNativeDanmakuStore = null;
  tvAvNativeDanmakuSession?.dispose();
  tvAvNativeDanmakuSession = null;
  tvAvNativeDanmakuIndex = -1;
}

/// Pushes fresh gate/opt-in/episode state into the overlay session.
/// Runs on profile, incognito, and toggle flips while the native
/// player is open, so a gate closing mid-playback clears the native
/// overlay immediately and never calls a provider.
void tvAvNativeRefreshDanmakuSession() {
  final session = tvAvNativeDanmakuSession;
  if (session == null) return;
  tvAvNativeBindDanmakuStore();
  if (tvAvNativeDanmakuIndex < 0 ||
      tvAvNativeDanmakuIndex >= tvAvNativeEpisodes.length) {
    return;
  }
  final ep = tvAvNativeEpisodes[tvAvNativeDanmakuIndex];
  session.update(
    request: DanmakuRequest(
      sourceId: tvAvNativeSourceId,
      episodeId: EpisodeId(ep.id),
      // Same categorised episode URL the ExoPlayer TV surface uses.
      episodeUrl: tvEpisodeUrl(ep.url, tvAvNativeCategory),
      showUrl: tvAvNativeShowUrl,
      showTitle: tvAvNativeShowTitle.isEmpty ? null : tvAvNativeShowTitle,
      episodeNumber: ep.number,
      season: ep.season,
      category: tvAvNativeCategory,
      malId: tvAvNativeMalId,
      tmdbId: skipTmdbId,
      tmdbIsTv: skipIsTv,
      imdbId: skipImdbId,
    ),
    episodeIndex: tvAvNativeDanmakuIndex,
    optIn: danmakuOptInOn(),
    gate: tvAvNativeDanmakuGate(),
  );
}

/// Native transport-menu danmaku toggle. Goes through the one
/// shared guard ([toggleDanmakuOptIn]): gate re-checked at
/// activation, turning off always allowed. Returns the fresh
/// state so the menu re-renders from truth, not from a guess.
Future<Map<String, bool>> tvAvNativeHandleDanmakuToggle() async {
  await toggleDanmakuOptIn();
  tvAvNativeRefreshDanmakuSession();
  return tvAvNativeDanmakuState();
}

Future<dynamic> tvAvNativeOnNativeCall(MethodCall call) async {
  switch (call.method) {
    case 'resolveEpisode':
      final args = (call.arguments as Map).cast<String, dynamic>();
      final index = (args['index'] as num?)?.toInt() ?? -1;
      final category = (args['category'] as String?) ?? tvAvNativeCategory;
      if (index < 0 || index >= tvAvNativeEpisodes.length) return null;
      // Self-contained Sub/Dub swap — see TvNativePlayer.resolveEpisode.
      final epIndex = await tvAvNativeEnsureEpisodesForCategory(index, category);
      if (epIndex < 0 || epIndex >= tvAvNativeEpisodes.length) return null;
      final ep = tvAvNativeEpisodes[epIndex];
      final src = await tvAvNativeResolveSource(ep, category: category);
      if (src == null) return null;
      tvAvNativeRememberSkew(src);
      if (src.url.toLowerCase().startsWith('magnet:') ||
          src.url.toLowerCase().endsWith('.torrent')) {
        return null;
      }
      tvAvNativeCategory = category;
      // Episode/category actually playing changed: the overlay
      // session clears the old feed and reloads only if the gate
      // is still open.
      tvAvNativeDanmakuIndex = epIndex;
      tvAvNativeRefreshDanmakuSession();
      // Ganti episode native: episode lain membuang impor danmaku
      // user + clear ke renderer (fail-closed).
      activeDanmakuNativeSession?.updateEpisode(
        episodeIndex: epIndex,
        episodeId: ep.id,
      );
      final mark = tvAvNativeResume?.get(tvAvNativeSourceId, tvAvNativeShowId, EpisodeId(ep.id));
      tracker?.maybeMarkWatching();
      tvAvNativeAnnounceWatching(
        ep,
        positionMs: mark?.position.inMilliseconds ?? 0,
        durationMs: mark?.duration.inMilliseconds ?? 0,
      );
      return {
        ...tvAvNativeStreamPayload(src, mark?.position.inMilliseconds ?? 0),
        'episodeLabel': tvAvNativeTvAvNativeEpisodeLabel(ep),
      };
    case danmakuNativePullMethod:
      // Native menarik payload awal: provider + impor lokal digabung
      // satu keadaan overlay; kedua gate dicek ulang segar.
      tvAvNativeRefreshDanmakuSession();
      final providerSession = tvAvNativeDanmakuSession;
      final providerPayload = providerSession == null
          ? <String, Object?>{
              'displayAllowed': false,
              'episodeIndex': tvAvNativeDanmakuIndex,
              'items': const <Map<String, Object?>>[],
            }
          : await providerSession.currentPayload();
      return danmakuNativeCombinePayloads(
        providerPayload,
        danmakuNativePullReply(),
      );
    case 'saveProgress':
      final args = (call.arguments as Map).cast<String, dynamic>();
      final index = (args['index'] as num?)?.toInt() ?? -1;
      final posMs = (args['positionMs'] as num?)?.toInt() ?? 0;
      final durMs = (args['durationMs'] as num?)?.toInt() ?? 0;
      final completed = args['completed'] as bool? ?? false;
      tvAvNativeSaveProgress(index, posMs, durMs, completed: completed);
      if (index >= 0 && index < tvAvNativeEpisodes.length) {
        tracker?.liveProgress(
          index: index,
          episode: tvAvNativeEpisodes[index],
          positionMs: posMs,
          durationMs: durMs,
          playing: args['playing'] as bool? ?? true,
          completed: completed,
        );
        tvAvNativeAnnounceWatching(
          tvAvNativeEpisodes[index],
          positionMs: posMs,
          durationMs: durMs,
          playing: args['playing'] as bool? ?? true,
        );
      }
      return null;
    case 'trackingTick':
      // Slow heartbeat from the native player while it plays. Position-only:
      // no resume/history write, just the live tracker timeline.
      final args = (call.arguments as Map).cast<String, dynamic>();
      final index = (args['index'] as num?)?.toInt() ?? -1;
      if (index < 0 || index >= tvAvNativeEpisodes.length) return null;
      tracker?.liveProgress(
        index: index,
        episode: tvAvNativeEpisodes[index],
        positionMs: (args['positionMs'] as num?)?.toInt() ?? 0,
        durationMs: (args['durationMs'] as num?)?.toInt() ?? 0,
        playing: args['playing'] as bool? ?? true,
        completed: args['completed'] as bool? ?? false,
      );
      return null;
    case 'toggleDanmaku':
      return tvAvNativeHandleDanmakuToggle();
    case 'setCategory':
      // Same as Android TvNativePlayer: persist the choice and re-fetch via
      // CatalogueRepository so Z Mode's remembered cut updates before the
      // next resolveEpisode (sources() has no category arg).
      final cat = (call.arguments as Map)['category'] as String?;
      if (cat != null) {
        tvAvNativeCategory = cat;
        if (tvAvNativeShowUrl != null) {
          await sl<TitlePrefsStore>().setCategory(tvAvNativeSourceId, tvAvNativeShowUrl!, cat);
          try {
            final other = await sl<CatalogueRepository>().episodes(
              WebUrl(tvAvNativeShowUrl!),
              category: cat,
              sourceId: tvAvNativeSourceId,
            );
            if (other.isNotEmpty) {
              tvAvNativeEpisodes = await tvAvNativeEnrichEpisodes(other);
            }
          } catch (e) {
            ErrorReporting.warning('episode enrich failed: $e', context: 'player');
          }
        }
      }
      return null;
    case 'rememberSubtitle':
      final choice = (call.arguments as Map)['choice'] as String?;
      if (choice != null &&
          choice.isNotEmpty &&
          tvAvNativeShowUrl != null &&
          tvAvNativeShowUrl!.isNotEmpty) {
        await sl<TitlePrefsStore>().setSubtitleChoice(
          tvAvNativeSourceId,
          tvAvNativeShowUrl!,
          choice,
        );
      }
      return null;
    case 'setSubtitleScale':
      final s = (call.arguments as Map)['scale'] as num?;
      if (s != null) await sl<PlaybackPrefs>().setSubtitleScale(s.toDouble());
      return null;
    case 'setSubtitleColorHex':
      final hex = (call.arguments as Map)['hex'] as String?;
      if (hex != null) await sl<PlaybackPrefs>().setSubtitleColorHex(hex);
      return null;
    case 'setSubtitleBgOpacity':
      final o = (call.arguments as Map)['opacity'] as num?;
      if (o != null) {
        await sl<PlaybackPrefs>().setSubtitleBgOpacity(o.toDouble());
      }
      return null;
    case 'setSubtitleOutlineType':
      final t = (call.arguments as Map)['type'] as String?;
      if (t != null) await sl<PlaybackPrefs>().setSubtitleOutlineType(t);
      return null;
    case 'setSubtitleFont':
      final f = (call.arguments as Map)['font'] as String?;
      if (f != null) await sl<PlaybackPrefs>().setSubtitleFont(f);
      return null;
    case 'setSubtitlePosition':
      final p = (call.arguments as Map)['position'] as num?;
      if (p != null) await sl<PlaybackPrefs>().setSubtitlePosition(p.toInt());
      return null;
    case 'setDefaultSpeed':
      final s = (call.arguments as Map)['speed'] as num?;
      if (s != null) await sl<PlaybackPrefs>().setDefaultSpeed(s.toDouble());
      return null;
    case 'setSubtitleDelay':
      final d = (call.arguments as Map)['seconds'] as num?;
      if (d != null) {
        await sl<PlaybackPrefs>().setSubtitleDelaySeconds(d.toDouble());
      }
      return null;
    case 'stageSubtitleFont':
      final font = (call.arguments as Map)['font'] as String? ?? '';
      if (font.isEmpty) return null;
      await SubtitleFontService.instance.ensure(font);
      return await stageSubtitleFont(font);
    case 'searchSubtitles':
      final showSub = (tvAvNativeShowUrl != null && tvAvNativeShowUrl!.isNotEmpty)
          ? sl<TitlePrefsStore>().subtitleChoice(tvAvNativeSourceId, tvAvNativeShowUrl!)
          : null;
      final pref = showSub ?? sl<PlaybackPrefs>().subtitlePreference;
      final lang = (pref.isEmpty || pref == 'off') ? 'en' : pref;
      try {
        subResults = await SubtitleSearchService().search(
          tvAvNativeShowTitle,
          language: lang,
        );
      } catch (_) {
        subResults = const [];
      }
      return [
        for (final r in subResults) {'name': r.name, 'language': r.language},
      ];
    case 'downloadSubtitle':
      final idx = ((call.arguments as Map)['index'] as num?)?.toInt() ?? -1;
      if (idx < 0 || idx >= subResults.length) return null;
      try {
        final r = subResults[idx];
        final path = await SubtitleSearchService().download(r);
        return {
          'path': path,
          'language': r.language,
          'name': r.name,
          'format': r.format,
        };
      } catch (_) {
        return null;
      }
    case 'fetchSubtitle':
      // Native AVKit loads provider/online cue files through Dart so we get
      // the same Dio/headers path that Android Exo uses (many hosts 403
      // bare URLSession).
      final args = (call.arguments as Map).cast<String, dynamic>();
      final url = args['url'] as String?;
      if (url == null || url.isEmpty) return null;
      ErrorReporting.debug('[hutatsu-sub-timing] fetchSubtitle GET $url');
      final hdrs = <String, String>{};
      final rawH = args['headers'];
      if (rawH is Map) {
        rawH.forEach((k, v) => hdrs['$k'] = '$v');
      }
      try {
        final dio = NetworkClientProfile.cdnSubtitleFetch.create(
          extraHeaders: hdrs,
        );
        final res = await dio.get<String>(url);
        final text = res.data;
        if (text == null || text.trim().isEmpty) {
          ErrorReporting.debug('[hutatsu-sub-timing] fetchSubtitle empty response');
          return null;
        }
        var out = text;
        if (subtitleSkewSeconds.abs() >= 0.05) {
          var skew = subtitleSkewSeconds;
          var after = subtitleSkewAfterSeconds;
          // Blend pack intro.end delta with VTT-OP-gap delta. Marker-only
          // (~13s) ran a few seconds late; gap-only (~9s) a few seconds early.
          final playingIntroEnd = after + skew;
          final gapOnly = refineSubtitleSkewWithVttGap(
            vttText: text,
            playingIntroEnd: playingIntroEnd,
          );
          if (gapOnly != null) {
            final blended = (skew + gapOnly.seconds) / 2;
            ErrorReporting.debug(
              '[hutatsu-sub-timing] fetchSubtitle blend pack skew '
              'markers=${skew.toStringAsFixed(3)}s gap=${gapOnly.seconds.toStringAsFixed(3)}s '
              '→ ${blended.toStringAsFixed(3)}s '
              '(VTT OP resume ${gapOnly.afterSeconds.toStringAsFixed(3)}s, '
              'intro.end ${playingIntroEnd.toStringAsFixed(3)}s)',
            );
            skew = blended;
            // Keep marker `after` so title cards between pack intro.end and
            // first post-OP cue also shift.
            subtitleSkewSeconds = skew;
          }
          out = applySubtitleSkewToText(
            text,
            skewSeconds: skew,
            afterSeconds: after,
          );
          ErrorReporting.debug(
            '[hutatsu-sub-timing] fetchSubtitle applied pack skew '
            '${skew.toStringAsFixed(3)}s after ${after.toStringAsFixed(3)}s',
          );
        }
        ErrorReporting.debug(
          '[hutatsu-sub-timing] fetchSubtitle OK ${out.length} chars',
        );
        return {'text': out};
      } catch (e) {
        ErrorReporting.debug('[hutatsu-sub-timing] fetchSubtitle failed: $e');
        return null;
      }
    case 'probeHlsEpoch':
      final args = (call.arguments as Map).cast<String, dynamic>();
      final url = args['url'] as String?;
      if (url == null || url.isEmpty) {
        return {'seconds': 0.0, 'reason': 'missing url'};
      }
      final hdrs = <String, String>{};
      final rawH = args['headers'];
      if (rawH is Map) {
        rawH.forEach((k, v) => hdrs['$k'] = '$v');
      }
      return tvAvNativeProbeHlsEpoch(WebUrl(url), hdrs);
    case 'probeVttEncodeSkew':
      final args = (call.arguments as Map).cast<String, dynamic>();
      final streamUrl = args['streamUrl'] as String? ?? '';
      final subtitleUrl = args['subtitleUrl'] as String? ?? '';
      final streamDuration =
          (args['streamDuration'] as num?)?.toDouble() ?? 0;
      final hdrs = <String, String>{};
      final rawH = args['headers'];
      if (rawH is Map) {
        rawH.forEach((k, v) => hdrs['$k'] = '$v');
      }
      return tvAvNativeProbeVttEncodeSkew(
        MediaUrl(streamUrl),
        SubtitleUrl(subtitleUrl),
        streamDuration,
        hdrs,
      );
    case 'subtitleTimingLog':
      final msg = (call.arguments as Map?)?['message'] as String?;
      if (msg != null) ErrorReporting.debug('[hutatsu-sub-timing] $msg');
      return null;
    case 'sourcesFor':
      final args = (call.arguments as Map).cast<String, dynamic>();
      final index = (args['index'] as num?)?.toInt() ?? -1;
      final category = (args['category'] as String?) ?? tvAvNativeCategory;
      if (index < 0 || index >= tvAvNativeEpisodes.length) return const <Map>[];
      try {
        final sources = await resolve!(
          EpisodeUrl(tvEpisodeUrl(tvAvNativeEpisodes[index].url, category)),
        );
        return [
          for (var i = 0; i < sources.length; i++)
            {...tvAvNativeSrcMap(sources[i]), 'label': tvAvNativeSrcLabel(sources[i], i)},
        ];
      } catch (_) {
        return const <Map>[];
      }
    case 'skipsFor':
      final args = (call.arguments as Map).cast<String, dynamic>();
      final index = (args['index'] as num?)?.toInt() ?? -1;
      final durMs = (args['durationMs'] as num?)?.toInt() ?? 0;
      if (index < 0 || index >= tvAvNativeEpisodes.length) {
        return const <Map>[];
      }
      final ep = tvAvNativeEpisodes[index];
      final epNo = ep.number?.toInt() ?? (index + 1);
      try {
        final service = sl<SkipService>();
        final duration = Duration(milliseconds: durMs);
        final title = skipTitle;
        final skips = title != null
            ? await service.skipTimes(
                title: title,
                episode: epNo,
                duration: duration,
              )
            : await service.introDbTimes(
                imdbId: skipImdbId,
                tmdbId: skipTmdbId,
                isTv: skipIsTv,
                season: ep.season,
                episode: ep.number,
                duration: duration,
              );
        return [
          for (final s in skips)
            {
              'start': s.start.inMilliseconds,
              'end': s.end.inMilliseconds,
              'type': s.type,
            },
        ];
      } catch (_) {
        return const <Map>[];
      }
  }
  return null;
}
String tvAvNativeSrcLabel(VideoSource src, int i) {
  final l = src.label?.trim();
  if (l != null && l.isNotEmpty) return l;
  final q = src.quality?.trim();
  if (q != null && q.isNotEmpty) return q;
  return 'Server ${i + 1}';
}
Map<String, dynamic> tvAvNativeSrcMap(VideoSource src) => {
  'url': src.url,
  'headers': src.headers ?? const <String, String>{},
  'mimeType': tvAvNativeMimeFor(src),
  'quality': src.quality ?? '',
  'subtitleSkewSeconds': src.subtitleSkewSeconds ?? 0.0,
  'subtitleSkewAfterSeconds': src.subtitleSkewAfterSeconds ?? 0.0,
  'subtitles': [
    for (final s in src.subtitles)
      {
        'url': s.url,
        'lang': s.lang,
        'label': s.label ?? s.lang,
        'format': s.format ?? '',
      },
  ],
};
/// Swap `tvAvNativeEpisodes` to [category] when URL rewrite can't express the cut.
/// Returns the index to resolve (clamped if the other list is shorter).
Future<int> tvAvNativeEnsureEpisodesForCategory(
  int index,
  String category,
) async {
  if (index < 0 || index >= tvAvNativeEpisodes.length) return index;
  final current = tvAvNativeEpisodes[index];
  if (!categorySwitchNeedsEpisodeRefetch(current.url, category)) {
    return index;
  }
  if (tvAvNativeShowUrl == null) return index;
  try {
    final other = await sl<CatalogueRepository>().episodes(
      WebUrl(tvAvNativeShowUrl!),
      category: category,
      sourceId: tvAvNativeSourceId,
    );
    if (other.isEmpty) return index;
    tvAvNativeEpisodes = await tvAvNativeEnrichEpisodes(other);
    return index < tvAvNativeEpisodes.length ? index : 0;
  } catch (_) {
    return index;
  }
}
