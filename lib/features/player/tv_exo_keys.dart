// God-file ronde 4: bagian dari TvExoPlayerScreenState yang diekstrak jadi library
// terpisah (extension), tanpa perubahan perilaku.
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/di/injector.dart';
import '../../core/playback/filler_service.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/watch_history.dart';
import '../../core/playback/subtitle_download_service.dart';
import '../../core/playback/subtitle_language.dart';
import '../../core/playback/subtitle_search_service.dart';
import '../../core/playback/title_prefs.dart';
import '../../core/playback/tv_track_helpers.dart';
import '../../core/tv/tv_keys.dart';
import '../../core/tv/tv_remote_keys.dart';
import '../../core/ui/subtitle_language_picker.dart';
import '../../core/models/episode_filter.dart';
import 'tv_exo_controller.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'tv_exo_player_screen.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';

extension TvExoPlayerScreenStateKeys on TvExoPlayerScreenState {
  Future<void> setCaptionColor(String hex) async {
    await sl<PlaybackPrefs>().setSubtitleColorHex(hex);
    await applyCaptionStyle();
    if (mounted) setState(() {});
  }
  Future<void> setCaptionEdge(EntityId id) async {
    await sl<PlaybackPrefs>().setSubtitleOutlineType(id);
    await applyCaptionStyle();
    if (mounted) setState(() {});
  }
  Future<void> setCaptionBg(double opacity) async {
    await sl<PlaybackPrefs>().setSubtitleBgOpacity(opacity);
    await applyCaptionStyle();
    if (mounted) setState(() {});
  }
  Future<void> setCaptionFont(String font) async {
    await sl<PlaybackPrefs>().setSubtitleFont(font);
    await applyCaptionStyle();
    if (mounted) setState(() {});
  }
  Future<void> setCaptionPos(int pos) async {
    await sl<PlaybackPrefs>().setSubtitlePosition(pos);
    await applyCaptionStyle();
    if (mounted) setState(() {});
  }
  void setSpeed(double s) {
    setState(() {
      speed = s;
      speedMenuOpen = false;
    });
    teC?.setPlaybackSpeed(s);
    sl<TitlePrefsStore>().setSpeed(widget.sourceId, ShowUrl(resumeShowId), s);
    sl<PlaybackPrefs>().setDefaultSpeed(s);
    rootFocus.requestFocus();
  }
  void setVolume(int v) {
    sl<PlaybackPrefs>().setVolumeBoost(v);
    teC?.setVolumeBoost(v);
    if (mounted) setState(() {});
  }
  void openSpeedMenu() {
    setState(() {
      speedMenuOpen = true;
      menuOpen = false;
      menuStack.clear();
    });
    bumpMenuHide();
  }
  void closeSpeedMenu() {
    menuHideTimer?.cancel();
    stampOverlayClose();
    setState(() => speedMenuOpen = false);
    rootFocus.requestFocus();
  }
  Future<void> pickPreferredLanguage() async {
    final picked = await showSubtitleLanguagePicker(
      context,
      sl<PlaybackPrefs>().subtitlePreference,
    );
    if (picked == null) return;
    await sl<PlaybackPrefs>().setSubtitlePreference(picked);
    rememberSubChoice(picked);
    subApplied = false;
    await maybeApplySubPref();
    if (mounted) setState(() {});
  }
  /// Manual track pick that also remembers the choice for this show.
  void selectSub(TvExoController c, EntityId? id, String? language) {
    c.selectTextTrack(id);
    if (id == null) {
      rememberSubChoice('off');
      return;
    }
    final lang = languageOfSource(language ?? '');
    if (lang != null) rememberSubChoice(lang.iso1);
  }
  /// This show's remembered subtitle, or null. No memory here for
  /// peek/incognito; those sessions must not persist anything.
  String? get showSubChoice {
    final show = widget.showUrl;
    if (show == null || show.isEmpty) return null;
    return sl<TitlePrefsStore>().subtitleChoice(widget.sourceId, show);
  }
  void rememberSubChoice(String choice) {
    final show = widget.showUrl;
    if (show == null || show.isEmpty) return;
    if (!sl.isRegistered<TitlePrefsStore>()) return;
    unawaited(
      sl<TitlePrefsStore>().setSubtitleChoice(widget.sourceId, show, choice),
    );
  }
  Future<void> openSubtitleSearch() async {
    final query = widget.showTitle ?? '';
    if (sl<PlaybackPrefs>().subtitleApiKey.isEmpty) {
      toast('Add an OpenSubtitles API key in Settings to search.');
      return;
    }
    // Search in the user's preferred subtitle language when they've set one
    // (subtitlePreference is '' for Auto or 'off'); fall back to English.
    final pref = sl<PlaybackPrefs>().subtitlePreference;
    final lang = (pref.isEmpty || pref == 'off') ? 'en' : pref;
    List<SubtitleSearchResult> results;
    try {
      results = await SubtitleSearchService().search(query, language: lang);
    } on SubtitleSearchException catch (e) {
      toast(e.toString());
      return;
    } catch (_) {
      toast('Subtitle search failed.');
      return;
    }
    if (!mounted) return;
    if (results.isEmpty) {
      toast('No subtitles found.');
      return;
    }
    // Reuse the menu panel to present results. Close the track menu so there's
    // a single focused overlay (the results panel grabs focus on mount).
    menuHideTimer?.cancel(); // menu is going away — don't let it re-close
    setState(() {
      menuOpen = false;
      searchResults = results;
    });
  }
  Future<void> applySearchResult(SubtitleSearchResult r) async {
    setState(() => searchResults = null);
    rootFocus.requestFocus();
    try {
      final path = await SubtitleSearchService().download(r);
      final cfg = TvSubtitleConfig(
        url: WebUrl(path),
        lang: r.language,
        label: r.name,
        mime: subtitleMime(r.format, url: WebUrl(path)),
      );
      subDownloads.add(cfg);
      final src = activeSource;
      if (src != null) {
        await open(
          src,
          seekToMs: teC?.position.value ?? 0,
          keepDownloads: true,
        );
      }
    } catch (_) {
      toast('Could not download subtitle.');
    }
  }
  void toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
  void openMenu() {
    setState(() {
      menuOpen = true;
      menuStack.clear();
      speedMenuOpen = false;
    });
    bumpMenuHide();
  }
  /// Open the settings panel straight on [page] (green = subtitles,
  /// yellow = quality). Replaces any drill-in stack so Back from the
  /// colour-key page returns to the player, not to a stale submenu.
  void openMenuAt(TvSettingsPage page) {
    setState(() {
      menuOpen = true;
      menuStack
        ..clear()
        ..add(page);
      speedMenuOpen = false;
    });
    bumpMenuHide();
  }
  /// Colour/media remote keys. Returns true when the key was consumed.
  /// Media transport works even with the settings panel open (pause while
  /// picking subtitles); colour keys switch the open panel page. Other
  /// overlays (episodes/search/up-next/speed) keep owning the remote.
  bool handleRemoteAction(KeyEvent e) {
    final action = tvRemoteActionFor(e.logicalKey);
    if (action == null) return false;
    if (!tvRemoteActionAccepts(action, e)) {
      // Swallow the up of a consumed press so it cannot fall through to
      // the screen below; repeats of one-shot actions stay ignored.
      return e is KeyUpEvent;
    }
    return performRemoteAction(action);
  }

  /// Executes a classified colour/media action, from either the Flutter
  /// logical-key path above or the native keycode bridge
  /// (tv_native_key_bridge.dart) for presses Flutter never delivers.
  /// Returns false when an overlay owns the remote; the native bridge
  /// swallows that press instead of letting it fall through.
  bool performRemoteAction(TvRemoteAction action) {
    if (speedMenuOpen ||
        episodesOpen ||
        searchResults != null ||
        upNextCountdown != null) {
      return false;
    }
    // Episode jumps must not fire from under the settings panel; the
    // panel owns navigation until it closes. Transport/seek stay live.
    if (menuOpen &&
        (action == TvRemoteAction.nextEpisode ||
            action == TvRemoteAction.previousEpisode)) {
      return false;
    }
    bumpControls();
    switch (action) {
      case TvRemoteAction.toggleDanmaku:
        // No danmaku surface in this checkout yet; say so instead of
        // silently eating the red button. The mapping is ready for the
        // danmaku round to hook its toggle here.
        toast('Danmaku is not available yet.');
      case TvRemoteAction.openSubtitles:
        openMenuAt(TvSettingsPage.subs);
      case TvRemoteAction.openQuality:
        openMenuAt(TvSettingsPage.quality);
      case TvRemoteAction.openAudio:
        openMenuAt(TvSettingsPage.audio);
      case TvRemoteAction.play:
        teC?.play();
      case TvRemoteAction.pause:
        teC?.pause();
      case TvRemoteAction.playPause:
        togglePlay();
      case TvRemoteAction.stop:
        // Stop = pause and show controls; never exit on a stray press.
        teC?.pause();
      case TvRemoteAction.fastForward:
        seekBy(10000);
      case TvRemoteAction.rewind:
        seekBy(-10000);
      case TvRemoteAction.nextEpisode:
        teNext();
      case TvRemoteAction.previousEpisode:
        prev();
      default:
        break;
    }
    return true;
  }
  /// (Re)start the menu inactivity timer — reset on every menu interaction so
  /// it only auto-closes when the user has stopped navigating it.
  void bumpMenuHide() {
    menuHideTimer?.cancel();
    menuHideTimer = Timer(const Duration(seconds: 15), () {
      if (!mounted) return;
      if (menuOpen) {
        closeMenu();
      } else if (speedMenuOpen) {
        closeSpeedMenu();
      }
    });
  }
  void closeMenu() {
    menuHideTimer?.cancel();
    stampOverlayClose();
    setState(() {
      menuOpen = false;
      menuStack.clear();
    });
    rootFocus.requestFocus(); // hand D-pad back to the player controls
  }
  // ── Netflix control button row + episode picker ─────────────────────────────

  /// Drop D-pad focus into the control button row (from the root). The row
  /// stays visible while focused (see [bumpControls]).
  void enterControlRow() {
    bumpControls();
    setState(() => controlRowFocused = true);
    rowFocusNodes.first.requestFocus();
  }
  /// Hand focus back to the player root — OK=play/pause, ◀▶=seek again.
  void exitControlRow() {
    setState(() => controlRowFocused = false);
    rootFocus.requestFocus();
    bumpControls();
  }
  void openEpisodes() {
    setState(() {
      episodesOpen = true;
      teEpisodeRangeIndex = episodeRangeIndex(teIndex);
    });
    // Move focus into the picker once it's mounted (autofocus can't steal it
    // from the root); the current episode is the autofocus target in the scope.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && episodesOpen) episodesScope.requestFocus();
    });
  }
  void closeEpisodes() {
    if (!episodesOpen) return;
    stampOverlayClose();
    setState(() => episodesOpen = false);
    rootFocus.requestFocus();
  }
  void playEpisodeAt(int i) {
    if (i < 0 || i >= teEpisodes.length) {
      closeEpisodes();
      return;
    }
    if (i != teIndex) {
      setState(() => teIndex = i);
      loadEpisode();
    }
    closeEpisodes();
  }
  void onTracksChanged() {
    maybeApplySubPref();
    if (menuOpen && mounted) setState(() {});
  }
  Future<void> maybeApplySubPref() async {
    final c = teC;
    if (c == null || subApplied) return;
    final tracks = c.textTracks.value;
    if (tracks.isEmpty && c.duration.value <= 0) return; // not ready yet
    subApplied = true;
    // This show's pick beats the global preference; no memory → global.
    final pref = showSubChoice ?? sl<PlaybackPrefs>().subtitlePreference;
    final d = decideSubtitle(textTracks: tracks, pref: pref);
    switch (d.action) {
      case TvSubAction.off:
        c.selectTextTrack(null);
        break;
      case TvSubAction.auto:
        break; // leave ExoPlayer's default
      case TvSubAction.select:
        c.selectTextTrack(d.track!.id);
        break;
      case TvSubAction.download:
        if (!subDownloadTried && sl<PlaybackPrefs>().autoDownloadSubtitles) {
          await downloadAndAttach(d.language!);
        }
        break;
    }
  }
  Future<void> downloadAndAttach(Language lang) async {
    subDownloadTried = true;
    try {
      final results = await SubtitleDownloadService().find(
        title: widget.showTitle,
        iso2: lang.iso2,
        iso1: lang.iso1,
      );
      if (results.isEmpty || !mounted) return;
      final r = results.first;
      subDownloads.add(
        TvSubtitleConfig(
          url: r.url,
          lang: lang.iso1,
          label: lang.name,
          mime: subtitleMime(null, url: r.url),
        ),
      );
      // Re-open the current source with the added subtitle, keeping position
      // AND the download list (keepDownloads: true). Then re-arm the pref pass
      // so the now-present downloaded track gets selected on the next
      // onTracksChanged (the subDownloadTried guard prevents a re-download loop).
      final src = activeSource;
      if (src != null) {
        await open(
          src,
          seekToMs: teC?.position.value ?? 0,
          keepDownloads: true,
        );
        subApplied = false;
      }
    } catch (e) {
      ErrorReporting.warning('exo key action failed: $e', context: 'player');
    }
  }
  void maybeSaveProgress() {
    final c = teC;
    final ep = teEp;
    if (c == null || ep == null || c.duration.value <= 0) return;
    final pos = c.position.value;
    if ((pos - lastSavedMs).abs() < 5000) return; // throttle: every 5s
    lastSavedMs = pos;
    if (widget.pollSources != null &&
        pos >= c.duration.value * .85 &&
        teIndex + 1 < teEpisodes.length) {
      unawaited(
        sourceLookup.prefetch(
          WebUrl(tvEpisodeUrl(teEpisodes[teIndex + 1].url, teCategory)),
          teCategory,
        ),
      );
    }
    widget.resume.save(
      widget.sourceId,
      resumeShowId,
      EpisodeId(ep.id),
      Duration(milliseconds: pos),
      Duration(milliseconds: c.duration.value),
    );
    saveHistory();
  }
  /// Records the current episode into Continue Watching (mirrors the phone
  /// player's WatchHistory write). Without this, ExoPlayer-played titles never
  /// appear in the Continue Watching rail. [flush] forces the throttled cloud
  /// push on close.
  void saveHistory({bool flush = false}) {
    final c = teC;
    final ep = teEp;
    if (c == null || ep == null || c.duration.value <= 0) return;
    sl<WatchHistory>().save(
      HistoryEntry(
        sourceId: widget.sourceId,
        showId: ShowId(widget.showUrl ?? widget.sourceId),
        showTitle: (widget.showTitle ?? ''),
        cover: widget.cover,
        coverHeaders: widget.coverHeaders,
        showUrl: ShowUrl(widget.showUrl ?? ''),
        category: teCategory,
        episodeId: EpisodeId(ep.id),
        episodeNumber: ep.number,
        episodeUrl: EpisodeUrl(ep.url),
        position: Duration(milliseconds: c.position.value),
        duration: Duration(milliseconds: c.duration.value),
        updatedAt: DateTime.now().millisecondsSinceEpoch,
        malId: widget.malId,
      ),
      flush: flush,
    );
  }
  void onEnded() {
    if (teC?.ended.value != true) return;
    maybeScrobble(force: true);
    if (teIndex >= teEpisodes.length - 1) return;
    if (sl<PlaybackPrefs>().autoplayNext) {
      startUpNext();
    }
  }
  void startUpNext() {
    upNextCountdown = 5;
    if (mounted) setState(() {});
    // Move focus onto the card so OK=play-now / Back=cancel work.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && upNextCountdown != null) upNextFocus.requestFocus();
    });
    upNextTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      final next = (upNextCountdown ?? 1) - 1;
      if (next <= 0) {
        t.cancel();
        cancelUpNext();
        teNext(auto: true);
      } else {
        setState(() => upNextCountdown = next);
      }
    });
  }
  void cancelUpNext() {
    upNextTimer?.cancel();
    upNextTimer = null;
    stampOverlayClose();
    if (mounted) setState(() => upNextCountdown = null);
    rootFocus.requestFocus(); // hand D-pad back to the player
  }
  /// Whether there is a next episode worth offering — the same question
  /// [teNext] answers, asked without doing it. An episode the catalogue lists
  /// but no source has yet (an airing show's next one) is not one.
  bool get hasPlayableNext =>
      nextAutoplayIndex(
        currentIndex: teIndex,
        episodes: teEpisodes,
        fillerEps: teFillerEps.value,
        autoSkipFiller: sl<PlaybackPrefs>().autoSkipFiller,
      ) !=
      null;
  /// Advance to the next episode. When auto-skip filler is on, jumps past
  /// consecutive fillers for both up-next and the Next button.
  void teNext({bool auto = false}) {
    final target = nextAutoplayIndex(
      currentIndex: teIndex,
      episodes: teEpisodes,
      fillerEps: teFillerEps.value,
      autoSkipFiller: sl<PlaybackPrefs>().autoSkipFiller,
    );
    if (target == null) return;
    setState(() => teIndex = target);
    loadEpisode();
  }
  void prev() {
    if (teIndex <= 0) return;
    setState(() => teIndex--);
    loadEpisode();
  }
  void togglePlay() {
    final c = teC;
    if (c == null) return;
    c.playing.value ? c.pause() : c.play();
  }
  void seekBy(int deltaMs) {
    final c = teC;
    if (c == null) return;
    final target = (c.position.value + deltaMs).clamp(
      0,
      c.duration.value == 0 ? 1 << 31 : c.duration.value,
    );
    c.seek(target);
  }
  KeyEventResult onKey(FocusNode _, KeyEvent e) {
    final k = e.logicalKey;
    if (handleRemoteAction(e)) {
      return KeyEventResult.handled;
    }
    // While an overlay (menu / online search / up-next) is up, it owns the
    // D-pad: let its focused widget + traversal handle keys, don't eat them.
    if (menuOpen ||
        speedMenuOpen ||
        episodesOpen ||
        searchResults != null ||
        upNextCountdown != null) {
      if (holdingSpeed) {
        endHoldSpeed(); // don't leave 2× stuck if a menu opens
      }
      return KeyEventResult.ignored;
    }
    // Back / Escape: hide the controls first, then exit. Handled HERE (before any
    // bumpControls) so a Back delivered as a key event can't re-show the
    // controls and trap the user in the player — that was the "can't exit" bug.
    if (backKeys.contains(k)) {
      // One press = one action. Non-exit actions run on the DOWN; the EXIT pop
      // is deferred to the UP — if the DOWN popped, the UP of the same press
      // would land on the screen BELOW and pop that too (player + detail gone
      // in one press). Every phase returns handled so nothing falls through to
      // the system as a second (route-pop) back action.
      if (e is KeyDownEvent) {
        backPressConsumed = true;
        if (!justClosedOverlay && controlsVisible) {
          controlsHideTimer?.cancel();
          setState(() => controlsVisible = false);
        } else if (!justClosedOverlay) {
          backPressConsumed = false; // nothing to do now → exit on the UP
        }
        return KeyEventResult.handled;
      }
      if (e is KeyUpEvent && !backPressConsumed) {
        backPressConsumed = true;
        if (mounted) Navigator.of(context).maybePop();
      }
      return KeyEventResult.handled;
    }
    // Center OK: a tap plays/pauses, a HOLD runs temporary 2× (YouTube-style).
    // The toggle is deferred to key-up so holding speeds up instead of pausing;
    // a hold is detected by the key-repeat that only a held button emits.
    if (okKeys.contains(k)) {
      if (e is KeyDownEvent) {
        bumpControls();
        return KeyEventResult.handled;
      }
      if (e is KeyRepeatEvent) {
        startHoldSpeed();
        return KeyEventResult.handled;
      }
      if (e is KeyUpEvent) {
        holdingSpeed ? endHoldSpeed() : togglePlay();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    bumpControls(); // any input reveals the controls + resets the hide timer
    if (k == LogicalKeyboardKey.arrowRight) {
      seekBy(10000);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowLeft) {
      seekBy(-10000);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.mediaTrackNext) {
      teNext();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.mediaTrackPrevious) {
      prev();
      return KeyEventResult.handled;
    }
    // ▼ drops focus into the Netflix control button row; ▲ / context-menu jump
    // straight to the Audio & Subtitles menu (quick access preserved).
    if (k == LogicalKeyboardKey.arrowDown) {
      enterControlRow();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.contextMenu ||
        k == LogicalKeyboardKey.arrowUp) {
      openMenu();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }
  /// Center OK held → play at 2× until released (mirrors YouTube's hold-to-2×
  /// and the phone player's long-press). Drives the controller directly so the
  /// boost is never persisted as the user's chosen speed.
  void startHoldSpeed() {
    if (holdingSpeed) return;
    holdingSpeed = true;
    bumpControls();
    teC?.setPlaybackSpeed(2.0);
  }
  void endHoldSpeed() {
    if (!holdingSpeed) return;
    holdingSpeed = false;
    teC?.setPlaybackSpeed(speed); // back to the user's chosen speed
    bumpControls();
  }
}
