// God-file ronde 4: bagian dari PlayerScreenState yang diekstrak jadi library
// terpisah (extension), tanpa perubahan perilaku.
import 'dart:async';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_volume_controller/flutter_volume_controller.dart';
import 'package:screen_brightness/screen_brightness.dart';
import '../../core/power/wakelock_coordinator.dart';
import '../../core/di/injector.dart';
import '../../core/repository/source_repository.dart';
import '../../core/zmode/playback_resolver.dart';
import '../../core/tracker/tracker_hub.dart';
import '../../core/playback/external_player.dart';
import 'in_app_mini_player.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/torrent/torrent_util.dart';
import '../../core/models/episode.dart';
import '../../core/models/video_source.dart';
import '../../core/stremio/stremio_stream_mapping.dart';
import '../../core/playback/parental_guide_service.dart';
import '../../core/playback/source_selection.dart';
import '../../core/ui/data_saver_prefs.dart';
import '../../core/ui/app_dialog.dart';
import '../../core/cast/cast_controller.dart';
import '../watch_together/watch_together_controller.dart';
import '../../core/app_mode.dart';
import '../companion/tv_remote_settings.dart';
import 'player_controller.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'player_screen.dart';
import 'danmaku_import_picker.dart';

extension PlayerScreenStateSession on PlayerScreenState {
  Future<void> launchExternalThenPop() async {
    try {
      var eps = widget.episodes;
      if (eps.isEmpty && widget.episodesResolver != null) {
        eps = await widget.episodesResolver!();
      }
      if (eps.isEmpty) throw StateError('no episodes');
      var idx = widget.startIndex;
      if (widget.resumeEpisodeId != null) {
        var i = eps.indexWhere((e) => e.id == EntityId.fromNullable(widget.resumeEpisodeId));
        if (i < 0 && widget.resumeEpisodeNumber != null) {
          i = eps.indexWhere((e) => e.number == widget.resumeEpisodeNumber);
        }
        if (i >= 0) idx = i;
      }
      final ep = eps[idx.clamp(0, eps.length - 1)];
      final sources =
          stremioSeedSources(widget.sourceId, widget.initialSource) ??
          await widget.resolveSources(EpisodeUrl(ep.url));
      final prefer = widget.category == 'dub' ? AudioKind.dub : AudioKind.sub;
      final src = pickDefault(
        sources,
        prefer: prefer,
        preferQuality: DataSaverPrefs.effectiveQuality(null),
      );
      if (src == null) throw StateError('no source');
      // A torrent can't be handed to an external player as a magnet — stream it
      // through our engine via the in-app player instead.
      if (isTorrentUrl(src.url)) {
        initInApp();
        if (mounted) setState(() {});
        return;
      }
      // Header-gated source + a player that can't forward headers. Two cases:
      //  • DASH (.mpd): our proxy only rewrites HLS and external players can't do
      //    header-gated DASH → play in the built-in player (mpv handles it).
      //  • otherwise (remote HLS, or an extractor's own localhost proxy): hand
      //    the player our localhost proxy URL (no headers — the proxy injects
      //    them upstream).
      // Extractor-local URLs used to be passed through untouched, on the
      // assumption they were already header-injected. They aren't: those proxies
      // forward whatever UA called them, so mpv (source UA) played fine while VLC
      // (VLC/3.0.23) drew a 403 off Cloudflare and the extractor answered 500.
      // Fetching through our proxy puts the source UA back on the wire.
      // MX/Just Player (header-forwarding) and non-header-gated sources never
      // reach this branch — the unchanged direct hand-off below covers them.
      final extPkg = psChosenPlayer;
      var playUrl = src.url;
      var launchHeaders = src.headers ?? const <String, String>{};
      if (headerGatedButPlayerCant(src.headers, extPkg)) {
        if (isDashUrl(src.url)) {
          initInApp(); // DASH → built-in (external can't do header-gated DASH)
          if (mounted) {
            setState(() {});
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(context.l10n.usingTheBuiltInPlayerForThisSource),
              ),
            );
          }
          return;
        }
        final local = await ExternalPlayer().proxyStreamUrl(
          src.url,
          src.headers!,
        );
        if (!mounted) return;
        if (local == null) {
          initInApp(); // proxy unavailable → built-in (never a black screen)
          setState(() {});
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                context.l10n.thisSourceNeedsSpecialHeadersUsingBuiltIn,
              ),
            ),
          );
          return;
        }
        // Play the proxied URL; headers are injected upstream, so none are
        // needed on the intent (VLC/SPlayer ignore them anyway).
        playUrl = WebUrl(local);
        launchHeaders = const <String, String>{};
      }
      // External players give no progress callback and the in-app scrobbler
      // never runs for them — so scrobble the episode at hand-off (the only
      // reliable signal). Anime-gated + de-duped inside the service.
      final epNum = ep.number;
      if (epNum != null && epNum > 0 && epNum == epNum.truncateToDouble()) {
        sl<TrackerHub>().scrobble(
          malId: widget.malId,
          title: widget.scrobbleTitle,
          tmdbId: widget.tmdbId,
          tmdbIsTv: widget.tmdbIsTv,
          imdbId: widget.imdbId,
          episode: epNum.toInt(),
          season: ep.season,
          seasonEpisode: seasonEpisodeOf(widget.episodes, ep),
        );
      }
      final subs = src.subtitles
          .map(
            (s) => {
              'url': s.url,
              'name': s.label ?? s.lang,
              'default': s.isDefault.toString(),
            },
          )
          .toList();
      final title = [
        widget.showTitle,
        ep.title,
      ].whereType<String>().where((s) => s.isNotEmpty).join(' • ');
      final res = await ExternalPlayer().launch(
        url: playUrl,
        package: psChosenPlayer,
        title: title.isEmpty ? null : title,
        headers: launchHeaders,
        subtitles: subs,
        positionMs: 0,
      );
      if (!mounted) return;
      // If the player LAUNCHED, trust it — it took the stream. Many players
      // (VLC especially) open the video in their own task and return to us
      // immediately with no progress report, so `played` is NOT a reliable
      // failure signal; using it made the app spuriously fall back to the
      // built-in player (double playback) even while the external player was
      // playing fine. Only a genuine launch failure (not installed / no
      // activity) falls back to the built-in player.
      if (res.launched) {
        leavePlayer();
      } else {
        initInApp(); // not installed / no activity → built-in
        setState(() {});
      }
    } catch (_) {
      if (mounted) {
        initInApp();
        setState(() {});
      }
    }
  }
  Future<void> maybeShowGuide() async {
    final index = psC.state.currentIndex;
    if (guideForIndex == index) return;
    guideForIndex = index;
    // Anime has no IMDb entry; skip the lookup rather than guess.
    if (widget.malId != null ||
        widget.scrobbleTitle != null ||
        !sl<PlaybackPrefs>().parentalGuide) {
      return;
    }
    final found = await sl<ParentalGuideService>().warnings(
      imdbId: widget.imdbId,
      tmdbId: widget.tmdbId,
      isTv: !widget.isMovie,
    );
    if (!mounted || found.isEmpty || index != psC.state.currentIndex) return;
    setState(() {
      guide = found;
      guideKey++;
    });
  }
  Future<void> handoffToNativeDrm(VideoSource drm) async {
    if (drmHandedOff) {
      return; // _open can fire more than once (switch/failover)
    }
    drmHandedOff = true;
    await psC.player
        .pause(); // don't buffer the idle mpv player behind the DRM one
    if (!mounted) return;
    // push (NOT pushReplacement): keep this mpv screen alive underneath so its
    // dispose() — which resets phones to portrait — doesn't run mid-DRM-playback
    // and flip the DRM player out of landscape. It never opened media, so it's
    // inert. When the DRM screen closes, leave this screen too (back to Home/Detail).
    await Navigator.of(context).pushDrmPlayer<void>(DrmPlayerRouteArgs(sources: psC.state.sources, initial: drm, title: widget.showTitle, subtitle: episodeLabelOrNull()));
    leavePlayer();
  }
  String? episodeLabelOrNull() {
    final eps = psC.episodes;
    final i = psC.state.currentIndex;
    if (i < 0 || i >= eps.length) return null;
    final e = eps[i];
    return e.title.isNotEmpty ? e.title : null;
  }
  void startSession(List<Episode> eps, int startIndex) {
    psC = PlayerCubit(
      sourceId: widget.sourceId,
      episodes: eps,
      resume: widget.resume,
      resolveSources: widget.resolveSources,
      resolveDownloadedSources: widget.resolveDownloadedSources,
      localOnly: widget.localOnly,
      pollSources: widget.pollSources,
      dio: sl<Dio>(),
      history: widget.history,
      showTitle: widget.showTitle,
      cover: widget.cover,
      coverHeaders: widget.coverHeaders,
      showUrl: widget.showUrl,
      category: widget.category,
      malId: widget.malId,
      scrobbleTitle: widget.scrobbleTitle,
      tmdbId: widget.tmdbId,
      tmdbIsTv: widget.tmdbIsTv,
      imdbId: widget.imdbId,
      peek: widget.peek,
      availableCategories: widget.availableCategories,
      initialResume: widget.resumePosition,
      initialSource: widget.initialSource,
      onDrmSource: handoffToNativeDrm,
      onSourceFailure: canTryOtherPlayer ? onMpvSourceFailure : null,
      engineFallback: canTryOtherPlayer ? psEngineFallback : null,
      forceInitialResume: widget.engineRecovery,
    )..init(startIndex);

    // Bind the wake-lock to playback now that the player exists: on while
    // playing/buffering, released on pause. Set up here (not initInApp) because
    // psC isn't built until this point.
    playingSub = psC.player.stream.playing.listen((_) => syncWakelock());
    guideSub = psC.player.stream.width.listen((w) {
      if ((w ?? 0) > 0) maybeShowGuide();
    });
    bufferingSub = psC.player.stream.buffering.listen((_) => syncWakelock());
    syncWakelock();

    psRoom.attachPlayer(
      localPosition: () => psC.player.state.position,
      onApplyRemote: (playing, pos, rate) =>
          psC.applyRemote(playing: playing, position: pos, rate: rate),
      onEpisodeChange: (r) {
        // Follow the host to their episode within the show we already loaded.
        // Position is then re-synced by the controller's applyRemote tick, so
        // we only need to switch episodes here. Cross-show following is out of
        // scope for v1 — if no episode matches the room state, do nothing.
        var i = psC.episodes.indexWhere((e) => e.id == EntityId(r.episodeId));
        if (i < 0 && r.episodeNumber != null) {
          i = psC.episodes.indexWhere((e) => e.number == r.episodeNumber);
        }
        if (i >= 0 && i != psC.state.currentIndex) {
          psC.openEpisode(i, fromRoom: true);
        }
      },
      content: {
        'sourceId': psC.sourceId,
        'sourceLabel': widget.showTitle ?? '',
        'showUrl': widget.showUrl ?? '',
        'showTitle': widget.showTitle ?? '',
        'cover': widget.cover ?? '',
        'episodeId': psC.currentEpisode.id,
        'episodeNumber': psC.currentEpisode.number,
        'episodeUrl': psC.currentEpisode.url,
        'category': widget.category ?? 'sub',
        'malId': widget.malId,
        'tmdbId': widget.tmdbId,
        'positionMs': psC.player.state.position.inMilliseconds,
      },
    );
    wireRoom(psRoom);
    if (widget.joinRoomCode != null) psRoom.join(widget.joinRoomCode!);

    // Drive the "Up next" card on episode completion (the controller no longer
    // auto-advances; we show a 5s countdown card instead).
    completedSub = psC.player.stream.completed.listen((done) {
      if (done) onEpisodeComplete();
    });
    pillPosSub = psC.player.stream.position.listen(syncNextUpPill);
    if (mounted) setState(() => ready = true);
    if (psPresentation == PlayerPresentation.watchPage) {
      startAmbientSampler();
    }
    scheduleHide();
  }
  void wireRoom(WatchTogetherController room) {
    if (!WatchTogetherController.isEnabled) return;
    roomListener = () {
      psC.roomRole = room.role;
      if (mounted) setState(() {});
    };
    room.addListener(roomListener);
    attached = true;
    psC.onLocalPlayback = (event, pos) {
      switch (event) {
        case 'play':
          room.broadcastPlay(pos);
          break;
        case 'pause':
          room.broadcastPause(pos);
          break;
        case 'seek':
          room.broadcastSeek(pos);
          break;
        case 'episode':
          final ep = psC.currentEpisode;
          room.broadcastEpisode(
            episodeId: EpisodeId(ep.id),
            number: ep.number,
            episodeUrl: EpisodeUrl(ep.url),
          );
          break;
      }
    };
  }
  Future<void> resolveThenStart() async {
    try {
      final eps = await widget.episodesResolver!();
      if (!mounted) return;
      if (eps.isEmpty) {
        failJoinOrPop();
        return;
      }
      var idx = 0;
      if (widget.resumeEpisodeId != null) {
        var i = eps.indexWhere((e) => e.id == EntityId.fromNullable(widget.resumeEpisodeId));
        if (i < 0 && widget.resumeEpisodeNumber != null) {
          i = eps.indexWhere((e) => e.number == widget.resumeEpisodeNumber);
        }
        if (i >= 0) idx = i;
      }
      startSession(eps, idx);
    } catch (_) {
      if (mounted) failJoinOrPop();
    }
  }
  /// When a Watch Together join can't resolve the room's source on this device
  /// (e.g. it's a CloudStream plugin the joiner hasn't installed), show a clear
  /// message rather than silently bouncing back. A normal launch keeps the pop.
  ///
  /// Two distinct cases:
  ///  - Source NOT installed → guide the user to install it.
  ///  - Source IS installed but episode resolution returned empty/failed →
  ///    transient failure message (provider-side issue, not a missing source).
  void failJoinOrPop() {
    if (widget.joinRoomCode != null) {
      final sourceInstalled = sl<SourceRepository>().hasSource(widget.sourceId);
      setState(
        () => psLoadError = sourceInstalled
            ? "Couldn't load this show right now.\n\n"
                  "The source is available on your device, but the episode list "
                  'came back empty. Tap Back and try again.'
            : "Couldn't open this room's video source on your device.\n\n"
                  "The host is watching on a source you don't have installed. Add it "
                  'from Settings → Add CloudStream repository, or ask the host to use a '
                  'built-in source.',
      );
    } else {
      leavePlayer();
    }
  }
  // Imperative "leave the player now". Uses pop() (not maybePop) so it slips
  // past the close-confirmation PopScope — for programmatic exits (external /
  // DRM handoff, load failure) and once the user has confirmed a close.
  void leavePlayer() {
    if (!mounted) return;
    if (docked) {
      dockedPlayer.value = null;
      return;
    }
    final nav = Navigator.of(context);
    if (nav.canPop()) nav.pop();
  }
  // A user-initiated close (back button, system back, cast-panel back). Applies
  // the Settings → Playback → Close confirmation choice: 'direct' never reaches
  // here (PopScope lets it pop straight through); 'confirm' asks first;
  // 'double_back' (default) needs a second back within 2s.
  Future<void> handleCloseRequest() async {
    // Nothing playing yet — the "Finding…" spinner has no close to confirm.
    // Leaving must be instant, not gated behind double-back/confirm.
    if (psC.state.loadingSources) {
      leavePlayer();
      return;
    }
    switch (sl<PlaybackPrefs>().closeConfirmation) {
      case 'confirm':
        final ok = await AppDialog.confirm(
          context,
          title: context.l10n.closeVideo,
          message: context.l10n.areYouSureYouWantToCloseTheVideo,
          confirmLabel: context.l10n.close,
        );
        if (ok == true) leavePlayer();
      case 'direct':
        leavePlayer();
      default: // 'double_back'
        final now = DateTime.now();
        if (lastBackPress != null &&
            now.difference(lastBackPress!) < const Duration(seconds: 2)) {
          leavePlayer();
          return;
        }
        lastBackPress = now;
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(
              content: Text(context.l10n.pressBackAgainToExit),
              duration: Duration(seconds: 2),
              behavior: SnackBarBehavior.floating,
            ),
          );
    }
  }
  void disposeBody() {
    // Impor danmaku lokal hanya hidup selama sesi player episode
    // ini: meninggalkan player membuangnya (tidak dipersist).
    if (ready) {
      final index = psC.state.currentIndex;
      if (index >= 0 && index < psC.episodes.length) {
        DanmakuImportSession.shared.clearIfEpisode(
          danmakuEpisodeKey(
            sourceId: widget.sourceId,
            showUrl: widget.showUrl,
            episodeId: psC.episodes[index].id,
          ),
        );
      }
    }
    fullscreenRotationPull.dispose();
    psMinimizeRequests.dispose();
    orientationTurns?.cancel();
    if (remoteHook != null) TvRemotePlayers.unregister(remoteHook!);
    ErrorReporting.info(
      '[player-route] dispose ready=$ready '
      'loading=${ready ? psC.state.loadingSources : 'uninitialized'} '
      'active=${ready ? psC.state.active?.label ?? psC.state.active?.url : 'none'} '
      'deadEnd=$handlingDeadEnd',
    );
    // Leaving before a source answered: stop the sweep instead of letting it
    // ask the rest of the list. Those calls run on the UI isolate, so they
    // went on blocking a screen that no longer exists — see
    // [PlaybackResolver.abortSweeps]. A no-op when nothing is sweeping, which
    // is every normal exit.
    if (sl.isRegistered<PlaybackResolver>()) {
      sl<PlaybackResolver>().abortSweeps();
    }
    hideTimer?.cancel();
    showTimer?.cancel();
    seekLabelTimer?.cancel();
    seekDebounceTimer?.cancel();
    hudTimer?.cancel();
    upNextTimer?.cancel();
    pillTimer?.cancel();
    pillPosSub?.cancel();
    pillRemainingMs.dispose();
    megaFlashTimer?.cancel();
    sleepTimer?.cancel();
    completedSub?.cancel();
    playingSub?.cancel();
    guideSub?.cancel();
    stopAmbientSampler();
    ambientFrames.close();
    bufferingSub?.cancel();
    pipSub?.cancel();
    for (final s in pipStateSubs) {
      s.cancel();
    }
    pipStateSubs.clear();
    sl<CastController>().removeListener(onCastStateChanged);
    // Pure-Dart cast: no orphan session or LAN proxy after the player
    // closes (there is no surface outside the player to control it,
    // and a profile gate change would go unmonitored).
    final dartCast = dartCastPanel;
    dartCastPanel = null;
    if (dartCast != null) {
      unawaited(dartCast.disconnect().whenComplete(dartCast.dispose));
    }
    // Disarm auto-PiP so leaving the closed player can't trigger it, and drop
    // the handler so a stray window button can't reach a dead controller.
    if (pipSupported && Platform.isIOS) {
      iosPipPlaying?.cancel();
      PlayerScreenState.iosPipChannel.setMethodCallHandler(null);
      PlayerScreenState.iosPipChannel.invokeMethod<void>('stop').catchError((_) {});
    } else if (pipSupported) {
      PlayerScreenState.pipChannel.setMethodCallHandler(null);
      PlayerScreenState.pipChannel.invokeMethod('setAutoPip', false);
    }
    // Hand brightness back to the system when leaving the player.
    if (gesturesEnabled) {
      ScreenBrightness.instance.resetApplicationScreenBrightness().catchError(
        (_) {},
      );
      // Re-enable the OS volume bar for the rest of the app.
      FlutterVolumeController.updateShowSystemUI(true);
    }
    WakelockCoordinator.instance.release(wakelockOwner);
    final routeLease = routeTeardownLease;
    if (ready) {
      psC.close();
      unawaited(
        psC.nativeTeardown.whenComplete(() {
          routeLease?.release();
          engineTeardown?.complete();
        }),
      );
    } else {
      routeLease?.release();
      engineTeardown?.complete();
    }
    // Detach from the app-level party controller (nulls out player hooks and,
    // if this client is host, marks the room lobby). Does NOT leave the party —
    // closing the player keeps the party alive in the background.
    if (attached) {
      psRoom.removeListener(roomListener);
      psRoom.detachPlayer();
    }
    // On TV the app is always landscape — restoring portrait here (correct for
    // phones) would squish the 10-foot layout into a narrow strip after exiting
    // the player. So on TV we restore landscape; phones keep portrait as before.
    SystemChrome.setPreferredOrientations(
      sl<AppMode>().isTv
          ? const [
              DeviceOrientation.landscapeLeft,
              DeviceOrientation.landscapeRight,
            ]
          : const [DeviceOrientation.portraitUp],
    );
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }
  // ── Controls visibility ─────────────────────────────────────────────────

  void scheduleHide() {
    hideTimer?.cancel();
    hideTimer = Timer(const Duration(seconds: 4), () {
      // Don't hide while paused (no auto-hide when not playing).
      if (mounted && psC.player.state.playing) {
        setState(() => psControlsVisible = false);
      }
    });
  }
  void toggleControls() {
    setState(() => psControlsVisible = !psControlsVisible);
    if (psControlsVisible) scheduleHide();
  }
  /// Keep controls up and reset the auto-hide timer after any interaction.
  void bumpControls() {
    if (!psControlsVisible) setState(() => psControlsVisible = true);
    scheduleHide();
  }
  /// A tap landing on one of the three zones — sorts "toggle the controls" from
  /// "start a double-tap seek" without a recognizer stalling the arena.
  ///
  /// Hide and show are handled differently on purpose. Hiding runs on the spot:
  /// it's the direction you feel, and if the tap turns out to be a seek then
  /// hidden is where the bars wanted to be anyway. Showing waits out
  /// [PlayerScreenState.tapBurstWindow] first, because a reveal that the next tap has to take
  /// back is the blink you see mid-jump. The centre zone can't seek, so it
  /// skips the wait entirely and is instant both ways.
  void tapZone(int dir) {
    if (locked) {
      // Locked: a tap anywhere only shows/hides the unlock button. It
      // must never seek or toggle the full controls underneath.
      cancelPendingShow();
      toggleControls();
      return;
    }
    final now = DateTime.now();
    final last = lastZoneTapAt;
    final chained =
        last != null &&
        lastZoneTapSide == dir &&
        now.difference(last) < PlayerScreenState.tapBurstWindow;
    lastZoneTapAt = now;
    lastZoneTapSide = dir;
    zoneTapCount = chained ? zoneTapCount + 1 : 1;

    if (dir == 0) {
      cancelPendingShow();
      toggleControls();
      return;
    }
    // Second (or later) tap on the same side: a seek. Rapid taps keep stacking
    // (−10s, −20s…) YouTube-style via accumSeek.
    if (zoneTapCount >= 2) {
      cancelPendingShow();
      seekZone(dir);
      return;
    }
    if (psControlsVisible) {
      toggleControls();
    } else {
      showTimer?.cancel();
      showTimer = Timer(PlayerScreenState.tapBurstWindow, () {
        if (mounted) bumpControls();
      });
    }
  }
  void cancelPendingShow() {
    showTimer?.cancel();
    showTimer = null;
  }
}
