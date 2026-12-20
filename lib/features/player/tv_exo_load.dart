// God-file ronde 4: bagian dari TvExoPlayerScreenState yang diekstrak jadi library
// terpisah (extension), tanpa perubahan perilaku.
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/di/injector.dart';
import '../../core/power/wakelock_coordinator.dart';
import '../../core/discord/discord_presence.dart';
import '../../core/discord/discord_rpc.dart';
import '../../core/share/share_link.dart';
import '../../core/metadata/episode_metadata_service.dart';
import '../../core/models/episode.dart';
import '../../core/models/provider_info.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/filler_service.dart';
import '../../core/playback/hls.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/skip_service.dart';
import '../../core/playback/source_selection.dart';
import '../../core/ui/data_saver_prefs.dart';
import '../../core/playback/title_prefs.dart';
import '../../core/playback/tv_track_helpers.dart';
import '../../core/torrent/torrent_prefs.dart';
import '../../core/torrent/torrent_service.dart';
import '../../core/torrent/torrent_privacy.dart';
import '../../core/torrent/torrent_util.dart';
import '../../core/tv/tv_load_error_dialog.dart';
import '../../core/tv/tv_playback_failure.dart';
import '../../core/zmode/playback_resolver.dart';
import '../../core/zmode/source_matcher.dart';
import 'tv_exo_controller.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'tv_exo_player_screen.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';

extension TvExoPlayerScreenStateLoad on TvExoPlayerScreenState {
  void stampOverlayClose() =>
      lastOverlayCloseMs = DateTime.now().millisecondsSinceEpoch;
  bool get justClosedOverlay =>
      DateTime.now().millisecondsSinceEpoch - lastOverlayCloseMs < 400;
  void ensureFiller() {
    final id = widget.malId;
    if (id == null) return;
    FillerService.instance.fillerEpisodes(id).then((s) {
      if (mounted) teFillerEps.value = s;
    });
  }
  /// Index the up-next / autoplay path will open (honours auto-skip filler).
  int? get autoNextIndex => nextAutoplayIndex(
        currentIndex: teIndex,
        episodes: teEpisodes,
        fillerEps: teFillerEps.value,
        autoSkipFiller: sl<PlaybackPrefs>().autoSkipFiller,
      );
  Episode? get teEp => teEpisodes.isEmpty ? null : teEpisodes[teIndex];
  ShowId get resumeShowId => ShowId(widget.showUrl ?? widget.sourceId);
  void onViewCreated(EntityNumericId id) {
    final c = TvExoController(ViewId(id));
    teC = c;
    c.duration.addListener(maybeResumeSeek);
    c.position.addListener(maybeSaveProgress);
    c.ended.addListener(onEnded);
    c.audioTracks.addListener(onTracksChanged);
    c.textTracks.addListener(onTracksChanged);
    c.duration.addListener(maybeFetchSkips);
    c.position.addListener(scrobbleTick);
    c.position.addListener(maybeAutoSkip);
    c.playing.addListener(onPlayingChanged);
    // identical() guard: a recreated platform view must not let the
    // stale controller keep feeding the overlay.
    c.position.addListener(() {
      if (identical(teC, c) && !danmakuPosition.isClosed) {
        danmakuPosition.add(Duration(milliseconds: c.position.value));
      }
    });
    c.playing.addListener(() {
      if (identical(teC, c) && !danmakuPlaying.isClosed) {
        danmakuPlaying.add(c.playing.value);
      }
    });
    c.playing.addListener(syncTvWakelock);
    c.buffering.addListener(syncTvWakelock);
    syncTvWakelock();
    c.duration.addListener(pushDiscordWatchingIfDurationKnown);
    c.position.addListener(maybeDiscordSeek);
    bumpControls();
    loadEpisode();
  }

  void scrobbleTick() => maybeScrobble();
  void maybeScrobble({bool force = false}) {
    final c = teC;
    final ep = teEp;
    if (c == null || ep == null) return;
    tracker.maybeScrobble(
      index: teIndex,
      episode: ep,
      positionMs: c.position.value,
      durationMs: c.duration.value,
      force: force,
    );
  }
  /// Show the bottom controls and (re)start the 5s inactivity hide. While
  /// playing, they fade out after 5s of no input; while paused they stay.
  void bumpControls() {
    controlsHideTimer?.cancel();
    if (!controlsVisible) setState(() => controlsVisible = true);
    controlsHideTimer = Timer(const Duration(seconds: 5), () {
      if (!mounted) return;
      if (teC?.playing.value == true &&
          !menuOpen &&
          !speedMenuOpen &&
          !episodesOpen &&
          !controlRowFocused &&
          !scrubbing &&
          searchResults == null &&
          upNextCountdown == null) {
        setState(() {
          controlsVisible = false;
          speedMenuOpen = false;
        });
      }
    });
  }
  /// Touch on empty video/chrome:
  /// - side menu open → dismiss the menu
  /// - controls visible → play/pause (same as remote OK)
  /// - controls hidden → show controls
  void toggleControlsFromTouch() {
    if (menuOpen) {
      closeMenu();
      return;
    }
    if (speedMenuOpen) {
      closeSpeedMenu();
      return;
    }
    if (searchResults != null) {
      setState(() => searchResults = null);
      rootFocus.requestFocus();
      return;
    }
    if (episodesOpen || upNextCountdown != null) return;
    if (controlsVisible) {
      togglePlay();
    } else {
      bumpControls();
    }
  }
  /// Keep-awake only while playing/buffering under the pref (P6);
  /// a paused TV player no longer pins the panel awake all evening.
  void syncTvWakelock() {
    final c = teC;
    final want =
        sl<PlaybackPrefs>().keepScreenOn &&
        c != null &&
        (c.playing.value || c.buffering.value);
    WakelockCoordinator.instance.setHeld(wakelockOwner, want);
  }
  void onPlayingChanged() {
    syncTvWakelock();
    if (!mounted) return;
    if (teC?.playing.value == true) {
      discordPaused = false;
      discordPauseTimer?.cancel();
      pushDiscordWatchingIfDurationKnown();
      bumpControls(); // resumed → start the fade-out countdown
    } else {
      controlsHideTimer?.cancel(); // paused → keep controls up
      if (!controlsVisible) setState(() => controlsVisible = true);
      discordPauseTimer?.cancel();
      discordPauseTimer = Timer(const Duration(milliseconds: 600), () {
        if (!mounted || teC?.playing.value == true) return;
        discordPaused = true;
        pushDiscordWatchingIfDurationKnown();
      });
    }
  }
  Future<void> ensureEpisodeMeta() async {
    if (episodesEnriched) return;
    episodesEnriched = true;
    final next = await enrichList(teEpisodes);
    if (!mounted || identical(next, teEpisodes)) return;
    teEpisodes = next;
  }
  Future<List<Episode>> enrichList(List<Episode> episodes) async {
    if (!sl.isRegistered<EpisodeMetadataService>()) return episodes;
    try {
      // loadEpisode() waits on this before it starts playing, so cap it —
      // a cold cache on slow TV wifi shouldn't hold up the video. Timing out
      // lands in the catch below and we keep the source's own titles.
      return await sl<EpisodeMetadataService>()
          .enrich(
            episodes: episodes,
            type: widget.scrobbleTitle != null || widget.malId != null
                ? ProviderType.anime
                : ProviderType.movie,
            malId: widget.malId,
            tmdbId: widget.tmdbId,
            tmdbIsTv: widget.tmdbIsTv,
          )
          .timeout(const Duration(seconds: 2));
    } catch (_) {
      return episodes;
    }
  }
  Future<void> loadEpisode() async {
    if (!mounted) return;
    setState(() {
      resolvingEpisode = true;
      error = null;
    });
    await ensureEpisodeMeta();
    final ep = teEp;
    if (ep == null) {
      await onEpisodeLoadFailed(
        const TvPlaybackLoadFailure(TvPlaybackLoadFailureKind.generic),
      );
      return;
    }
    lastSavedMs = 0;
    try {
      final url = tvEpisodeUrl(ep.url, teCategory);
      final sources = await firstSources(WebUrl(url), teCategory);
      final prefer = teCategory == 'dub' ? AudioKind.dub : AudioKind.sub;
      final src = pickDefault(
        sources,
        prefer: prefer,
        preferQuality: DataSaverPrefs.effectiveQuality(null),
      );
      if (src == null) {
        await onEpisodeLoadFailed(
          TvPlaybackLoadFailure(
            sources.isEmpty
                ? TvPlaybackLoadFailureKind.episodeNotAvailable
                : TvPlaybackLoadFailureKind.generic,
            mode: playbackContentMode(showUrl: widget.showUrl),
          ),
        );
        return;
      }
      if (!mounted) return;
      setState(() => resolvingEpisode = false);
      teSources = sources;
      final mark = widget.resume.get(widget.sourceId, resumeShowId, EpisodeId(ep.id));
      await open(src, seekToMs: mark?.position.inMilliseconds ?? 0);
      if (mounted && teEp == ep) unawaited(refreshMirrors());
    } on NoSourceMatch catch (e) {
      await onEpisodeLoadFailed(
        classifyPlaybackError(e, mode: playbackContentMode(showUrl: widget.showUrl)),
      );
    } on EpisodeNotAvailable catch (e) {
      await onEpisodeLoadFailed(
        classifyPlaybackError(e, mode: playbackContentMode(showUrl: widget.showUrl)),
      );
    } catch (_) {
      await onEpisodeLoadFailed(
        TvPlaybackLoadFailure(
          TvPlaybackLoadFailureKind.generic,
          mode: playbackContentMode(showUrl: widget.showUrl),
        ),
      );
    }
  }
  Future<void> onEpisodeLoadFailed(TvPlaybackLoadFailure failure) async {
    if (!mounted) return;
    setState(() {
      resolvingEpisode = false;
      error = failure.kind == TvPlaybackLoadFailureKind.generic
          ? "Couldn't load this episode."
          : null;
    });
    if (loadErrorDialogOpen) return;
    loadErrorDialogOpen = true;
    await showTvPlaybackLoadError(context, failure: failure);
    loadErrorDialogOpen = false;
    if (!mounted) return;
    // First-open failure: leave the empty player so the user is back on
    // Detail. Keep this screen if a previous episode was already playing.
    if (activeSource == null) Navigator.of(context).maybePop();
  }
  /// Loads [src] into the player (with any side-loaded subtitles) and arms a
  /// one-shot seek to [seekToMs] once a real duration arrives. [keepDownloads]
  /// preserves in-playback downloaded subs + the applied-pref flag (used when
  /// re-opening to attach a just-downloaded subtitle).
  Future<void> open(
    VideoSource src, {
    int seekToMs = 0,
    bool keepDownloads = false,
  }) async {
    activeSource = src;
    teC?.resetTimeline();
    resumeSeeked = false;
    seekTargetMs = seekToMs > 0 ? seekToMs : null;
    if (!keepDownloads) {
      subApplied = false;
      subDownloadTried = false;
      subDownloads.clear();
      skipsFetched = false;
      teSkips = const [];
      autoSkipped.clear(); // new episode → its OP/ED may auto-skip again
    }
    final gen = ++loadGen; // this load supersedes any in-flight one
    stopTorrent(); // kill any torrent from the previous source/episode
    error = null;
    var playUrl = src.url;
    var playHeaders = src.headers ?? const <String, String>{};
    if (isTorrentUrl(src.url)) {
      final local = await resolveTorrent(src, gen);
      // Bail if a newer open superseded us while resolving, or on error/wifi
      // (shown by resolveTorrent).
      if (local == null || gen != loadGen || !mounted) return;
      playUrl = WebUrl(local);
      playHeaders = const {};
    }
    final subs = subtitleConfigs(src);
    await teC?.setSource(
      playUrl,
      playHeaders,
      subtitles: subs,
      mimeType: mimeForSource(src),
      // ClearKey DRM (null for every ordinary source → no clearkey session).
      drmKid: src.drmKid,
      drmKey: src.drmKey,
    );
    await applyCaptionStyle();
    applyPlaybackTuning();
    loadQualities(src);
    // Discord Rich Presence: announce the episode now playing. This screen
    // hosts a native ExoPlayer PlatformView (not PlayerController), so the
    // phone player's setWatching never fired here — mirror it.
    pushDiscordWatchingIfDurationKnown();
  }
  void pushDiscordWatchingIfDurationKnown() {
    if ((teC?.duration.value ?? 0) <= 0) return;
    pushDiscordWatching();
  }
  void maybeDiscordSeek() {
    final c = teC;
    if (c == null) return;
    final p = c.position.value;
    if ((p - discordLastPos).abs() > 3000) {
      pushDiscordWatchingIfDurationKnown();
    }
    discordLastPos = p;
  }
  void pushDiscordWatching() {
    final title = widget.showTitle;
    final ep = teEp;
    final c = teC;
    if (ep == null ||
        title == null ||
        title.isEmpty ||
        !sl.isRegistered<DiscordRpc>()) {
      return;
    }
    unawaited(
      sl<DiscordRpc>().setWatching(
        title: title,
        episodeLabel: discordEpisodeLabel(ep, fallbackNumber: teIndex + 1),
        posterUrl: widget.cover,
        position: Duration(milliseconds: c?.position.value ?? 0),
        duration: Duration(milliseconds: c?.duration.value ?? 0),
        playing: !discordPaused,
        openUrl: WebUrl.fromNullable(ShareLink.watchUrl(
          sourceId: widget.sourceId,
          url: WebUrl.fromNullable(widget.showUrl),
          title: title,
          type: (widget.scrobbleTitle != null || widget.malId != null)
              ? ProviderType.anime
              : ProviderType.movie,
          cover: widget.cover,
        )),
      ),
    );
  }
  /// Drop Watching when the player exits so the profile status actually
  /// disappears (the detail screen underneath will not re-fire browsing).
  void announceBrowsing() {
    if (!sl.isRegistered<DiscordRpc>()) return;
    sl<DiscordRpc>().clear(delay: DiscordRpc.playerExitClearDelay);
  }
  Future<String?> resolveTorrent(VideoSource src, int gen) async {
    setState(() => torrentPhase = 'Finding peers…');
    // Local subscription (not a shared field) so an overlapping open can't
    // cancel this resolve's stream, or vice-versa. Stale ticks are ignored.
    final sub = sl<TorrentService>().events().listen((e) {
      if (!mounted || gen != loadGen) return;
      if (e.state == TorrentState.buffering) {
        setState(
          () => torrentPhase = 'Buffering ${(e.bufferPct * 100).round()}%',
        );
      } else if (e.state == TorrentState.finding) {
        setState(() => torrentPhase = 'Finding peers…');
      }
    });
    try {
      final t = await sl<TorrentService>().startStream(
        ResourceUri(src.url),
        allowMobileData: DataSaverPrefs.effectiveAllowMobileData(
          sl<TorrentPrefs>().allowMobileData,
        ),
        fileIndex: src.torrentFileIndex,
        episode: src.torrentEpisode,
      );
      await sub.cancel();
      if (gen != loadGen) {
        // A newer load superseded us — stop the torrent WE just started so it
        // doesn't leak, and let the caller bail.
        sl<TorrentService>().stop(t.id);
        return null;
      }
      torrentId = TorrentId(t.id);
      if (mounted) setState(() => torrentPhase = null);
      return t.localUrl;
    } on PlatformException catch (e) {
      await sub.cancel();
      if (gen != loadGen) return null;
      if (mounted) {
        setState(() {
          torrentPhase = null;
          error = e.code == 'wifi_only'
              ? 'Connect to Wi-Fi or allow mobile data in Settings to stream torrents.'
              : 'Could not start the torrent.';
        });
      }
      return null;
    } catch (e) {
      await sub.cancel();
      if (gen != loadGen) return null;
      if (mounted) {
        setState(() {
          torrentPhase = null;
          error = e is TorrentPrivacyConsentRequired
              ? 'Peer-to-peer is off for this profile. Review the '
                    'privacy warning in Settings to allow torrents.'
              : 'Could not start the torrent.';
        });
      }
      return null;
    }
  }
  void stopTorrent() {
    final id = torrentId;
    if (id != null) {
      sl<TorrentService>().stop(EntityId(id));
      torrentId = null;
    }
  }
  /// Explicit container MIME so ExoPlayer builds the correct MediaSource
  /// instead of guessing from a URL that may be tokenized (no file extension).
  /// HLS is hinted from the CloudStream `container` flag (set from isM3u8) or a
  /// `.m3u8` URL; DASH/MP4 only from an explicit extension. Null → let ExoPlayer
  /// infer (now that the DASH + SmoothStreaming modules are bundled). Torrent
  /// sources return null (their local stream URL is inferred).
  String? mimeForSource(VideoSource src) {
    final u = src.url.toLowerCase();
    if (src.container == SourceContainer.hls || u.contains('.m3u8')) {
      return 'application/x-mpegURL';
    }
    if (u.contains('.mpd')) return 'application/dash+xml';
    if (u.contains('.mp4')) return 'video/mp4';
    return null;
  }
  void applyPlaybackTuning() {
    holdingSpeed = false; // a fresh load always starts at the chosen speed
    final perTitle = sl<TitlePrefsStore>().speed(
      widget.sourceId,
      ShowUrl(resumeShowId),
    );
    speed = perTitle ?? sl<PlaybackPrefs>().defaultSpeed;
    teC?.setPlaybackSpeed(speed);
    teC?.setVolumeBoost(sl<PlaybackPrefs>().volumeBoost);
  }
  List<TvSubtitleConfig> subtitleConfigs(VideoSource src) => [
    for (final s in src.subtitles)
      TvSubtitleConfig(
        url: s.url,
        lang: s.lang,
        label: s.label,
        mime: subtitleMime(s.format, url: s.url),
      ),
    ...subDownloads,
  ];
  void maybeResumeSeek() {
    final c = teC;
    if (c == null || c.duration.value <= 0 || resumeSeeked) return;
    final target = seekTargetMs ?? 0;
    if (TvExoController.shouldResumeSeek(
      resumeMs: target,
      durationMs: c.duration.value,
      alreadySeeked: resumeSeeked,
    )) {
      resumeSeeked = true;
      c.seek(target);
    } else {
      resumeSeeked = true; // nothing to seek; don't re-check every tick
    }
  }
  /// Opt-in auto-skip of the opening / ending, on every position tick. Waits for
  /// the resume seek to be settled — before that the player reports ~0, which
  /// sits inside the opening, and skipping there would strand a resumed episode
  /// at the end of its OP instead of where the user left off.
  void maybeAutoSkip() {
    final c = teC;
    if (c == null || teSkips.isEmpty || !resumeSeeked) return;
    final prefs = sl<PlaybackPrefs>();
    final op = prefs.autoSkipOp;
    final ed = prefs.autoSkipEd;
    final recap = prefs.autoSkipRecap;
    if (!op && !ed && !recap) return;
    final iv = autoSkipAt(
      teSkips,
      Duration(milliseconds: c.position.value),
      op: op,
      ed: ed,
      recap: recap,
      fired: autoSkipped,
    );
    if (iv == null) return;
    autoSkipped.add(iv.start.inMilliseconds);
    c.seek(iv.end.inMilliseconds);
  }
  void maybeFetchSkips() {
    final c = teC;
    final ep = teEp;
    if (c == null || ep == null || skipsFetched || c.duration.value <= 0) {
      return;
    }
    skipsFetched = true;
    // Auto-skip needs the same timings the manual button does, so fetch when
    // either feature is on — not just the button.
    final prefs = sl<PlaybackPrefs>();
    if (!prefs.skipIntro &&
        !prefs.autoSkipOp &&
        !prefs.autoSkipEd &&
        !prefs.autoSkipRecap) {
      return;
    }
    final service = sl<SkipService>();
    final duration = Duration(milliseconds: c.duration.value);
    final title = widget.showTitle;
    final timings =
        widget.scrobbleTitle == null &&
            widget.malId == null &&
            (widget.imdbId != null || widget.tmdbId != null)
        ? service.introDbTimes(
            imdbId: widget.imdbId,
            tmdbId: widget.tmdbId,
            isTv: widget.tmdbIsTv,
            season: ep.season,
            episode: ep.number,
            duration: duration,
          )
        : title == null || title.isEmpty
        ? Future.value(const <SkipInterval>[])
        : service.skipTimes(
            title: title,
            episode: (ep.number ?? (teIndex + 1)).toInt(),
            duration: duration,
          );
    timings.then((skips) {
      if (mounted && identical(teEp, ep)) setState(() => teSkips = skips);
    });
  }
  Future<void> loadQualities(VideoSource src) async {
    var qs = const <HlsVariant>[];
    // Same three rungs as the phone: the plugin's tag, then the url, then an
    // actual look. TV used to test the url only, so a tagged-HLS source whose
    // url hides the extension behind a token got no quality list here while
    // the phone found one — the two players disagreed on the same stream.
    final tagged = src.container == SourceContainer.hls;
    final byUrl = looksLikeHlsUrl(src.url);
    final torrent = src.container == SourceContainer.torrent;
    final drm = src.drmKid != null && src.drmKid!.isNotEmpty;
    if (!torrent && !drm) {
      try {
        qs = await fetchHlsVariants(
          MediaUrl(src.url),
          src.headers ?? const {},
          dio,
          sniff: !tagged && !byUrl,
        );
      } catch (e) {
        ErrorReporting.warning('exo load step failed: $e', context: 'player');
      }
    }
    if (!mounted) return;
    setState(() {
      qualities = qs;
      activeQuality = null; // Auto after a fresh load
      // Track ids index into the OLD stream's groups, so a stale pin would
      // tick the wrong row (or none) on the new one.
      activeVideoTrackId = null;
    });
    // Apply the user's default-quality pref (HLS only).
    final v = decideDefaultQuality(
      variants: qs,
      pref: sl<PlaybackPrefs>().defaultQuality,
    );
    if (v != null) selectQuality(v);
  }
  Future<void> applyCaptionStyle() async {
    final p = sl<PlaybackPrefs>();
    final style = captionStyleFromPrefs(
      scale: p.subtitleScale,
      colorHex: p.subtitleColorHex,
      bgOpacity: p.subtitleBgOpacity,
      font: p.subtitleFont,
      outlineType: p.subtitleOutlineType,
    );
    final path = await stageFont(style.fontFamily);
    teC?.applyCaptionStyle(
      style,
      fontPath: path,
      positionPref: p.subtitlePosition,
    );
  }
}
