// God-file ronde 4: anggota statis diekstrak jadi top-level di
// library terpisah, tanpa perubahan perilaku.
import 'dart:async';
import 'package:floating/floating.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/di/injector.dart';
import '../../core/stremio/stremio_manager.dart';
import '../../core/stremio/stremio_ref.dart';
import '../../core/stremio/stremio_subtitles.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/title_prefs.dart';
import '../../core/playback/parental_guide_service.dart';
import '../../core/playback/skip_service.dart';
import '../../core/ui/global_messenger.dart';
import 'in_app_mini_player.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'phone_playback_args.dart';
import 'phone_native_state.dart';
import 'phone_native_play.dart';
import 'phone_native_call_cases.dart';
import 'phone_native_resolve.dart';

Future<dynamic> phoneNativeOnNativeCall(MethodCall call) async {
  switch (call.method) {
    case 'minimizeStart':
      return phoneNativeCallCases0(call);
    case 'minimizeCancel':
      return phoneNativeCallCases0(call);
    case 'playerDocked':
      return phoneNativeCallCases0(call);
    case 'dockPlayingChanged':
      return phoneNativeCallCases0(call);
    case 'playerPip':
      return phoneNativeCallCases0(call);
    case 'playerUndocked':
      return phoneNativeCallCases0(call);
    case 'rememberStremioLink':
      return phoneNativeCallCases0(call);
    case 'addonSubtitles':
      return phoneNativeCallCases0(call);
    case 'openSubtitleStyle':
      return phoneNativeCallCases0(call);
    case 'shiftSubtitle':
      return phoneNativeCallCases0(call);
    case 'openTranslateSubtitles':
      return phoneNativeCallCases0(call);
    case 'openOnlineSubtitles':
      return phoneNativeCallCases0(call);
    case 'openSubtitleLanguage':
      return phoneNativeCallCases0(call);
    case 'closeSubtitleStyle':
      return phoneNativeCallCases0(call);
    case 'setVideoDecoder':
      return phoneNativeCallCases0(call);
    case 'rememberSubtitle':
      return phoneNativeCallCases0(call);
    case 'skipsFor':
      return phoneNativeCallCases0(call);
    case 'parentalGuideFor':
      return phoneNativeCallCases0(call);
    case 'resolveEpisode':
      return phoneNativeCallCases0(call);
    case 'playbackStarted':
      return phoneNativeCallCases1(call);
    case 'watchDownloadOptions':
      return phoneNativeCallCases1(call);
    case 'watchDownloadChoose':
      return phoneNativeCallCases1(call);
    case 'watchDownloadAction':
      return phoneNativeCallCases1(call);
    case 'watchEpisodeState':
      return phoneNativeCallCases1(call);
    case 'setWatchEpisodeWatched':
      return phoneNativeCallCases1(call);
    case 'watchEpisodeMirrors':
      return phoneNativeCallCases1(call);
    case 'tryOtherPlayer':
      return phoneNativeCallCases2(call);
    case 'sourcesFor':
      return phoneNativeCallCases2(call);
    case 'switchCategory':
      return phoneNativeCallCases2(call);
    case 'setAutoplayNext':
      return phoneNativeCallCases2(call);
    case 'setAmbientPlayer':
      return phoneNativeCallCases2(call);
    case 'saveControlLayout':
      return phoneNativeCallCases2(call);
    case 'discordPresence':
      return phoneNativeCallCases2(call);
    case 'preheatNext':
      return phoneNativeCallCases2(call);
    case 'saveProgress':
      return phoneNativeCallCases2(call);
    case 'playerClosed':
      return phoneNativeCallCases2(call);
  }
  return null;
}
Future<dynamic> phoneNativeCallCases0(MethodCall call) async {
  switch (call.method) {
    case 'minimizeStart':
    case 'minimizeCancel':
      if (phoneNativeCallArgs(call)?['sessionId'] == phoneNativeSessionId) {
        phoneNativeOnMinimizing?.call(call.method == 'minimizeStart');
      }
      return null;
    case 'playerDocked':
      phoneNativeInFront.value = false;
      final args = phoneNativeCallArgs(call);
      if (args?['sessionId'] != phoneNativeSessionId || phoneNativeClosed?.isCompleted != false) {
        return null;
      }
      final context = rootNavigatorKey.currentContext;
      if (context == null) return null;
      final labels = context.l10n;
      final session = phoneNativeSessionId;
      final playing = args?['playing'] == true;
      dockedSession = session;
      final frame = dockFrame = Completer<void>();
      final handoff = phoneNativeOnDocked?.call();
      restoreDockRoute = handoff?.restore;
      dockedPlayer.value = InAppMiniPlayer(
        key: ValueKey(session),
        retainedRoute: handoff?.content,
        entranceReady: frame.future,
        entranceAnimated: args?['morphed'] != true,
        video: AndroidView(
          viewType: 'zangetsu/phone_player_dock',
          creationParams: session,
          creationParamsCodec: const StandardMessageCodec(),
        ),
        playing: playing,
        playingChanges: dockPlaying.stream,
        systemPipChanges: Floating().pipStatusStream.map(
          (status) => status == PiPStatus.enabled,
        ),
        playPauseLabel: playing ? labels.pause : labels.play,
        playLabel: labels.play,
        pauseLabel: labels.pause,
        closeLabel: labels.close,
        restoreLabel: labels.openingLayoutFullscreen,
        onTogglePlayback: () =>
            unawaited(phoneNativeDockCommand('toggleDockPlayback', session)),
        onClose: () => unawaited(phoneNativeCloseDockedPlayback()),
        onRestore: () => unawaited(phoneNativeDockCommand('restoreDock', session)),
      );
      if (args?['morphed'] == true) {
        // The native card stays up until this mini player is really on
        // screen, so there is no gap where nothing shows.
        unawaited(
          frame.future
              .timeout(const Duration(milliseconds: 450), onTimeout: () {})
              .then((_) async {
                // The mini player's video surface stays black for a few
                // frames after it reports ready; let it fill in first.
                await Future<void>.delayed(const Duration(milliseconds: 300));
                await WidgetsBinding.instance.endOfFrame;
                if (dockedSession == session) {
                  await phoneNativeCh.invokeMethod('dockShown', {'sessionId': session});
                }
              }),
        );
      }
      return null;
    case 'dockPlayingChanged':
      final args = phoneNativeCallArgs(call);
      if (dockedSession != null && args?['sessionId'] == dockedSession) {
        dockPlaying.add(args?['playing'] == true);
      }
      return null;
    case 'playerPip':
      final args = phoneNativeCallArgs(call);
      if (args?['sessionId'] == phoneNativeSessionId && dockedSession != phoneNativeSessionId) {
        // In a PiP window the app behind is on screen and must animate.
        phoneNativeInFront.value = args?['inPip'] != true;
      }
      return null;
    case 'playerUndocked':
      final session = (phoneNativeCallArgs(call)?['sessionId'] as num?)?.toInt();
      if (session != null) phoneNativeHideDock(session, restoreRoute: true);
      phoneNativeInFront.value = true;
      return null;
    case 'rememberStremioLink':
    case 'addonSubtitles':
      final args = phoneNativeCallArgs(call);
      final index = (args?['index'] as num?)?.toInt() ?? -1;
      if (phoneNativeSourceId != stremioSourceId ||
          phoneNativeClosed?.isCompleted != false ||
          args?['sessionId'] != phoneNativeSessionId ||
          index < 0 ||
          index >= phoneNativeEpisodes.length) {
        return null;
      }
      final url = args?['url'] as String?;
      VideoSource? selected;
      for (final source in stremioSources[index] ?? const <VideoSource>[]) {
        if (source.url == url) {
          selected = source;
          break;
        }
      }
      if (selected == null) return null;
      if (call.method == 'rememberStremioLink') {
        if (!phoneNativePeek &&
            !IncognitoMode.on &&
            sl.isRegistered<TitlePrefsStore>()) {
          final store = sl<TitlePrefsStore>();
          await store.rememberStremioLink(EpisodeUrl(phoneNativeEpisodes[index].url), selected);
          final show = phoneNativeShowUrl;
          if (show != null && show.isNotEmpty) {
            await store.rememberStremioBingeGroup(show, selected.bingeGroup);
          }
        }
        return null;
      }
      if (!sl.isRegistered<StremioManager>() ||
          !StremioRef.isRef(phoneNativeEpisodes[index].url)) {
        return null;
      }
      final session = phoneNativeSessionId;
      final enriched = await stremioSourceWithSubtitles(
        sl<StremioManager>(),
        StremioRef.parse(phoneNativeEpisodes[index].url),
        selected,
      );
      if (session != phoneNativeSessionId || phoneNativeClosed?.isCompleted != false) return null;
      return phoneSubtitlePayload(enriched);
    case 'openSubtitleStyle':
      final args = phoneNativeCallArgs(call);
      if (phoneNativeClosed?.isCompleted != false || args?['sessionId'] != phoneNativeSessionId) {
        return null;
      }
      await phoneNativeShowSubtitleStyle(phoneNativeSessionId);
      return null;
    case 'shiftSubtitle':
      final shiftArgs = phoneNativeCallArgs(call);
      final shiftUrl = shiftArgs?['url'] as String?;
      final deltaMs = (shiftArgs?['deltaMs'] as num?)?.toInt();
      if (phoneNativeClosed?.isCompleted != false ||
          shiftArgs?['sessionId'] != phoneNativeSessionId ||
          shiftUrl == null ||
          deltaMs == null) {
        return null;
      }
      return phoneNativeShiftedSubtitle(WebUrl(shiftUrl), deltaMs);
    case 'openTranslateSubtitles':
      final translateArgs = phoneNativeCallArgs(call);
      final subtitleUrl = translateArgs?['url'] as String?;
      if (phoneNativeClosed?.isCompleted != false ||
          translateArgs?['sessionId'] != phoneNativeSessionId ||
          subtitleUrl == null ||
          subtitleUrl.isEmpty) {
        return null;
      }
      await phoneNativeTranslateSubtitle(phoneNativeSessionId, WebUrl(subtitleUrl));
      return null;
    case 'openOnlineSubtitles':
      final onlineArgs = phoneNativeCallArgs(call);
      if (phoneNativeClosed?.isCompleted != false ||
          onlineArgs?['sessionId'] != phoneNativeSessionId) {
        return null;
      }
      await phoneNativeSearchSubtitlesOnline(phoneNativeSessionId);
      return null;
    case 'openSubtitleLanguage':
      final args = phoneNativeCallArgs(call);
      if (phoneNativeClosed?.isCompleted != false || args?['sessionId'] != phoneNativeSessionId) {
        return null;
      }
      await phoneNativePickSubtitleLanguage(phoneNativeSessionId);
      return null;
    case 'closeSubtitleStyle':
      final route = subtitleStyleRoute;
      if (phoneNativeCallArgs(call)?['sessionId'] == phoneNativeSessionId &&
          route?.isActive == true) {
        route?.navigator?.removeRoute(route);
      }
      return null;
    case 'setVideoDecoder':
      final args = phoneNativeCallArgs(call);
      final mode = args?['mode'];
      if (phoneNativeClosed?.isCompleted == false &&
          args?['sessionId'] == phoneNativeSessionId &&
          mode is String &&
          const {'copy', 'direct', 'sw', 'auto'}.contains(mode)) {
        await sl<PlaybackPrefs>().setVideoDecoder(mode);
      }
      return null;
    case 'rememberSubtitle':
      final args = phoneNativeCallArgs(call);
      if (phoneNativeClosed?.isCompleted != false ||
          args?['sessionId'] != phoneNativeSessionId ||
          phoneNativePeek ||
          IncognitoMode.on) {
        return null;
      }
      final choice = args?['choice'] as String?;
      final show = phoneNativeShowUrl;
      if (choice == null ||
          choice.isEmpty ||
          show == null ||
          show.isEmpty ||
          !sl.isRegistered<TitlePrefsStore>()) {
        return null;
      }
      await sl<TitlePrefsStore>().setSubtitleChoice(phoneNativeSourceId, show, choice);
      return null;
    case 'skipsFor':
      final args = phoneNativeCallArgs(call);
      final index = (args?['index'] as num?)?.toInt() ?? -1;
      final durationMs = (args?['durationMs'] as num?)?.toInt() ?? 0;
      if (phoneNativeClosed?.isCompleted != false ||
          args?['sessionId'] != phoneNativeSessionId ||
          index < 0 ||
          index >= phoneNativeEpisodes.length ||
          durationMs <= 0) {
        return null;
      }
      final prefs = sl<PlaybackPrefs>();
      if (!prefs.skipIntro &&
          !prefs.autoSkipOp &&
          !prefs.autoSkipRecap &&
          !prefs.autoSkipEd) {
        return null;
      }
      final ep = phoneNativeEpisodes[index];
      final duration = Duration(milliseconds: durationMs);
      final service = sl<SkipService>();
      final useIntroDb =
          phoneNativeScrobbleTitle == null &&
          phoneNativeMalId == null &&
          (phoneNativeImdbId != null || phoneNativeTmdbId != null);
      final List<SkipInterval> skips;
      if (useIntroDb) {
        skips = await service.introDbTimes(
          imdbId: phoneNativeImdbId,
          tmdbId: phoneNativeTmdbId,
          isTv: !phoneNativeIsMovie,
          season: ep.season,
          episode: ep.number,
          duration: duration,
        );
      } else {
        if (phoneNativeScrobbleTitle == null && phoneNativeMalId == null) return null;
        final title = phoneNativeScrobbleTitle ?? phoneNativeShowTitle;
        final number = ep.number?.toInt();
        if (title.isEmpty || number == null) return null;
        skips = await service.skipTimes(
          title: title,
          episode: number,
          duration: duration,
        );
      }
      return {
        'manual': prefs.skipIntro,
        'segments': [
          for (final skip in skips)
            {
              'start': skip.start.inMilliseconds,
              'end': skip.end.inMilliseconds,
              'type': skip.type,
              'auto': isRecapSkip(skip.type)
                  ? prefs.autoSkipRecap
                  : isEndingSkip(skip.type)
                  ? prefs.autoSkipEd
                  : prefs.autoSkipOp,
            },
        ],
      };
    case 'parentalGuideFor':
      final gArgs = phoneNativeCallArgs(call);
      final gIndex = (gArgs?['index'] as num?)?.toInt() ?? -1;
      if (phoneNativeClosed?.isCompleted != false ||
          gArgs?['sessionId'] != phoneNativeSessionId ||
          gIndex < 0 ||
          gIndex >= phoneNativeEpisodes.length ||
          !sl<PlaybackPrefs>().parentalGuide) {
        return null;
      }
      // Anime has no IMDb entry; skip the lookup rather than guess.
      if (phoneNativeMalId != null || phoneNativeScrobbleTitle != null) return null;
      final warnings = await sl<ParentalGuideService>().warnings(
        imdbId: phoneNativeImdbId,
        tmdbId: phoneNativeTmdbId,
        isTv: !phoneNativeIsMovie,
      );
      return [for (final w in warnings) w.toJson()];
    case 'resolveEpisode':
      final rArgs = phoneNativeCallArgs(call);
      final index = (rArgs?['index'] as num?)?.toInt() ?? -1;
      if (index < 0 || index >= phoneNativeEpisodes.length) return null;
      return phoneNativeResolveEpisode(index);
  }
  return null;
}
