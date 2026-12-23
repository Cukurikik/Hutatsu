// God-file ronde 4: anggota statis diekstrak jadi top-level di
// library terpisah, tanpa perubahan perilaku.
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/di/injector.dart';
import '../../core/stremio/stremio_ref.dart';
import '../../core/download/download_manager.dart';
import '../../core/download/download_record.dart';
import '../../core/download/episode_download_source_sheet.dart'
    show matchDownloadEpisode, resolveEpisodeDownloadShowId;
import '../../core/repository/catalogue_repository.dart';
import '../../core/discord/discord_rpc.dart';
import '../../core/live_activity/local_live_activity.dart';
import '../../core/models/episode.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/tv_track_helpers.dart';
import '../../core/tracker/tracker_hub.dart';
import 'player_engine_fallback.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'phone_playback_launch.dart';
import 'phone_playback_args.dart';
import 'phone_native_state.dart';
import 'phone_native_play.dart';
import 'phone_native_resolve.dart';

Future<dynamic> phoneNativeCallCases1(MethodCall call) async {
  switch (call.method) {
    case 'playbackStarted':
      final args = phoneNativeCallArgs(call);
      if (args?['sessionId'] == phoneNativeSessionId) {
        phoneNativeStarted.value = true;
        // A first frame on the dock's view means it is minimized, not in front.
        phoneNativeInFront.value = args?['docked'] != true;
      }
      final frame = dockFrame;
      if (frame != null &&
          !frame.isCompleted &&
          args?['docked'] == true &&
          args?['sessionId'] == dockedSession) {
        frame.complete();
      }
      final index = (args?['index'] as num?)?.toInt() ?? -1;
      if (args?['sessionId'] == phoneNativeSessionId &&
          phoneNativeClosed?.isCompleted == false &&
          index >= 0 &&
          index < phoneNativeEpisodes.length) {
        final scope = (phoneNativeSessionId, index, phoneNativeCategory, phoneNativeEpisodes[index]);
        if (phoneNativePollSources != null && scope != mirrorPollScope) {
          mirrorPollScope = scope;
          unawaited(phoneNativePollLateMirrors(scope));
        }
      }
      // Like the MPV player: starting only marks the title as "watching".
      // The episode itself counts as watched later, past 92% (see
      // phoneNativeSaveProgress), so opening and closing straight away changes nothing.
      if (!markedWatching &&
          !phoneNativePeek &&
          phoneNativeClosed?.isCompleted == false &&
          sl.isRegistered<TrackerHub>() &&
          (phoneNativeMalId != null ||
              (phoneNativeScrobbleTitle?.isNotEmpty ?? false) ||
              phoneNativeTmdbId != null ||
              (phoneNativeImdbId?.isNotEmpty ?? false))) {
        markedWatching = true;
        unawaited(
          sl<TrackerHub>().markWatching(
            malId: phoneNativeMalId,
            title: phoneNativeScrobbleTitle,
            tmdbId: phoneNativeTmdbId,
            tmdbIsTv: phoneNativeTmdbIsTv,
            imdbId: phoneNativeImdbId,
            simklLive: true,
          ),
        );
      }
      return null;
    case 'watchDownloadOptions':
    case 'watchDownloadChoose':
    case 'watchDownloadAction':
      final args = phoneNativeCallArgs(call);
      final index = phoneWatchActionIndex(
        args,
        sessionId: phoneNativeSessionId,
        episodeCount: phoneNativeEpisodes.length,
        playerOpen: phoneNativeClosed?.isCompleted == false && !phoneNativePeek,
      );
      if (index == null ||
          !phoneNativeAllowDownloads ||
          (phoneNativeShowUrl?.isEmpty ?? true) ||
          !sl.isRegistered<DownloadManager>()) {
        return null;
      }
      final original = phoneNativeEpisodes[index];
      if (original.url.startsWith('file:') ||
          original.url.startsWith('content:') ||
          (original.unavailable?.isNotEmpty ?? false)) {
        return null;
      }
      final manager = sl<DownloadManager>();
      final downloadSession = phoneNativeSessionId;
      final requestToken = call.method == 'watchDownloadOptions'
          ? ++downloadToken
          : null;
      if (requestToken != null) downloadChoice = null;
      final downloadShowId = await resolveEpisodeDownloadShowId(
        sourceId: phoneNativeSourceId,
        showUrl: phoneNativeShowUrl!,
        knownId: EntityId.fromNullable(phoneNativeDownloadShowId),
        downloads: manager.all,
        loadShowId: () async => (await sl<CatalogueRepository>().detail(
          WebUrl(phoneNativeShowUrl!),
          sourceId: phoneNativeSourceId,
        )).id,
      );
      if (downloadSession != phoneNativeSessionId ||
          phoneNativeClosed?.isCompleted != false ||
          (requestToken != null && requestToken != downloadToken)) {
        return null;
      }
      phoneNativeDownloadShowId = ShowId(downloadShowId);
      final record = manager.recordFor(
        phoneNativeSourceId,
        ShowId(downloadShowId),
        EpisodeId(original.id),
      );
      final active =
          record != null &&
          {
            DownloadStatus.downloading,
            DownloadStatus.paused,
            DownloadStatus.queued,
            DownloadStatus.resolving,
          }.contains(record.status);
      if (call.method == 'watchDownloadAction') {
        if (!active) return false;
        switch (args?['action']) {
          case 'pause':
            await manager.pause(record);
            return true;
          case 'resume':
            await manager.resume(record);
            return true;
          case 'cancel':
            await manager.cancel(record);
            return true;
          default:
            return false;
        }
      }
      if (call.method == 'watchDownloadChoose') {
        final choice = downloadChoice;
        final source = args?['source'];
        if (active ||
            choice == null ||
            choice.index != index ||
            args?['token'] != choice.token ||
            source is! int ||
            source < 0 ||
            source >= choice.sources.length) {
          return false;
        }
        downloadChoice = null;
        final selected = choice.sources[source];
        await manager.enqueueSource(
          sourceId: phoneNativeSourceId,
          showId: ShowId(downloadShowId),
          showTitle: phoneNativeShowTitle,
          cover: phoneNativeCover,
          coverHeaders: phoneNativeCoverHeaders,
          showUrl: ShowUrl(phoneNativeShowUrl ?? phoneNativeShowId),
          category: choice.category,
          episode: choice.episode,
          source: selected,
          qualityLabel: selected.quality ?? 'auto',
          fallbacks: choice.sources,
          nowMs: DateTime.now().millisecondsSinceEpoch,
          malId: phoneNativeMalId,
        );
        return true;
      }
      if (active) return {'status': record.status.name};
      final requestedCategory = args?['category'];
      if (requestedCategory != null && requestedCategory is! String) {
        return null;
      }
      final category = requestedCategory as String? ?? phoneNativeCategory;
      if (category != phoneNativeCategory && !phoneNativeAvailableCategories.contains(category)) {
        return null;
      }
      final session = phoneNativeSessionId;
      final token = requestToken!;
      downloadChoice = null;
      Episode? episode = original;
      final repo = sl<CatalogueRepository>();
      if (category != phoneNativeCategory) {
        episode = matchDownloadEpisode(
          original,
          await repo.episodes(
            WebUrl(phoneNativeShowUrl ?? phoneNativeShowId),
            sourceId: phoneNativeSourceId,
            category: category,
          ),
        );
      }
      final sources = episode == null
          ? <VideoSource>[]
          : DownloadManager.sourcesForDownloadCategory(
              await repo.sources(
                EpisodeUrl(episode.url),
                sourceId: phoneNativeSourceId,
                fast: false,
              ),
              category,
            );
      if (session != phoneNativeSessionId ||
          token != downloadToken ||
          phoneNativeClosed?.isCompleted != false) {
        return null;
      }
      if (episode != null) {
        downloadChoice = (
          token: token,
          index: index,
          category: category,
          episode: episode,
          sources: sources,
        );
      }
      return {
        'token': token,
        'category': category,
        'categories': phoneNativeAvailableCategories,
        'sources': [
          for (var i = 0; i < sources.length; i++)
            phoneSourceMap(sources[i], i),
        ],
      };
    case 'watchEpisodeState':
    case 'setWatchEpisodeWatched':
    case 'watchEpisodeMirrors':
      final args = phoneNativeCallArgs(call);
      final index = phoneWatchActionIndex(
        args,
        sessionId: phoneNativeSessionId,
        episodeCount: phoneNativeEpisodes.length,
        playerOpen: phoneNativeClosed?.isCompleted == false && !phoneNativePeek,
      );
      if (index == null) return null;
      final session = phoneNativeSessionId;
      final requestCategory = phoneNativeCategory;
      final ep = phoneNativeEpisodes[index];
      if (call.method == 'watchEpisodeState') {
        return {
          'watched':
              phoneNativeResume?.get(phoneNativeSourceId, phoneNativeShowId, EpisodeId(ep.id))?.finished ?? false,
        };
      }
      if (call.method == 'setWatchEpisodeWatched') {
        final watched = args?['watched'];
        if (watched is! bool || phoneNativeResume == null) return false;
        await phoneNativeResume!.setWatched(
          phoneNativeSourceId,
          phoneNativeShowId,
          EpisodeId(ep.id),
          watched: watched,
        );
        if (session != phoneNativeSessionId || phoneNativeClosed?.isCompleted != false) {
          return false;
        }
        if (watched) {
          unawaited(
            phoneScrobbleOnLaunch(
              episode: ep,
              episodes: phoneNativeEpisodes,
              malId: phoneNativeMalId,
              scrobbleTitle: phoneNativeScrobbleTitle ?? phoneNativeShowTitle,
              tmdbId: phoneNativeTmdbId,
              tmdbIsTv: phoneNativeTmdbIsTv,
              imdbId: phoneNativeImdbId,
              auto: false,
            ),
          );
        }
        return true;
      }
      final sources = sl.isRegistered<CatalogueRepository>()
          ? await sl<CatalogueRepository>().sources(
              EpisodeUrl(tvEpisodeUrl(ep.url, phoneNativeCategory)),
              sourceId: phoneNativeSourceId,
              fast: false,
            )
          : await phoneNativePhoneNativeResolveSources(ep);
      final prepared = phoneNativeRememberEngineSources(
        index,
        await phoneNativePrepareSources(sources),
        session: session,
        category: requestCategory,
      );
      if (session != phoneNativeSessionId || phoneNativeClosed?.isCompleted != false) return null;
      if (phoneNativeSourceId == stremioSourceId) stremioSources[index] = prepared;
      return [
        for (var i = 0; i < prepared.length; i++)
          {
            ...phoneSourceMap(prepared[i], i),
            'positionMs': phoneNativeAutoResume ? phoneNativePhoneNativeResumePosition(ep) : 0,
            'episodeLabel': phoneNativePhoneNativeEpisodeLabel(ep),
          },
      ];
  }
  return null;
}
Future<dynamic> phoneNativeCallCases2(MethodCall call) async {
  switch (call.method) {
    case 'tryOtherPlayer':
      final args = phoneNativeCallArgs(call);
      final index = phoneWatchActionIndex(
        args,
        sessionId: phoneNativeSessionId,
        episodeCount: phoneNativeEpisodes.length,
        playerOpen: phoneNativeClosed?.isCompleted == false,
      );
      if (index == null ||
          phoneNativeOnEngineFallback == null ||
          phoneNativeEngineFallback == null) {
        return false;
      }
      final url = args?['url'];
      VideoSource? source;
      for (final candidate
          in engineSources[index] ?? const <VideoSource>[]) {
        if (candidate.url == url) {
          source = candidate;
          break;
        }
      }
      if (source == null) return false;
      // A torrent can never phoneNativePlay natively — yield to mpv even when the
      // auto-switch toggle is off. Anything else needs the toggle, unless
      // the user tapped Switch Player themselves.
      final manual = args?['manual'] == true;
      if (!manual &&
          !isNativeBlockedTorrent(source) &&
          !sl<PlaybackPrefs>().autoPlayerFallback) {
        return false;
      }
      // A manual switch isn't a failure — recording it in the shared
      // fallback tracker would make the SECOND manual switch for the same
      // episode permanently a no-op (next() is one-shot per engine/source).
      if (!manual &&
          phoneNativeEngineFallback!.next(
                enabled: true,
                failedEngine: PlaybackEngine.nativePlayer,
                episodeUrl: EpisodeUrl(phoneNativeEpisodes[index].url),
                category: phoneNativeCategory,
                source: source,
              ) !=
              PlaybackEngine.mpv) {
        return false;
      }
      final position = (args?['positionMs'] as num?)?.toInt() ?? 0;
      pendingEngineFailure = (
        episodes: List.of(phoneNativeEpisodes),
        index: index,
        source: source,
        position: Duration(milliseconds: position < 0 ? 0 : position),
        category: phoneNativeCategory,
      );
      return true;
    case 'sourcesFor':
      final args = phoneNativeCallArgs(call);
      final index = (args?['index'] as num?)?.toInt() ?? -1;
      if (index < 0 || index >= phoneNativeEpisodes.length) return const <Map>[];
      final refresh = args?['refresh'] == true;
      final requestedSession = args?['sessionId'];
      if ((refresh || requestedSession != null) &&
          requestedSession != phoneNativeSessionId) {
        return const <Map>[];
      }
      final session = phoneNativeSessionId;
      final requestCategory = phoneNativeCategory;
      final ep = phoneNativeEpisodes[index];
      final cached = phoneNativeCachedSourcesFor(index);
      final existing = cached ?? const <VideoSource>[];
      List<VideoSource> arrivals = const [];
      if (refresh) {
        try {
          if (sl.isRegistered<CatalogueRepository>()) {
            arrivals = await sl<CatalogueRepository>()
                .sources(
                  EpisodeUrl(tvEpisodeUrl(ep.url, requestCategory)),
                  sourceId: phoneNativeSourceId,
                  fast: false,
                )
                .timeout(const Duration(seconds: 15));
          } else {
            arrivals = await phoneNativePhoneNativeResolveSources(
              ep,
            ).timeout(const Duration(seconds: 15));
          }
        } catch (_) {
          return const <Map>[];
        }
      } else if (cached == null ||
          (phoneNativeSourceId == stremioSourceId &&
              index == phoneNativeStartIndex &&
              cached.length == 1 &&
              cached.single.url == seedSource?.url)) {
        arrivals = await phoneNativePhoneNativeResolveSources(ep, preferPolled: cached == null);
      } else if (phoneNativePollSources case final poll?) {
        // Read the running resolve's snapshot without queuing another scrape.
        try {
          arrivals = (await poll(
            EpisodeUrl(tvEpisodeUrl(ep.url, requestCategory)),
          ).timeout(const Duration(seconds: 2))).sources;
        } catch (_) {
          // Keep the mirrors already available.
        }
      }
      if (session != phoneNativeSessionId ||
          requestCategory != phoneNativeCategory ||
          phoneNativeClosed?.isCompleted != false) {
        return const <Map>[];
      }
      final seen = existing.map((source) => source.url).toSet();
      final additions = await phoneNativePrepareSources(
        arrivals.where((source) => seen.add(source.url)).toList(),
      );
      if (session != phoneNativeSessionId ||
          requestCategory != phoneNativeCategory ||
          phoneNativeClosed?.isCompleted != false) {
        return const <Map>[];
      }
      final prepared = phoneNativeBlockedFiltered(
        index,
        phoneNativeAppendMirrorSources(index, additions),
      );
      if (phoneNativeSourceId == stremioSourceId) stremioSources[index] = prepared;
      return [
        for (var i = 0; i < prepared.length; i++)
          phoneSourceMap(prepared[i], i),
      ];
    case 'switchCategory':
      {
        // Native Audio menu's Sub/Dub row. Same episode, same list, Dart's
        // normal resolution path — a failed resolve returns null and the
        // player keeps playing instead of jumping anywhere.
        final args = phoneNativeCallArgs(call);
        final cat = args?['category'] as String?;
        final index = (args?['index'] as num?)?.toInt() ?? -1;
        if (cat == null ||
            !phoneNativeAvailableCategories.contains(cat) ||
            index < 0 ||
            index >= phoneNativeEpisodes.length) {
          return null;
        }
        final previous = phoneNativeCategory;
        phoneNativeCategory = cat;
        final payload = await phoneNativeResolveEpisode(index);
        if (payload == null) {
          phoneNativeCategory = previous;
          return null;
        }
        payload['positionMs'] =
            (args?['positionMs'] as num?)?.toInt() ?? payload['positionMs'];
        return payload;
      }
    case 'setAutoplayNext':
      {
        final value = phoneNativeCallArgs(call)?['value'] as bool?;
        if (value == null) return null;
        await sl<PlaybackPrefs>().setAutoplayNext(value);
        return null;
      }
    case 'setAmbientPlayer':
      {
        final value = phoneNativeCallArgs(call)?['value'] as bool?;
        if (value == null) return null;
        await sl<PlaybackPrefs>().setAmbientPlayer(value);
        return null;
      }
    case 'saveControlLayout':
      {
        final layout = phoneControlLayoutForSave(
          phoneNativeCallArgs(call),
          sessionId: phoneNativeSessionId,
          playerOpen: phoneNativeClosed?.isCompleted == false,
        );
        if (layout == null) return false;
        await sl<PlaybackPrefs>().setPlayerBar(
          layout.top,
          layout.left,
          layout.right,
        );
        return true;
      }
    case 'discordPresence':
      final args = phoneNativeCallArgs(call);
      phoneNativeSyncSimkl(args);
      phoneNativePushDiscordPresence(args);
      phoneNativePushLocalLiveActivity(args);
      return null;
    case 'preheatNext':
      phoneNativePrefetchNext((phoneNativeCallArgs(call)?['index'] as num?)?.toInt() ?? -1);
      return null;
    case 'saveProgress':
      final args = phoneNativeCallArgs(call);
      await phoneNativeSaveProgress(args, flush: args?['periodic'] != true);
      phoneNativePreheatNearEnd(args);
      return null;
    case 'playerClosed':
      final closingArgs = phoneNativeCallArgs(call);
      final closingGeneration = phoneNativeSessionId;
      final closingSession = closingArgs?['sessionId'];
      if (closingSession != null && closingSession != phoneNativeSessionId) return null;
      final restoreForFallback =
          closingArgs?['engineFallback'] == true &&
          pendingEngineFailure != null &&
          restoreDockRoute != null;
      phoneNativeHideDock(phoneNativeSessionId, restoreRoute: restoreForFallback);
      if (restoreForFallback) await WidgetsBinding.instance.endOfFrame;
      if (closingGeneration != phoneNativeSessionId) return null;
      phoneNativeOnDocked = null;
      phoneNativeOnMinimizing = null;
      if (closingSession == phoneNativeSessionId) {
        phoneNativeSyncSimkl({
          ...?closingArgs,
          'index': closingArgs?['episodeIndex'],
          'actualPlaying': false,
          'completed': true,
        });
        simklPlayback?.stop();
      }
      if (!phoneNativePeek &&
          phoneNativeClosed?.isCompleted == false &&
          sl.isRegistered<DiscordRpc>()) {
        sl<DiscordRpc>().clear(delay: DiscordRpc.playerExitClearDelay);
      }
      if (!phoneNativePeek && sl.isRegistered<LocalLiveActivity>()) {
        sl<LocalLiveActivity>().onPlaybackChanged(null);
      }
      final args = closingArgs;
      await phoneNativeSaveProgress(args, flush: true);
      if (closingGeneration != phoneNativeSessionId) return null;
      final failure = pendingEngineFailure;
      if (args?['sessionId'] == phoneNativeSessionId &&
          args?['engineFallback'] == true &&
          failure != null &&
          args?['episodeIndex'] == failure.index &&
          args?['url'] == failure.source.url) {
        phoneNativeOnEngineFallback?.call(failure);
      }
      pendingEngineFailure = null;
      engineSources.clear();
      phoneNativeOnEngineFallback = null;
      phoneNativeEngineFallback = null;
      if (phoneNativeClosed?.isCompleted == false) phoneNativeClosed!.complete(args);
      phoneNativeClosed = null;
      phoneNativeStarted.value = false;
      phoneNativeInFront.value = false;
      prefetchedEpisodes.clear();
      downloadChoice = null;
      downloadToken++;
      return null;
  }
  return null;
}
void phoneNativeSyncSimkl(Map<String, dynamic>? args) {
  if (phoneNativePeek ||
      phoneNativeClosed?.isCompleted != false ||
      args?['sessionId'] != phoneNativeSessionId ||
      !sl.isRegistered<TrackerHub>()) {
    return;
  }
  final index = (args?['index'] as num?)?.toInt() ?? -1;
  if (index < 0 || index >= phoneNativeEpisodes.length) return;
  if (index != simklIndex) {
    simklPlayback?.stop();
    simklPlayback = null;
    simklIndex = index;
  }
  final ep = phoneNativeEpisodes[index];
  final n = ep.number;
  simklPlayback ??= sl<TrackerHub>().simklPlayback(
    malId: phoneNativeMalId,
    tmdbId: phoneNativeTmdbId,
    tmdbIsTv: phoneNativeTmdbIsTv,
    imdbId: phoneNativeImdbId,
    episode: n != null && n.isFinite && n > 0 && n == n.truncateToDouble()
        ? n.toInt()
        : null,
    season: ep.season,
    seasonEpisode: seasonEpisodeOf(phoneNativeEpisodes, ep),
  );
  simklPlayback?.update(
    positionMs: (args?['positionMs'] as num?)?.toInt() ?? 0,
    durationMs: (args?['durationMs'] as num?)?.toInt() ?? 0,
    playing: args?['actualPlaying'] == true,
    completed: args?['completed'] == true,
  );
}
