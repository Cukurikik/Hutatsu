// God-file ronde 4: anggota statis diekstrak jadi top-level di
// library terpisah, tanpa perubahan perilaku.
import 'dart:async';
import 'package:flutter/services.dart';
import '../../core/di/injector.dart';
import 'package:hutatsu/core/collections/dedupe.dart';
import '../../core/metadata/synopsis.dart';
import '../../core/models/episode.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/filler_service.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/title_prefs.dart';
import '../../core/playback/resume_store.dart';
import '../../core/playback/skip_service.dart';
import '../../core/playback/subtitle_font_stage.dart';
import '../../core/playback/subtitle_search_service.dart';
import '../../core/repository/catalogue_repository.dart';
import '../../core/zmode/playback_resolver.dart';
import '../../core/zmode/zmode_ids.dart';
import '../../core/playback/tv_playback_tracker.dart';
import '../../core/playback/tv_track_helpers.dart';
import '../../core/theme/app_colors.dart';
import 'playback_loading_title.dart' show playbackArtworkHeaders;
import '../../core/theme/subtitle_font_service.dart';
import 'tv_progressive_sources.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'tv_native_danmaku.dart';
import 'danmaku_native_payload.dart';
import 'tv_native_state.dart';
import 'tv_native_sources.dart';

 // active torrent stream (stopped on switch/close)

/// Returns `false` when the episode could not be resolved or started (no
/// sources, torrent blocked, etc.). Callers should surface that to the user;
/// this method itself has no UI.
Future<bool> tvNativePlay({
  required SourceId sourceId,
  required List<Episode> episodes,
  required int startIndex,
  required ResumeStore resume,
  required Future<List<VideoSource>> Function(EpisodeUrl episodeUrl)
  resolveSources,
  Future<List<VideoSource>> Function(EpisodeUrl episodeUrl)? pollSources,
  ShowUrl? showUrl,
  String? showTitle,
  ImageUrl? cover,
  Map<String, String>? coverHeaders,
  ImageUrl? loadingArtwork,
  ImageUrl? loadingLogo,
  String category = 'sub',
  List<String> availableCategories = const [],
  MalId? malId,
  String? scrobbleTitle,
  TmdbId? tmdbId,
  bool tmdbIsTv = false,
  ImdbId? imdbId,
  String? synopsis,
  String? year,
  List<String> cast = const [],
  List<String> showGenres = const [],
  bool showIsAdult = false,
  void Function()? onLaunched,
}) async {
  if (startIndex < 0 || startIndex >= episodes.length) return false;
  lastFailureState = null;
  lastPlaybackErrorCodeState = null;
  lastPlaybackErrorIndexState = null;

  final session = ++tvNativeSession;
  tvNativeStopProgressiveSources();
  resolve = resolveSources;
  tvNativeEpisodes = episodes;
  tvNativeSourceId = sourceId;
  tvNativeShowUrl = showUrl;
  tvNativeShowId = ShowId(showUrl ?? sourceId);
  tvNativeShowTitle = showTitle ?? '';
  tvNativeCover = cover;
  tvNativeCoverHeaders = coverHeaders;
  tvNativeMalId = malId;
  skipTitle = scrobbleTitle;
  skipImdbId = imdbId;
  skipTmdbId = tmdbId;
  skipIsTv = tmdbIsTv;
  tvNativeCategory = category;
  tvNativeShowGenres = showGenres;
  tvNativeShowIsAdult = showIsAdult;
  tvNativeResume = resume;
  onLaunchedState = onLaunched;
  tracker = TvPlaybackTracker(
    malId: malId,
    scrobbleTitle: scrobbleTitle,
    tmdbId: tmdbId,
    tmdbIsTv: tmdbIsTv,
    imdbId: imdbId,
  );
  if (sourceId == ZmodeIds.sourceId && sl.isRegistered<PlaybackResolver>()) {
    final resolver = sl<PlaybackResolver>();
    progressiveSources = TvProgressiveSources(
      (url, cut) => resolver
          .resolveProgressive(EpisodeUrl(url), category: cut, stopAfterFirstWave: true)
          .map((event) => event.streams),
      poll: (url, cut) async =>
          (await resolver.polledSources(EpisodeUrl(url), category: cut)).sources,
    );
  } else if (pollSources != null) {
    progressiveSources = TvProgressiveSources(
      (url, _) => Stream.fromFuture(resolveSources(EpisodeUrl(url))),
      poll: (url, _) => pollSources(EpisodeUrl(url)),
    );
  }
  if (!handlerBound) {
    tvNativeCh.setMethodCallHandler(tvNativeOnNativeCall);
    handlerBound = true;
  }

  final ep = tvNativeEpisodes[startIndex];
  // Full subtitle style, computed the SAME way as the Flutter PlatformView TV
  // player so both render identically (colour, box, outline, font).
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

  // Filler flags: use warm cache immediately so launch isn't blocked; push an
  // update over the channel if the Tenrai fetch lands after the player is up.
  final warm = malId != null ? FillerService.instance.peekCache(malId) : null;
  final fillerFlags = tvNativeTvNativeFillerFlags(tvNativeEpisodes, warm ?? const {});
  if (malId != null) {
    unawaited(
      FillerService.instance.fillerEpisodes(malId).then((s) async {
        if (s.isEmpty && warm == null) return;
        final flags = tvNativeTvNativeFillerFlags(tvNativeEpisodes, s);
        try {
          await tvNativeCh.invokeMethod<void>('setFillerInfo', {
            'fillerFlags': flags,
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
  // before launch, armed only once an episode resolves, so an
  // unplayable source never triggers a provider load.
  final danmakuSession = tvNativeStartDanmakuSession(startIndex);
  // Danmaku impor lokal user ke payload channel native (fail-closed):
  // gate segar dicek sesi payload; native menarik payload awal lewat
  // danmakuOverlayItems dan menerima push setDanmakuOverlay saat gate
  // flip/ganti episode. Tanpa impor/gate tertutup = clear jujur.
  final danmakuPayloadSession = startDanmakuNativePayload(
    channel: tvNativeCh,
    sourceId: sourceId,
    showUrl: showUrl,
    episodeIndex: startIndex,
    episodeId: ep.id,
  );
  final launch = tvNativeCh.invokeMapMethod<String, dynamic>('launch', {
    'resolveOnOpen': true,
    'title': tvNativeShowTitle,
    // Pause-sheet metadata (shown after a few seconds paused).
    'synopsis': ?cleanSynopsis(synopsis),
    'year': ?year,
    'cast': cast.take(6).toList(),
    'loadingArtwork': startupArtwork,
    'loadingLogo': ?loadingLogo,
    'loadingArtworkHeaders': ?playbackArtworkHeaders(
      ImageUrl.fromNullable(startupArtwork),
      cover,
      coverHeaders,
    ),
    'episodeLabel': tvNativeTvNativeEpisodeLabel(ep),
    'episodeLabels': [for (final e in tvNativeEpisodes) tvNativeTvNativeEpisodeLabel(e)],
    // Up-next card picture; empty string = none.
    'episodeThumbs': [for (final e in tvNativeEpisodes) e.thumbnail ?? ''],
    'episodeCount': episodes.length,
    'startIndex': startIndex,
    'category': category,
    'availableCategories': availableCategories,
    'accentColor': AppColors.accent.toARGB32(),
    'decoderMode': prefs.tvDecoderMode.wireValue,
    // Playback + subtitle-style defaults from the shared prefs.
    'defaultSpeed': prefs.defaultSpeed,
    'volumeBoost': prefs.volumeBoost,
    // Buffer preset → ExoPlayer LoadControl. Resolved Dart-side so the
    // preset→number mapping stays in PlaybackPrefs (one place, unit-tested)
    // rather than being written a second time in Kotlin.
    ...prefs.exoBufferParams,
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
    ...tvNativeDanmakuState(),
  });
  // Enrichment can finish behind the player. Preserve the current cut if
  // an episode/category switch replaced the list while metadata was loading.
  unawaited(
    tvNativeEnrichEpisodes(
      episodes,
      malId: malId,
      tmdbId: tmdbId,
      tmdbIsTv: tmdbIsTv,
      anime: scrobbleTitle != null || malId != null,
    ).then((enriched) {
      if (tvNativeSession == session && identical(tvNativeEpisodes, episodes)) {
        tvNativeEpisodes = enriched;
      }
    }),
  );
  var isCurrentSession = false;
  final Map<String, dynamic>? res;
  try {
    res = await launch.whenComplete(() {
      isCurrentSession = tvNativeSession == session;
      if (isCurrentSession) {
        tvNativeSession++;
        tvNativeStopProgressiveSources();
      }
    });
  } finally {
    // Player closed or launch failed: end only this play's session.
    tvNativeStopDanmakuSession(danmakuSession);
  }

  if (!isCurrentSession) {
    await stopDanmakuNativePayload(danmakuPayloadSession);
    return true;
  }
  ErrorReporting.debug('[TvNativePlayer] launch returned: $res');

  // Player closed — stop any active torrent stream.
  tvNativeStopTorrent();
  // On close the native side returns the FINAL episode + position, so a session
  // that switched episodes saves progress against the right one.
  final index = (res?['episodeIndex'] as num?)?.toInt() ?? startIndex;
  final posMs = (res?['positionMs'] as num?)?.toInt() ?? 0;
  final durMs = (res?['durationMs'] as num?)?.toInt() ?? 0;
  tvNativeSaveProgress(index, posMs, durMs);
  tracker?.stopLive();
  // A fatal ExoPlayer error (e.g. PARSING_CONTAINER_NOT_SUPPORTED) is
  // reported on the channel BEFORE the activity finishes; the result flag
  // confirms it so launchTvPlayback can offer Try Next Source / Select Source.
  if ((res?['playbackError'] as bool?) ?? false) {
    lastPlaybackErrorCodeState ??= 'PLAYBACK_FAILED';
  }
  // Player closed → drop Watching, then restore browsing. The detail screen
  // stays mounted underneath and won't re-fire it.
  tvNativeAnnounceBrowsing();
  await stopDanmakuNativePayload(danmakuPayloadSession);
  return res?['launched'] == true && res?['sourceLookupFailed'] != true;
}
/// Handles native→Dart calls while the player is on screen.
Future<dynamic> tvNativeOnNativeCall(MethodCall call) async {
  switch (call.method) {
    case 'resolveEpisode':
      final session = tvNativeSession;
      final args = (call.arguments as Map).cast<String, dynamic>();
      final index = (args['index'] as num?)?.toInt() ?? -1;
      final category = (args['category'] as String?) ?? tvNativeCategory;
      if (index < 0 || index >= tvNativeEpisodes.length) return null;
      // Self-contained Sub/Dub swap: don't rely on setCategory finishing
      // first (Kotlin fires both; Flutter may interleave them). Opaque
      // episode urls need the other cut's list or Sub keeps playing Dub.
      final epIndex = args['opening'] == true
          ? index
          : await tvNativeEnsureEpisodesForCategory(index, category);
      if (tvNativeSession != session || epIndex < 0 || epIndex >= tvNativeEpisodes.length) {
        return null;
      }
      final ep = tvNativeEpisodes[epIndex];
      final picked = await tvNativeResolveSource(ep, category: category);
      if (tvNativeSession != session || picked == null) return null;
      final src = await tvNativeWithSkewedSubtitles(picked);
      if (tvNativeSession != session) return null;
      final playUrl = await tvNativePlayableUrl(
        src.url,
        fileIndex: src.torrentFileIndex,
        episode: src.torrentEpisode,
      );
      if (tvNativeSession != session || playUrl == null) return null;
      tvNativeCategory = category;
      tvNativeArmDanmakuSession(epIndex);
      if (args['opening'] == true) {
        // Source resolved and playable: the payload below is the
        // handoff to the native player. Fire launched now, not
        // when the session closes.
        final launchedCallback = onLaunchedState;
        onLaunchedState = null;
        launchedCallback?.call();
      }
      // Ganti episode native: episode lain membuang impor danmaku
      // user + clear ke renderer (fail-closed).
      activeDanmakuNativeSession?.updateEpisode(
        episodeIndex: epIndex,
        episodeId: ep.id,
      );
      tracker?.maybeMarkWatching();
      final mark = tvNativeResume?.get(tvNativeSourceId, tvNativeShowId, EpisodeId(ep.id));
      // Episode switch / Next Episode → advance the Discord "Watching" line.
      tvNativeAnnounceWatching(
        ep,
        positionMs: mark?.position.inMilliseconds ?? 0,
        durationMs: mark?.duration.inMilliseconds ?? 0,
      );
      return {
        ...tvNativeStreamPayload(src, mark?.position.inMilliseconds ?? 0),
        'url': playUrl,
        'episodeLabel': tvNativeTvNativeEpisodeLabel(ep),
        // The provider that served this episode, for the native Info panel.
        'providerName': tvNativeProviderName(epIndex, category),
      };
    case danmakuNativePullMethod:
      // Native menarik payload awal: provider + impor lokal digabung
      // satu keadaan overlay; kedua gate dicek ulang segar, tertutup
      // = clear + impor dibuang.
      return danmakuNativeCombinePayloads(
        await tvNativeDanmakuOverlayItems(call.arguments),
        danmakuNativePullReply(),
      );
    case 'saveProgress':
      final args = (call.arguments as Map).cast<String, dynamic>();
      final index = (args['index'] as num?)?.toInt() ?? -1;
      final posMs = (args['positionMs'] as num?)?.toInt() ?? 0;
      final durMs = (args['durationMs'] as num?)?.toInt() ?? 0;
      final completed = args['completed'] as bool? ?? false;
      tvNativeSaveProgress(index, posMs, durMs, completed: completed);
      if (index >= 0 && index < tvNativeEpisodes.length) {
        tracker?.liveProgress(
          index: index,
          episode: tvNativeEpisodes[index],
          positionMs: posMs,
          durationMs: durMs,
          playing: args['playing'] as bool? ?? true,
          completed: completed,
        );
        tvNativeAnnounceWatching(
          tvNativeEpisodes[index],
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
      if (index < 0 || index >= tvNativeEpisodes.length) return null;
      final position = (args['positionMs'] as num?)?.toInt() ?? 0;
      final duration = (args['durationMs'] as num?)?.toInt() ?? 0;
      final progressive = progressiveSources;
      if (progressive != null &&
          duration > 0 &&
          position >= duration * .85 &&
          index + 1 < tvNativeEpisodes.length &&
          args['playing'] == true) {
        unawaited(
          progressive.prefetch(
            WebUrl(tvEpisodeUrl(tvNativeEpisodes[index + 1].url, tvNativeCategory)),
            tvNativeCategory,
          ),
        );
      }
      tracker?.liveProgress(
        index: index,
        episode: tvNativeEpisodes[index],
        positionMs: (args['positionMs'] as num?)?.toInt() ?? 0,
        durationMs: (args['durationMs'] as num?)?.toInt() ?? 0,
        playing: args['playing'] as bool? ?? true,
        completed: args['completed'] as bool? ?? false,
      );
      return null;
    case 'toggleDanmaku':
      return tvNativeHandleDanmakuToggle();
    case 'setCategory':
      // The native player switched sub/dub — remember it for this title so the
      // next launch opens in the same version (mirrors the ExoPlayer player).
      // Also re-fetch via CatalogueRepository so Z Mode's remembered cut
      // updates before the next resolveEpisode (sources() has no category
      // arg). SourceRepository would leave the cut on sub and keep Japanese.
      final cat = (call.arguments as Map)['category'] as String?;
      if (cat != null) {
        tvNativeCategory = cat;
        if (tvNativeShowUrl != null) {
          await sl<TitlePrefsStore>().setCategory(tvNativeSourceId, tvNativeShowUrl!, cat);
          try {
            final other = await sl<CatalogueRepository>().episodes(
              WebUrl(tvNativeShowUrl!),
              category: cat,
              sourceId: tvNativeSourceId,
            );
            if (other.isNotEmpty) {
              tvNativeEpisodes = await tvNativeEnrichEpisodes(other);
            }
          } catch (e) {
            ErrorReporting.warning('episode enrich failed: $e', context: 'player');
          }
        }
      }
      // Cut changed: the request key follows the new category.
      tvNativeRefreshDanmakuSession();
      return null;
    case 'rememberSubtitle':
      // Native track pick — remember it for this show, same as the mpv
      // player's in-player picker. 'off' is a real choice, not empty.
      final choice = (call.arguments as Map)['choice'] as String?;
      if (choice != null &&
          choice.isNotEmpty &&
          tvNativeShowUrl != null &&
          tvNativeShowUrl!.isNotEmpty) {
        await sl<TitlePrefsStore>().setSubtitleChoice(
          tvNativeSourceId,
          tvNativeShowUrl!,
          choice,
        );
      }
      return null;
    case 'setSubtitleScale':
      // In-player subtitle-size change — persist so it sticks next launch.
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
    case 'stageSubtitleFont':
      final font = (call.arguments as Map)['font'] as String? ?? '';
      if (font.isEmpty) return null;
      await SubtitleFontService.instance.ensure(font);
      return await stageSubtitleFont(font);
    case 'searchSubtitles':
      // OpenSubtitles search for the current show; results cached for download.
      // The show's own pick beats the global preference for the search lang.
      final showSub = (tvNativeShowUrl != null && tvNativeShowUrl!.isNotEmpty)
          ? sl<TitlePrefsStore>().subtitleChoice(tvNativeSourceId, tvNativeShowUrl!)
          : null;
      final pref = showSub ?? sl<PlaybackPrefs>().subtitlePreference;
      final lang = (pref.isEmpty || pref == 'off') ? 'en' : pref;
      try {
        subResults = await SubtitleSearchService().search(
          tvNativeShowTitle,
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
    case 'resolveTorrent':
      // A magnet/.torrent picked from the Sources menu → local stream URL.
      final url = (call.arguments as Map)['url'] as String?;
      return url == null ? null : await tvNativePlayableUrl(WebUrl(url));
    case 'sourcesFor':
      // The full mirror list for the Server/Source picker, and the mirror
      // walk the native player runs after a playback error. `refresh: true`
      // (sent once, after an HTTP 403 with no untried mirror left) means the
      // links have expired: fetch a FULL fresh set, the way the phone does.
      final args = (call.arguments as Map).cast<String, dynamic>();
      final index = (args['index'] as num?)?.toInt() ?? -1;
      final category = (args['category'] as String?) ?? tvNativeCategory;
      final refresh = args['refresh'] == true;
      if (index < 0 || index >= tvNativeEpisodes.length) return const <Map>[];
      final session = tvNativeSession;
      final requestCategory = tvNativeCategory;
      bool stale() => tvNativeSession != session || tvNativeCategory != requestCategory;
      try {
        final url = tvEpisodeUrl(tvNativeEpisodes[index].url, category);
        final progressive = progressiveSources;
        var sources = progressive != null
            ? await progressive.latest(WebUrl(url), category)
            : await tvNativeSnapshotOrResolve(WebUrl(url));
        if (stale()) return const <Map>[];
        if (refresh) {
          final fresh = await tvNativeFreshSources(WebUrl(url));
          if (stale()) return const <Map>[];
          if (fresh.isNotEmpty) {
            if (progressive != null &&
                identical(progressive, progressiveSources)) {
              progressive.addMirrors(WebUrl(url), category, fresh);
            }
            sources = tvNativeMergeSourcesByUrl(sources, fresh);
          }
        }
        final prepared = await tvNativePrepareSources(sources);
        if (stale()) return const <Map>[];
        return [
          for (var i = 0; i < prepared.length; i++)
            {...tvNativeSrcMap(prepared[i]), 'label': tvNativeServerLabel(prepared[i], i)},
        ];
      } catch (_) {
        return const <Map>[];
      }
    case 'pauseInfo':
      // Asked by the native pause sheet (Home launches don't carry a synopsis).
      // On demand, so nothing is fetched for a video that is never paused.
      final url = tvNativeShowUrl;
      if (url == null) return const <String, dynamic>{};
      try {
        final d = await sl<CatalogueRepository>().detail(
          WebUrl(url),
          category: tvNativeCategory,
          sourceId: tvNativeSourceId,
        );
        return <String, dynamic>{
          'synopsis': cleanSynopsis(d.description),
          'year': d.year,
          'cast': d.cast.take(6).toList(),
        };
      } catch (_) {
        return const <String, dynamic>{};
      }
    case 'skipsFor':
      final args = (call.arguments as Map).cast<String, dynamic>();
      final index = (args['index'] as num?)?.toInt() ?? -1;
      final durMs = (args['durationMs'] as num?)?.toInt() ?? 0;
      if (index < 0 || index >= tvNativeEpisodes.length) {
        return const <Map>[];
      }
      final ep = tvNativeEpisodes[index];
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
    case 'playbackError':
      // Native ExoPlayer hit a playback error (e.g. PARSING_CONTAINER_NOT_SUPPORTED).
      // Mark the source unhealthy so the resolver deprioritizes it next time,
      // and invalidate the winner cache so the next resolve re-sweeps.
      {
        final args = (call.arguments as Map).cast<String, dynamic>();
        final code = args['errorCode'] as String? ?? '';
        final msg = args['message'] as String? ?? '';
        final index = (args['index'] as num?)?.toInt() ?? -1;
        ErrorReporting.debug(
          '[TvNativePlayer] playbackError · code=$code msg=$msg index=$index',
        );
        lastPlaybackErrorCodeState = code.isEmpty ? 'PLAYBACK_FAILED' : code;
        lastPlaybackErrorIndexState = index >= 0 && index < tvNativeEpisodes.length
            ? index
            : null;
        unawaited(tvNativeHandlePlaybackError(code, msg, index));
        return null;
      }
  }
  return null;
}
/// Handles a playback error reported by the native ExoPlayer — excludes the
/// source that served it for THIS episode so the next resolve sweeps past it.
///
/// Nothing is written to the source health store: the phone player doesn't,
/// and a health strike hid the whole source from sweeps and search for 30
/// minutes after ONE bad mirror (4KHDHub then "only worked sometimes" on TV).
Future<void> tvNativeHandlePlaybackError(
  String code,
  String message,
  int index,
) async {
  if (tvNativeShowUrl == null) return;
  // The actual source that served the stream (fourkhdhub, etc.) — for metadata
  // (zm) this differs from tvNativeSourceId (which is 'zm').
  SourceId failedSourceId = tvNativeSourceId;
  if (ZmodeIds.isZ(WebUrl(tvNativeShowUrl!)) && index >= 0 && index < tvNativeEpisodes.length) {
    final epUrl = tvEpisodeUrl(tvNativeEpisodes[index].url, tvNativeCategory);
    if (sl.isRegistered<PlaybackResolver>()) {
      final resolver = sl<PlaybackResolver>();
      failedSourceId =
          SourceId(resolver.resolvedSourceId(EpisodeUrl(epUrl), category: tvNativeCategory) ?? tvNativeSourceId);
      // Exclude THIS source for THIS episode, rather than forgetting
      // everything we know about the episode. invalidateWinner wipes the
      // _unplayable set as part of its job, so using it here would clear the
      // very memory we are trying to write and the next sweep would hand
      // back the same dead link. Same call the phone player makes.
      resolver.markSourceUnplayable(
        EpisodeUrl(epUrl),
        failedSourceId,
        category: tvNativeCategory,
      );
    }
  }
  ErrorReporting.debug(
    '[TvNativePlayer] playbackError · excluded $failedSourceId for this episode',
  );
}
/// Test hook for native→Dart calls (the channel handler is private).
Future<dynamic> tvNativeDebugHandleNativeCall(MethodCall call) =>
    tvNativeOnNativeCall(call);
/// [existing] in order, each replaced by its [fresh] twin (newer headers,
/// cookies and tokens), then the new [fresh] links. One entry per url.
List<VideoSource> tvNativeMergeSourcesByUrl(
  List<VideoSource> existing,
  List<VideoSource> fresh,
) {
  // Keep-last at first position: the fresh twin (newer headers,
  // cookies, tokens) replaces the stale entry without moving it.
  return dedupeBy(
    [...existing, ...fresh],
    (source) => source.url,
    keep: DedupeKeep.last,
  );
}
/// A full (non-fast) resolve for expired links. Never throws: a timeout or
/// failure returns no links and the caller keeps what it already had.
Future<List<VideoSource>> tvNativeFreshSources(WebUrl url) async {
  try {
    if (sl.isRegistered<CatalogueRepository>()) {
      return await sl<CatalogueRepository>()
          .sources(EpisodeUrl(url), sourceId: tvNativeSourceId, fast: false)
          .timeout(refreshTimeoutState);
    }
    return await resolve!(EpisodeUrl(url)).timeout(refreshTimeoutState);
  } catch (e) {
    ErrorReporting.debug('[TvNativePlayer] refresh failed · $e');
    return const [];
  }
}
