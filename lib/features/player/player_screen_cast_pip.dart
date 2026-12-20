// God-file ronde 4: bagian dari PlayerScreenState yang diekstrak jadi library
// terpisah (extension), tanpa perubahan perilaku.
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:floating/floating.dart';
import '../../core/di/injector.dart';
import 'phone_playback_launch.dart';
import 'episode_player_route.dart';
import 'in_app_mini_player.dart';
import 'player_engine_fallback.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/torrent/torrent_util.dart';
import '../../core/models/episode.dart';
import '../../core/models/video_source.dart';
import '../../core/cast/cast_controller.dart';
import '../../core/cast/cast_proxy.dart';
import '../../core/cast/dart_cast_adapter.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import 'player_dart_cast_panel.dart';
import '../../core/cast/presentation_session.dart';
import '../../core/platform/platform_info.dart';
import '../../core/app_mode.dart';
import '../../core/theme/app_colors.dart';
import 'player_controller.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'player_screen.dart';

extension PlayerScreenStateCastPip on PlayerScreenState {
  /// Route the current stream through the on-device proxy so the Chromecast
  /// can fetch header-locked HLS (Referer / UA / cookies the Cast receiver
  /// can't send itself), then load it onto the receiver at the current
  /// position. Falls back to the direct URL when no LAN proxy is available —
  /// casting then works only for un-protected streams.
  /// Snapshot gate segar untuk pemilik sesi presentasi. Store tidak
  /// terdaftar = tertutup (fail-closed).
  PresentationGate presentationGate() {
    final profiles = sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>()
        : null;
    return PresentationGate(
      identityLoaded: profiles?.isLoadedForCurrentUser ?? false,
      isKidsProfile: profiles?.activeProfile.isKids ?? true,
      incognito: IncognitoMode.on,
      adultToggleEnabled:
          sl.isRegistered<PlaybackPrefs>() &&
          sl<PlaybackPrefs>().adultMetadata,
      mediaIsAdult: widget.showIsAdult,
    );
  }

  /// Pasang/lepas auto-PiP native mengikuti pemilik sesi + pref.
  /// Selama cast memiliki playback auto-PiP wajib lepas.
  void syncAutoPipArm() {
    if (!pipSupported || !PlatformInfo.system().isAndroid) return;
    final arm =
        !presentationOwner.castOwns && sl<PlaybackPrefs>().autoPip;
    PlayerScreenState.pipChannel
        .invokeMethod('setAutoPip', arm)
        .catchError((_) => null);
  }

  Future<void> castHandoff(VideoSource active) async {
    final gate = presentationGate();
    if (gate.castDeny != null) {
      // Gate tertutup: judul/posisi tidak meninggalkan perangkat.
      // Putus sesi receiver dan jangan mulai proxy.
      await sl<CastController>().stop();
      return;
    }
    final castCtrl = sl<CastController>();
    final proxy = sl<CastProxyServer>();
    // Prefer the TV's clock once a session is live (source/caption recast).
    final startAt = castCtrl.position > Duration.zero
        ? castCtrl.position
        : psC.currentPosition;
    final duration = castCtrl.duration > Duration.zero
        ? castCtrl.duration
        : psC.player.state.duration;
    // The proxy URL carries no extension, so send the real mime explicitly.
    final mime = castMimeFor(active.container, active.url);

    var url = active.url;
    try {
      final proxied = await proxy.serve(RepoUrl(active.url), active.headers);
      if (proxied != null) url = WebUrl(proxied);
    } catch (_) {
      // Proxy failed to start — fall through with the direct URL.
    }
    if (!mounted) return;

    // One VTT track, or none. DMR rejects SRT/ASS/untyped tracks with
    // Invalid Request / 2001; the proxy converts SRT → VTT.
    final chosen = matchCastSub(active.subtitles);
    castSubtitle = chosen;
    final tracks = <Subtitle>[];
    if (chosen != null && canCastSubtitle(chosen)) {
      final proxiedSub = proxy.proxify(RepoUrl(chosen.url));
      tracks.add(
        Subtitle(
          url: WebUrl(proxiedSub ?? chosen.url),
          lang: chosen.lang,
          label: chosen.label,
          format: 'vtt',
        ),
      );
    }

    castCtrl.loadCurrent(
      url: url,
      container: active.container,
      mime: mime,
      // Headers are injected by the proxy now (the native side ignores them).
      // Judul/poster dewasa tidak pernah ke receiver.
      title: gate.castMetadataAllowed ? widget.showTitle : null,
      poster: gate.castMetadataAllowed ? widget.cover : null,
      subtitles: tracks,
      startAt: startAt,
      duration: duration,
      hlsSegmentFormat: proxy.lastHlsSegmentFormat,
      hlsVideoSegmentFormat: proxy.lastHlsVideoSegmentFormat,
    );
  }
  /// Soft-sub intended for the receiver, rematched after a source change.
  Subtitle? matchCastSub(List<Subtitle> list) {
    final want = castSubtitle;
    if (want == null) return null;
    for (final s in list) {
      if (s.url == want.url) return s;
    }
    for (final s in list) {
      if (s.lang == want.lang) return s;
    }
    return want;
  }
  // ── Pure-Dart cast path (additional, isolated) ─────────────────────
  // AirPlay/DLNA/Chromecast via DartCastAdapter, next to the native
  // CastController above, which stays the working default. Opening
  // the panel never scans and nothing auto-connects: discovery and
  // target selection are explicit actions inside the panel, behind
  // the same fail-closed gate the adapter enforces.

  /// Adult evidence the player actually has. Absence of evidence is
  /// not proof of a non-adult title, which is why the media request
  /// below never carries a title/poster/subtitle label at all.
  bool get dartCastMediaIsNsfw =>
      widget.showIsAdult ||
      widget.showGenres.any(
        (g) => g.toLowerCase() == 'hentai' || g.toLowerCase() == 'adult',
      );

  DartCastGateContext dartCastGate() {
    final profiles = sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>()
        : null;
    final isKids = profiles?.activeProfile.isKids ?? true;
    return DartCastGateContext(
      identityLoaded: profiles?.isLoadedForCurrentUser ?? false,
      isKids: isKids,
      isIncognito: IncognitoMode.on,
      adultToggle18:
          !isKids &&
          sl.isRegistered<PlaybackPrefs>() &&
          sl<PlaybackPrefs>().adultMetadata,
    );
  }

  /// Builds the media request for an explicit target pick. Only
  /// called after the panel gate passed. Header-locked streams go
  /// through the host LAN proxy (headers never reach the target);
  /// when no proxy is available for a header-locked stream this
  /// returns null instead of handing the target a URL it cannot
  /// fetch or, worse, the secret headers. Credential-bearing URLs
  /// are refused by the adapter before connect.
  Future<DartCastMediaRequest?> dartCastMedia() async {
    final active = psC.state.active;
    if (active == null) return null;
    // A torrent stream cannot be handed to a cast target; refuse
    // before the proxy touches anything.
    if (active.container == SourceContainer.torrent) return null;
    if (sl<CastController>().state == CastState.connected) return null;
    final proxy = sl<CastProxyServer>();
    var url = active.url.toString();
    String? proxied;
    try {
      proxied = await proxy.serve(RepoUrl(active.url), active.headers);
    } catch (_) {
      proxied = null;
    }
    if (proxied != null) {
      url = proxied;
    } else if (active.headers != null && active.headers!.isNotEmpty) {
      return null;
    }
    final subtitles = <DartCastSubtitleRequest>[];
    for (final sub in active.subtitles) {
      final format = (sub.format ?? '').toLowerCase();
      final path = sub.url.toString().toLowerCase();
      final isVttSrt =
          format == 'vtt' ||
          format == 'srt' ||
          path.contains('.vtt') ||
          path.contains('.srt');
      if (!isVttSrt) continue;
      var subUrl = sub.url.toString();
      if (proxied != null) {
        subUrl = proxy.proxify(RepoUrl(sub.url)) ?? subUrl;
      }
      subtitles.add(
        DartCastSubtitleRequest(
          url: subUrl,
          lang: sub.lang,
          // No label: labels can carry the title.
          format: format == 'srt' || path.contains('.srt') ? 'srt' : 'vtt',
        ),
      );
    }
    return DartCastMediaRequest(
      url: url,
      container: active.container,
      // No title/poster: see dartCastMediaIsNsfw.
      subtitles: subtitles,
      startAt: psC.currentPosition,
      duration: psC.player.state.duration,
      isNsfw: dartCastMediaIsNsfw,
    );
  }

  void openDartCastPanel() {
    dartCastPanel ??= DartCastPanelController(
      adapter: sl<DartCastAdapter>(),
      gateProvider: dartCastGate,
      mediaIsNsfw: () => dartCastMediaIsNsfw,
      mediaProvider: dartCastMedia,
      nativeCastActive: () =>
          sl<CastController>().state == CastState.connected,
      onLoaded: () {
        if (psC.player.state.playing) psC.player.pause();
      },
      onDisconnected: () {
        // The LAN proxy is shared with the native path: only tear it
        // down when no native session is using it.
        if (sl<CastController>().state != CastState.connected) {
          sl<CastProxyServer>().stop();
        }
      },
    );
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      builder: (_) => DartCastPanel(controller: dartCastPanel!),
    );
  }

  /// Re-send the active stream after the user picks a source or caption.
  Future<void> maybeRecast() async {
    final castCtrl = sl<CastController>();
    if (castCtrl.state != CastState.connected) return;
    final active = psC.state.active;
    if (active == null) return;
    if (psC.player.state.playing) psC.player.pause();
    await castHandoff(active);
  }
  // ── Picture-in-Picture ────────────────────────────────────────────────────

  /// Detect PiP support (Android only), then arm auto-PiP on app-leave and
  /// track the PiP status so the UI can collapse to video-only inside the
  /// floating window. Best-effort — any failure just leaves PiP disabled.
  Future<void> setupPip() async {
    if (Platform.isIOS && !sl<AppMode>().isTv) {
      try {
        final supported = await PlayerScreenState.iosPipChannel.invokeMethod<bool>('supported');
        if (mounted && supported == true) setState(() => pipSupported = true);
      } on PlatformException {
        // PiP is optional on this device.
      } on MissingPluginException {
        // This host has no iOS PiP bridge.
      }
      return;
    }
    if (!Platform.isAndroid) return;
    try {
      final available = await floating.isPipAvailable;
      if (!mounted || !available) return;
      setState(() => pipSupported = true);
      pipSub = floating.pipStatusStream.listen((status) {
        if (!mounted) return;
        final inPip = status == PiPStatus.enabled;
        if (inPip != psInPip) {
          ErrorReporting.debug(
            '[pip] ${inPip ? 'entered' : 'left'} · '
            'ep=${psC.state.currentIndex} '
            'pos=${psC.player.state.position.inSeconds}s',
          );
          setState(() => psInPip = inPip);
          presentationOwner.syncObservedSurface(
            inPip
                ? PresentationSurface.pip
                : PresentationSurface.fullscreen,
            position: psC.player.state.position,
            duration: psC.player.state.duration,
            playing: psC.player.state.playing,
          );
          syncAutoPipArm();
          if (!inPip && docked) {
            SystemChrome.setPreferredOrientations(const [
              DeviceOrientation.portraitUp,
            ]);
          }
        }
        // Re-push on entry. The stream listeners below only fire on CHANGE,
        // and playback usually starts before this async setup finishes — so
        // the playing stream has already emitted and won't again, leaving the
        // window's icon stuck at whatever the first read happened to catch.
        // This is the one moment the icon is definitely about to be seen.
        if (inPip) pushPipState();
      });
      // Arm auto-PiP-on-leave natively (works on Android 8.0+, unlike the
      // plugin's OnLeavePiP which needs 12+) — gated by the Playback setting.
      // The manual PiP button is unaffected by this toggle.
      syncAutoPipArm();

      // The PiP window's own buttons come back up this channel. They call the
      // same controller methods the on-screen transport does — no separate
      // playback path, nothing here changes how the player itself behaves.
      PlayerScreenState.pipChannel.setMethodCallHandler((call) async {
        if (!mounted) return null;
        // Transport ke pemilik sesi: saat cast terhubung tombol PiP
        // mengendalikan receiver, bukan player lokal yang di-pause
        // (dobel playback). Gate cast menutup = tidak ada transport.
        final target = presentationOwner.transportTarget(
          presentationGate(),
        );
        final castCtrl = sl<CastController>();
        switch (call.method) {
          case 'play_pause':
            if (target == TransportTarget.cast) {
              if (castCtrl.isPlaying) {
                await castCtrl.pause();
              } else {
                await castCtrl.play();
              }
            } else if (target == TransportTarget.local) {
              psC.togglePlay();
            }
          case 'rewind':
            if (target == TransportTarget.cast) {
              presentationOwner.recordPosition(
                from: PresentationSurface.cast,
                position: castCtrl.position,
                duration: castCtrl.duration,
              );
              await castCtrl.seek(
                presentationOwner.seekTarget(
                  const Duration(seconds: -10),
                ),
              );
            } else if (target == TransportTarget.local) {
              psC.seekBy(const Duration(seconds: -10));
            }
          case 'forward':
            if (target == TransportTarget.cast) {
              presentationOwner.recordPosition(
                from: PresentationSurface.cast,
                position: castCtrl.position,
                duration: castCtrl.duration,
              );
              await castCtrl.seek(
                presentationOwner.seekTarget(const Duration(seconds: 10)),
              );
            } else if (target == TransportTarget.local) {
              psC.seekBy(const Duration(seconds: 10));
            }
          case 'dismissed':
            if (!ready) break;
            if (target == TransportTarget.cast) {
              await castCtrl.pause();
            } else {
              await psC.player.pause();
            }
        }
        return null;
      });

      pushPipState();
      pipStateSubs.addAll([
        psC.player.stream.playing.listen((_) => pushPipState()),
        // Fires on the first decoded frame and on every source/quality switch,
        // so the window re-sizes when the video actually changes shape.
        psC.player.stream.height.listen((_) => pushPipState()),
      ]);
    } catch (_) {
      /* PiP just stays off */
    }
  }
  /// Hand the PiP window the current playback state and video size.
  ///
  /// Android bakes the play/pause icon into the window's action list, so there
  /// is no way to update a single button — the whole set has to be rebuilt and
  /// re-sent. The size rides along on the same call, which is what lets the
  /// window match the real aspect instead of assuming 16:9.
  void pushPipState() {
    if (!mounted || !pipSupported || !ready) return;
    PlayerScreenState.pipChannel
        .invokeMethod('setState', {
          'playing': psC.player.state.playing,
          'width': psC.player.state.width ?? 0,
          'height': psC.player.state.height ?? 0,
        })
        .catchError((_) => null);
  }
  /// Enter PiP immediately (the player's PiP button).
  Future<void> enterPip() async {
    if (!pipSupported) return;
    // Retry sesudah PiP gagal masuk: permukaan sudah pip tetapi jendela
    // belum ada (psInPip false) — jangan kunci tombolnya.
    final decision = presentationOwner.surface == PresentationSurface.pip &&
            !psInPip
        ? null
        : presentationOwner.requestTransition(
      to: PresentationSurface.pip,
      gate: presentationGate(),
      position: psC.player.state.position,
      duration: psC.player.state.duration,
      playing: psC.player.state.playing,
    );
    if (decision != null && !decision.allowed) {
      // Cast memiliki playback / gate tertutup: PiP tidak mengambil alih.
      return;
    }
    syncAutoPipArm();
    if (Platform.isIOS) {
      if (!ready) return;
      final id = psC.videoController.id.value;
      if (id == null) return;
      PlayerScreenState.iosPipChannel.setMethodCallHandler((call) async {
        if (!mounted) return;
        if (call.method == 'setPlaying' && call.arguments is bool) {
          if (psC.player.state.playing != call.arguments) psC.togglePlay();
        } else if (call.method == 'skip') {
          final seconds = call.arguments;
          if (seconds is num && seconds.isFinite) {
            psC.seekBy(Duration(milliseconds: (seconds * 1000).round()));
          }
        } else if (call.method == 'stopped') {
          await iosPipPlaying?.cancel();
          iosPipPlaying = null;
        }
      });
      try {
        final started = await PlayerScreenState.iosPipChannel.invokeMethod<bool>('start', {
          'textureId': id,
          'playing': psC.player.state.playing,
        });
        if (mounted && started == true) {
          await iosPipPlaying?.cancel();
          iosPipPlaying = psC.player.stream.playing.listen((playing) {
            PlayerScreenState.iosPipChannel
                .invokeMethod<void>('playing', playing)
                .catchError((_) {});
          });
        }
      } on PlatformException {
        // Playback can continue in the watch page.
      }
      return;
    }
    try {
      await floating.enable(
        const ImmediatePiP(aspectRatio: Rational.landscape()),
      );
    } catch (e) {
      ErrorReporting.warning('PiP enable failed: $e', context: 'player');
    }
  }
  bool get supportsMinimize =>
      (Platform.isAndroid || Platform.isIOS) &&
      !sl<AppMode>().isTv &&
      sl<PlaybackPrefs>().inAppMiniPlayer &&
      ModalRoute.of(context) is EpisodePlayerRoute;
  VoidCallback? get minimizeAction =>
      supportsMinimize && ready && !psInPip && psC.state.active != null
      ? psMinimize
      : null;
  /// [morphed]: the watch page already carried the video to the dock's spot,
  /// so the mini player appears there as-is instead of fading in.
  void psMinimize({bool morphed = false}) {
    if (presentationOwner.castOwns) return;
    final route = ModalRoute.of(context);
    if (route is! EpisodePlayerRoute ||
        !route.isCurrent ||
        !ready ||
        psC.state.active == null ||
        psInPip) {
      return;
    }
    final labels = context.l10n;
    route.dock((video, restore) {
      setState(() => docked = true);
      stopAmbientSampler();
      SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.portraitUp,
      ]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      return InAppMiniPlayer(
        video: video,
        entranceReady: morphed
            ? null
            : psC.videoController.waitUntilFirstFrameRendered,
        playing: psC.player.state.playing,
        playingChanges: psC.player.stream.playing,
        systemPipChanges: Platform.isAndroid && pipSupported
            ? floating.pipStatusStream.map(
                (status) => status == PiPStatus.enabled,
              )
            : null,
        playPauseLabel: psC.player.state.playing ? labels.pause : labels.play,
        playLabel: labels.play,
        pauseLabel: labels.pause,
        closeLabel: labels.close,
        restoreLabel: labels.openingLayoutFullscreen,
        onTogglePlayback: psC.togglePlay,
        onClose: leavePlayer,
        onRestore: () {
          lastOrientation = MediaQuery.orientationOf(context);
          setState(() {
            docked = false;
            restoredFromDock = true;
          });
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => restoredFromDock = false,
          );
          orientationApplied = false;
          if (psPresentation == PlayerPresentation.fullscreen) {
            applyOrientationWhenCovered();
          } else {
            startAmbientSampler();
          }
          applyPlayerSystemUi();
          restore();
        },
      );
    });
  }
  /// Open the native ExoPlayer activity, then leave this screen. Source errors
  /// stay in that player so the user can retry or go back.
  ///
  /// Uses the very player the TV build ships ([launchTvPlayback] →
  /// TvPlayerActivity): a separate Activity with its own SurfaceView, so there
  /// is no media_kit, no libmpv and no Flutter platform view involved. It
  /// carries resume, history, the episode list, the server picker and
  /// subtitles, so switching to it gives up far less than embedding a view
  /// here would.
  ///
  /// Runs INSTEAD of [initInApp], never after it: that builds a [PlayerCubit]
  /// whose constructor makes a media_kit `Player`, which is exactly what throws
  /// on a device where libmpv never loaded.
  ///
  /// A launch failure is reported here; playback failures are handled by the
  /// native player's retry screen.
  Future<void> launchExoThenPop() async {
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
      if (!mounted) return;
      final opened = await launchPhonePlayback(
        context: context,
        sourceId: widget.sourceId,
        episodes: eps,
        startIndex: idx.clamp(0, eps.length - 1),
        resume: widget.resume,
        resolveSources: widget.resolveSources,
        resolveDownloadedSources: widget.resolveDownloadedSources,
        pollSources: widget.pollSources,
        resumePosition: widget.resumePosition.inMilliseconds,
        peek: widget.peek,
        showUrl: widget.showUrl,
        downloadShowId: widget.downloadShowId,
        allowDownloads: !widget.localOnly,
        showTitle: widget.showTitle,
        showGenres: widget.showGenres,
        showIsAdult: widget.showIsAdult,
        showDescription: widget.showDescription,
        cover: widget.cover,
        coverHeaders: widget.coverHeaders,
        loadingArtwork: widget.loadingBackdrop,
        loadingLogo: psLoadingLogo,
        category: widget.category ?? 'sub',
        availableCategories: widget.availableCategories,
        history: widget.history,
        initialSource: widget.initialSource,
        malId: widget.malId,
        scrobbleTitle: widget.scrobbleTitle,
        tmdbId: widget.tmdbId,
        tmdbIsTv: widget.tmdbIsTv,
        imdbId: widget.imdbId,
        isMovie: widget.isMovie,
        // Passed untoggled: the handler yields torrents to mpv even with the
        // auto-switch toggle off (native can never play them); everything
        // else still needs the toggle. See tryOtherPlayer.
        engineFallback: psEngineFallback,
        forceInitialResume: widget.engineRecovery,
        onEngineFallback: (failure) => nativeEngineFailure = failure,
        onDocked: () {
          if (!mounted) return null;
          final route = ModalRoute.of(context);
          return route is EpisodePlayerRoute ? route.detachForDock() : null;
        },
        onMinimizing: (reveal) {
          if (!mounted) return;
          final route = ModalRoute.of(context);
          if (route is EpisodePlayerRoute) route.revealBehind(reveal);
        },
      );
      final failure = nativeEngineFailure;
      if (mounted && failure != null) {
        await replacePlayerEngine(
          engine: PlaybackEngine.mpv,
          episodes: failure.episodes,
          index: failure.index,
          source: failure.source,
          position: failure.position,
          category: failure.category,
        );
        return;
      }
      if (!opened) {
        if (await recoverUnavailableNative()) return;
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.androidPlayerUnavailable)),
        );
        leavePlayer();
        return;
      }
      leavePlayer();
    } catch (e, st) {
      ErrorReporting.logError(e, st);
      if (await recoverUnavailableNative()) return;
      if (!mounted) return;
      Navigator.of(context).maybePop();
    }
  }
  Future<bool> recoverUnavailableNative() async {
    final source = widget.initialSource;
    final index = widget.startIndex;
    if (!mounted ||
        !widget.engineRecovery ||
        !canTryOtherPlayer ||
        source == null ||
        source.isDrm ||
        isTorrentUrl(source.url) ||
        index < 0 ||
        index >= widget.episodes.length) {
      return false;
    }
    psEngineFallback.next(
      enabled: true,
      failedEngine: PlaybackEngine.nativePlayer,
      episodeUrl: EpisodeUrl(widget.episodes[index].url),
      category: widget.category ?? 'sub',
      source: source,
    );
    await replacePlayerEngine(
      engine: PlaybackEngine.mpv,
      episodes: widget.episodes,
      index: index,
      source: source,
      position: widget.resumePosition,
      category: widget.category ?? 'sub',
    );
    return true;
  }
  Future<bool> onMpvSourceFailure(
    VideoSource source,
    Duration position,
  ) async {
    if (!mounted || switchingEngine || !canTryOtherPlayer) return false;
    final target = psEngineFallback.next(
      enabled: true,
      failedEngine: PlaybackEngine.mpv,
      episodeUrl: EpisodeUrl(psC.currentEpisode.url),
      category: psC.activeCategory,
      source: source,
    );
    if (target == null) return false;
    await replacePlayerEngine(
      engine: target,
      episodes: psC.episodes,
      index: psC.state.currentIndex,
      source: source,
      position: position,
      category: psC.activeCategory,
    );
    return true;
  }
  Future<void> replacePlayerEngine({
    required PlaybackEngine engine,
    required List<Episode> episodes,
    required int index,
    required VideoSource source,
    required Duration position,
    required String category,
  }) async {
    if (!mounted || switchingEngine) return;
    switchingEngine = true;
    engineTeardown = Completer<void>();
    widget.onEngineChange?.call(engine, (
      episodes: episodes,
      index: index,
      source: source,
      position: position,
      category: category,
    ), engineTeardown!.future);
  }
  /// Manual switch back to the native player from mpv. Only for sources the
  /// native engine can actually open — a torrent or DRM stays in mpv.
  bool get canSwitchToNative {
    final active = psC.state.active;
    return widget.onEngineChange != null &&
        Platform.isAndroid &&
        !sl<AppMode>().isTv &&
        active != null &&
        !active.isDrm &&
        !isNativeBlockedTorrent(active);
  }
  Future<void> switchToNativePlayer() async {
    final source = psC.state.active;
    if (!mounted || switchingEngine || source == null || !canSwitchToNative) {
      return;
    }
    await replacePlayerEngine(
      engine: PlaybackEngine.nativePlayer,
      episodes: psC.episodes,
      index: psC.state.currentIndex,
      source: source,
      position: psC.player.state.position,
      category: psC.activeCategory,
    );
  }
}
