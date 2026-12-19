// God-file ronde 4: bagian dari PlayerScreenState yang diekstrak jadi library
// terpisah (extension), tanpa perubahan perilaku.
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_volume_controller/flutter_volume_controller.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../../core/di/injector.dart';
import 'phone_playback_launch.dart';
import 'in_app_mini_player.dart';
import 'player_engine_fallback.dart';
import '../../core/playback/playback_prefs.dart';
import 'player_lifecycle.dart';
import '../../core/stremio/stremio_stream_mapping.dart';
import '../../core/ui/episode_unavailable_dialog.dart';
import '../../core/cast/cast_controller.dart';
import '../../core/cast/cast_proxy.dart';
import '../../core/cast/presentation_session.dart';
import '../../core/app_mode.dart';
import '../companion/remote_session.dart';
import '../companion/tv_remote_settings.dart';
import 'player_controller.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'player_screen.dart';
import 'player_screen_remote.dart';

extension PlayerScreenStateStart on PlayerScreenState {
  /// Which player this screen should hand off to: the episode list's one-off
  /// pick when there is one, otherwise the standing Settings default.
  ///
  /// Resolved in a single place because three separate branches consult it —
  /// the initState hand-off, the header-gated proxy path, and the launch call.
  /// Reading prefs directly in each is how an override gets honoured by two of
  /// them and silently dropped by the third.
  String get psChosenPlayer => stremioPlayerPackage(
    widget.sourceId,
    widget.initialSource,
    widget.playerOverride ?? sl<PlaybackPrefs>().externalPlayerPackage,
  );
  bool get canTryOtherPlayer =>
      widget.onEngineChange != null &&
      Platform.isAndroid &&
      !sl<AppMode>().isTv &&
      sl<PlaybackPrefs>().autoPlayerFallback &&
      (psChosenPlayer.isEmpty || psChosenPlayer == PlaybackPrefs.androidPlayerId);
  Future<void> handleDeadEnd(String message) async {
    if (handlingDeadEnd || !mounted) return;
    handlingDeadEnd = true;
    ErrorReporting.info(
      '[player-route] dead-end dialog open loading=${psC.state.loadingSources} '
      'error=${message.split('\n').first}',
    );
    final again = await showPlaybackDeadEnd(context, message);
    if (!mounted) return;
    handlingDeadEnd = false;
    ErrorReporting.info(
      '[player-route] dead-end dialog closed retry=$again',
    );
    if (again) {
      psC.openEpisode(psC.state.currentIndex);
      return;
    }
    // maybePop, not pop: the player is not always the top route (a sheet may
    // still be closing), and popping the wrong one would take the whole screen
    // out from under them.
    await Navigator.of(context).maybePop();
  }
  /// Picks the phone player route, closes any docked player and starts
  /// playback here. Shared by initState and the remote 'Watch on this phone'.
  void startLocalPlayback() {
    // Routed through resolvePhonePlayerRoute (unit-tested): the external
    // branch matches any non-empty id, so the native choice must never fall
    // through into it — that pops straight back to Detail.
    switch (resolvePhonePlayerRoute(
      isAndroid: Platform.isAndroid,
      chosenPlayer: psChosenPlayer,
      initialSource: widget.initialSource,
    )) {
      case PhonePlayerRoute.exo:
        launchExoThenPop();
        return;
      case PhonePlayerRoute.external:
        launchExternalThenPop();
        return;
      case PhonePlayerRoute.inApp:
        break;
    }
    if (dockedPlayer.value == null) {
      initInApp();
    } else {
      unawaited(initAfterClosingDock());
    }
    if (Platform.isAndroid &&
        !sl<AppMode>().isTv &&
        followSensor &&
        orientationTurns == null) {
      orientationTurns = const EventChannel('hutatsu/player_orientation')
          .receiveBroadcastStream()
          .listen(
            (turn) {
              if (!mounted ||
                  isPortraitFullscreen ||
                  ModalRoute.of(context)?.isCurrent != true) {
                return;
              }
              followSensor = true;
              // The observer only reports a settled posture (dead zone between),
              // so hold it until the next turn; opening all four sides lets the
              // system flip on a small tilt. 2 = Configuration.ORIENTATION_LANDSCAPE.
              SystemChrome.setPreferredOrientations(
                turn == 2
                    ? const [
                        DeviceOrientation.landscapeLeft,
                        DeviceOrientation.landscapeRight,
                      ]
                    : const [DeviceOrientation.portraitUp],
              );
            },
            onError: (Object error) {
              ErrorReporting.info(
                '[player] Orientation sensor unavailable: $error',
              );
            },
          );
    }
  }
  bool get isPortraitFullscreen =>
      psPresentation == PlayerPresentation.fullscreen &&
      psPortraitMode &&
      !followSensor;
  bool get watchPageEnabled =>
      !sl<AppMode>().isTv && (!Platform.isAndroid || psChosenPlayer.isEmpty);
  void startAmbientSampler() {
    if (!ready ||
        !sl<PlaybackPrefs>().ambientPlayer ||
        (ambientTimer?.isActive ?? false)) {
      return;
    }
    ambientTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      sampleAmbientFrame();
    });
    sampleAmbientFrame();
  }
  void stopAmbientSampler() {
    ambientTimer?.cancel();
    ambientTimer = null;
  }
  Future<void> sampleAmbientFrame() async {
    if (!mounted ||
        !ready ||
        psPresentation != PlayerPresentation.watchPage ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    if (ambientEp != psC.state.currentIndex) {
      ambientEp = psC.state.currentIndex;
      ambientMisses = 0;
      ambientSkip = 0;
    }
    // Paused with a glow up: the frame is frozen, sampling it again only
    // burns battery for identical bytes.
    if (!psC.player.state.playing && ambientGlowReady) return;
    if (ambientSkip > 0) {
      ambientSkip--;
      return;
    }
    if (ambientMisses >= 3) {
      // No readable frame three times in a row — back off a minute and
      // try again instead of giving up for the whole episode.
      ambientMisses = 0;
      ambientSkip = 10;
      return;
    }
    final sw = Stopwatch()..start();
    try {
      final bytes = await psC.player.screenshot();
      sw.stop();
      if (!mounted) return;
      if (bytes == null || bytes.isEmpty) {
        ambientMisses++;
        ErrorReporting.info(
          '[watch-ambient] frame missed (${ambientMisses}x) — '
          'hw buffers often unreadable, stills carry the glow',
        );
        return;
      }
      if (sw.elapsedMilliseconds > 800) ambientSkip = 2;
      ambientMisses = 0;
      ambientGlowReady = true;
      if (!ambientFrames.isClosed) ambientFrames.add(bytes);
    } catch (e) {
      if (!mounted) return;
      ambientMisses++;
      ErrorReporting.info('[watch-ambient] frame error: $e');
    }
  }
  void applyPlayerSystemUi() {
    final watchPage =
        watchPageEnabled && psPresentation == PlayerPresentation.watchPage;
    SystemChrome.setEnabledSystemUIMode(
      watchPage ? SystemUiMode.edgeToEdge : SystemUiMode.immersiveSticky,
    );
    if (watchPage) {
      SystemChrome.setSystemUIOverlayStyle(
        const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
        ),
      );
    }
  }
  void psEnterFullscreen({bool fromRotation = false, bool portrait = false}) {
    stopAmbientSampler();
    if (!fromRotation) followSensor = false;
    lastOrientation = MediaQuery.orientationOf(context);
    setState(() {
      psDuration = psC.player.state.duration;
      psPortraitMode = portrait;
      psPresentation = PlayerPresentation.fullscreen;
    });
    applyPlayerSystemUi();
    // Fullscreen holds the saved orientation, or follows the sensor.
    unawaited(lockOrientation());
  }
  void enterWatchPage({bool fromRotation = false}) {
    if (!fromRotation) followSensor = false;
    startAmbientSampler();
    lastOrientation = MediaQuery.orientationOf(context);
    setState(() => psPresentation = PlayerPresentation.watchPage);
    psPortraitMode = true;
    applyPlayerSystemUi();
    unawaited(lockOrientation());
  }
  /// Opening layout and orientation for the in-app player, set up once.
  void applyInitialPresentation(Orientation current) {
    lastOrientation = current;
    final initial = initialPresentation(
      isTv: false,
      orientation: sl<PlaybackPrefs>().playerOrientation,
      isLandscape: current == Orientation.landscape,
    );
    psPresentation = initial;
    applyPlayerSystemUi();
    if (initial == PlayerPresentation.watchPage) {
      startAmbientSampler();
      psPortraitMode = true;
      unawaited(lockOrientation());
    } else {
      applyOrientationWhenCovered();
    }
  }
  /// Leaves the remote 'Play on TV' form and plays here instead.
  void watchRemoteOnPhone() {
    RemoteSession.instance.setRemoteMode(false);
    setState(() => remotePlayback = false);
    startLocalPlayback();
    // didChangeDependencies skipped this while the remote form was up.
    if (watchPageEnabled && !docked && lastOrientation == null) {
      applyInitialPresentation(MediaQuery.orientationOf(context));
    }
  }
  /// Fullscreen Back lands on the watch page instead of leaving the player;
  /// the page's own Back uses the normal close guard.
  void handlePlayerBack() {
    if (watchPageEnabled && psPresentation == PlayerPresentation.fullscreen) {
      enterWatchPage();
      return;
    }
    Navigator.of(context).maybePop();
  }
  /// Sends the chosen episode to the TV ('openFromPhone' with title, source,
  /// episode number/season, category and resume position), then polls the
  /// remote playback state for up to ~60 s and swaps to the Remote screen
  /// once the TV plays it. Errors land in [remoteError].
  Future<void> sendRemotePlayback() async {
    if (sendingToTv || !mounted) return;
    setState(() {
      sendingToTv = true;
      remoteError = null;
    });
    final remote = RemoteSession.instance;
    try {
      if (!remote.connected) await remote.reconnect();
      if (!remote.connected) {
        throw StateError('Open the Remote tab and connect your TV first.');
      }
      var episodes = widget.episodes;
      if (episodes.isEmpty && widget.episodesResolver != null) {
        episodes = await widget.episodesResolver!();
      }
      if (episodes.isEmpty) throw StateError('No episodes are available.');
      var index = widget.startIndex.clamp(0, episodes.length - 1);
      if (widget.resumeEpisodeId != null) {
        final match = episodes.indexWhere(
          (e) =>
              e.id == EntityId.fromNullable(widget.resumeEpisodeId) ||
              e.number == widget.resumeEpisodeNumber,
        );
        if (match >= 0) index = match;
      }
      final episode = episodes[index];
      // The TV takes over, so stop any mini-player still playing here.
      await PhoneNativePlayer.closeDockedPlayback();
      dockedPlayer.value?.onClose();
      final result = await remote.command('openFromPhone', {
        'title': widget.showTitle ?? '',
        'sourceId': widget.sourceId,
        if (widget.showUrl?.startsWith('zm://') == true)
          'canonical': widget.showUrl,
        'number': episode.number,
        'season': episode.season,
        'category': widget.category,
        'positionMs': widget.resumePosition.inMilliseconds,
      });
      for (var attempt = 0; attempt < 120 && mounted; attempt++) {
        final state = remote.playback.value;
        if (state['active'] == true &&
            state['title'] == result['title'] &&
            state['episodeIndex'] == result['index'] &&
            state['buffering'] != true) {
          if (mounted) {
            Navigator.of(context).pushReplacementCompanion<void, void>(args: CompanionRouteArgs());
          }
          return;
        }
        if (state['playbackError'] != null) {
          throw StateError(state['playbackError'].toString());
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      throw StateError(
        'The TV is still loading. Check the Remote tab for its status.',
      );
    } catch (e) {
      if (mounted) {
        setState(
          () => remoteError = e.toString().replaceFirst('Bad state: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => sendingToTv = false);
    }
  }
  /// The orientation this player holds right now. Single source of truth: the
  /// screen pins orientation in more than one place (open, and either side of
  /// the Settings trip), and hardcoding landscape at each of them is what would
  /// throw you back to landscape after a detour.
  List<DeviceOrientation> get orientationLock => sl<AppMode>().isTv
      ? const [
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]
      : followSensor
      ? DeviceOrientation.values
      : PlaybackPrefs.orientationLockFor(
          psPortraitMode ? 'portrait' : 'landscape',
        );
  /// Applies [orientationLock]. Flutter turns "landscape left + right" into
  /// USER_LANDSCAPE, which obeys the phone's Auto-rotate toggle, so with it off
  /// the player never flips to the other landscape side. On a phone in plain
  /// landscape we then ask Android for SENSOR_LANDSCAPE, like the Android
  /// player, so it flips either way.
  Future<void> lockOrientation() async {
    await SystemChrome.setPreferredOrientations(orientationLock);
    // Re-read after the await: a later call (portrait toggle, closing the
    // player) may have changed the lock, and must not be overridden here.
    final lock = orientationLock;
    final bothLandscapes =
        lock.length == 2 &&
        lock.contains(DeviceOrientation.landscapeLeft) &&
        lock.contains(DeviceOrientation.landscapeRight);
    if (!mounted ||
        !Platform.isAndroid ||
        sl<AppMode>().isTv ||
        !bothLandscapes) {
      return;
    }
    try {
      await PlayerScreenState.deviceChannel.invokeMethod<void>('sensorLandscape');
    } catch (_) {
      // Older native build: keep Flutter's landscape lock as it was.
    }
  }
  /// Manual layout changes hold that orientation for this session.
  /// The saved orientation preference is unchanged.
  void toggleOrientation() {
    if (watchPageEnabled) {
      if (psPresentation == PlayerPresentation.fullscreen) {
        enterWatchPage();
      } else {
        psEnterFullscreen();
      }
      bumpControls();
      return;
    }
    setState(() {
      followSensor = false;
      psPortraitMode = !psPortraitMode;
    });
    unawaited(lockOrientation());
    bumpControls();
  }
  void applyOrientation() {
    if (orientationApplied || !mounted || docked) return;
    orientationApplied = true;
    unawaited(lockOrientation());
  }
  /// Apply orientation after the opening transition so its snapshot cannot
  /// bleed into the player while Android animates the turn.
  ///
  /// Android takes a snapshot of the window when a rotation is requested and
  /// composites it into the rotation animation. Asking from initState means
  /// that snapshot is the screen we came from, at full opacity, and it gets
  /// drawn mixed into this player for as long as the animation runs. That is
  /// about 17ms on Android 14, too fast to see; on Android 17 it is about
  /// 350ms and reads as two screens at once.
  ///
  /// So wait for this player to be the only thing on screen. It fades in over
  /// `Interval(0.0, 0.75)` of the transition (see
  /// [FadeForwardsPageTransitionsBuilder]), and it is opaque black behind its
  /// video, so past that point nothing underneath contributes to the frame.
  ///
  /// Measured on Android 17, not assumed: at 0.3 the screen behind was still
  /// fully drawn with this player faint on top of it, which is the bug itself.
  /// The outgoing page does not fade here — that only happens through a
  /// delegated transition, which this route does not get.
  void applyOrientationWhenCovered() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final opening = ModalRoute.of(context)?.animation;
      if (opening == null || opening.status == AnimationStatus.completed) {
        applyOrientation();
        return;
      }
      void turnOnceCovered() {
        if (opening.value < 0.8) return;
        opening.removeListener(turnOnceCovered);
        applyOrientation();
      }

      opening.addListener(turnOnceCovered);
      // If that value never arrives — the transition is interrupted, the route
      // is swapped underneath us — the player would sit in portrait for good,
      // which is worse than the thing this avoids.
      Future.delayed(const Duration(milliseconds: 600), applyOrientation);
    });
  }
  Future<void> initAfterClosingDock() async {
    // This State may have been created during a build of the navigator.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await PhoneNativePlayer.closeDockedPlayback();
    final dock = dockedPlayer.value;
    if (dock != null) {
      dock.onClose();
      await WidgetsBinding.instance.endOfFrame;
      await playerRouteTeardownBarrier.waitUntilIdle();
    }
    if (mounted) initInApp();
  }
  void initInApp() {
    if (Platform.isAndroid && sl<AppMode>().isTv && remoteHook == null) {
      remoteHook = ScreenRemotePlayer(this);
      TvRemotePlayers.register(remoteHook!);
    }
    routeTeardownLease ??= playerRouteTeardownBarrier.acquire();
    if (!watchPageEnabled) applyOrientationWhenCovered();
    applyPlayerSystemUi();
    // Wake-lock is bound to playback in startSession, once the player exists.
    // The volume swipe sets the real system volume; hide the OS volume bar so
    // only our own HUD shows (CloudStream draws its own too). Restored on exit.
    if (gesturesEnabled) {
      FlutterVolumeController.updateShowSystemUI(false);
    }
    setupPip();
    // Cast state listener — wired here so it is active even before the episode
    // list resolves. The callbacks are guarded on ready (session built) and on
    // state.active != null, so they are always safe to call.
    prevCastState = sl<CastController>().state;
    sl<CastController>().removeListener(onCastStateChanged); // idempotent
    sl<CastController>().addListener(onCastStateChanged);
    if (widget.episodesResolver != null && widget.episodes.isEmpty) {
      resolveThenStart(); // instant nav: resolve behind the branded loader
    } else {
      startSession(widget.episodes, widget.startIndex);
    }
  }
  // Enable the wake-lock while playing/buffering, release it on pause. Only
  // toggles on an actual change so it never spams the platform channel, and
  // respects the keepScreenOn pref (off → never held).
  void syncWakelock() {
    final want =
        sl<PlaybackPrefs>().keepScreenOn &&
        (psC.player.state.playing || psC.player.state.buffering);
    if (want == wakelockOn) return;
    wakelockOn = want;
    if (want) {
      WakelockPlus.enable();
    } else {
      WakelockPlus.disable();
    }
  }
  // ── Chromecast handoff / disconnect-resume ────────────────────────────────

  void onCastStateChanged() {
    if (!mounted) return;
    final castCtrl = sl<CastController>();
    final newState = castCtrl.state;
    final prev = prevCastState;
    prevCastState = newState;

    if (!ready) return; // session not built yet; nothing to pause/resume

    // --- Handoff: local → cast ---
    if (newState == CastState.connected && prev != CastState.connected) {
      final active = psC.state.active;
      if (active == null) return;
      final decision = presentationOwner.requestTransition(
        to: PresentationSurface.cast,
        gate: presentationGate(),
        position: psC.currentPosition,
        duration: psC.player.state.duration,
        playing: psC.player.state.playing,
      );
      if (!decision.allowed) {
        // Gate tertutup: putus receiver, lokal tetap jalan, nol handoff.
        castCtrl.stop();
        return;
      }
      syncAutoPipArm();
      if (psC.player.state.playing) psC.player.pause(); // pause local mpv first
      castHandoff(active); // async: start proxy → load onto the receiver
      if (mounted) setState(() {}); // show the "Casting to <TV>" panel
      return;
    }

    // --- Disconnect-resume: cast → local ---
    if (prev == CastState.connected && newState != CastState.connected) {
      sl<CastProxyServer>().stop(); // tear down the LAN proxy
      final resumePos = castCtrl.position;
      presentationOwner.syncObservedSurface(
        PresentationSurface.fullscreen,
        position: resumePos,
        duration: castCtrl.duration,
      );
      syncAutoPipArm();
      if (resumePos > Duration.zero) psC.seekTo(resumePos);
      psC.player.play();
      if (mounted) setState(() {}); // restore the normal player UI
      return;
    }

    // ProgressListener ticks ~1s while playing so resume keeps up.
    if (newState == CastState.connected) {
      presentationOwner.recordPosition(
        from: PresentationSurface.cast,
        position: castCtrl.position,
        duration: castCtrl.duration,
        playing: castCtrl.isPlaying,
      );
      psC.syncExternalProgress(castCtrl.position, castCtrl.duration);
    }
  }
}
