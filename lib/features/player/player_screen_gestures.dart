// God-file ronde 4: bagian dari PlayerScreenState yang diekstrak jadi library
// terpisah (extension), tanpa perubahan perilaku.
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/ui/haptics.dart';
import 'package:flutter_volume_controller/flutter_volume_controller.dart';
import 'package:screen_brightness/screen_brightness.dart';
import '../../core/di/injector.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/models/episode_title.dart';
import '../../core/playback/skip_service.dart';
import '../../core/app_mode.dart';
import '../../core/ui/ios_edge_policy.dart';
import 'gesture_math.dart';
import 'next_up_helpers.dart';
import 'next_up_pill.dart';
import 'player_controller.dart';
import 'watch_page_motion.dart';
import 'player_controls_config.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'player_screen.dart';

extension PlayerScreenStateGestures on PlayerScreenState {
  /// Double-tap one side to seek; rapid taps accumulate (−10s, −20s, −30s…)
  /// and the indicator shows on that side, YouTube-style.
  void accumSeek(int dir) {
    if (locked) return; // the lock used to hide controls, not stop seeks
    AppHaptics.light(); // tactile tick on each seek tap
    if (seekSide != dir) {
      // Direction flipped mid-burst: commit whatever was pending the old way
      // first, then start a fresh count on the new side.
      flushPendingSeek();
      seekAccum = 0;
    }
    seekSide = dir;
    seekAccum += seekSeconds;
    pendingSeek += dir * seekSeconds;
    seekTick++; // re-key the indicator so its slide/fade replays each tap
    seekLabelTimer?.cancel();
    setState(() {}); // the indicator updates instantly for immediate feedback
    // Debounce the real jump: only seek once tapping settles, so rapid taps are
    // one smooth jump instead of a re-buffer per tap.
    seekDebounceTimer?.cancel();
    seekDebounceTimer = Timer(
      const Duration(milliseconds: 350),
      flushPendingSeek,
    );
    seekLabelTimer = Timer(const Duration(milliseconds: 800), () {
      if (mounted) {
        setState(() {
          seekSide = 0;
          seekAccum = 0;
        });
      }
    });
    // Don't pop the full controls on a double-tap seek — show only the seek
    // indicator so the video/subtitles stay unobstructed (YouTube-style). Keep
    // the controls alive only if they were already showing.
    if (psControlsVisible) scheduleHide();
  }
  /// Apply the accumulated (debounced) double-tap seek as a single jump.
  void flushPendingSeek() {
    seekDebounceTimer?.cancel();
    if (pendingSeek != 0) {
      psC.seekBy(Duration(seconds: pendingSeek));
      pendingSeek = 0;
    }
  }
  // ── Gestures ────────────────────────────────────────────────────────────

  /// Double-tap a side zone to seek. dir −1 = left/rewind, +1 = right/forward.
  void seekZone(int dir) => accumSeek(dir);
  /// The same at the bottom, asked of the device rather than guessed: the home
  /// bar is a different height across phones, and in landscape it is not where
  /// a portrait guess would put it. Floored so a device reporting nothing
  /// still leaves a band.
  double bottomBand(BuildContext context) {
    final system = MediaQuery.systemGestureInsetsOf(context).bottom;
    return system > 24 ? system : 24;
  }

  /// The same at the left, for iOS swipe-back (UR16): the drag layer
  /// leaves this band to the route so an edge swipe goes back instead of
  /// swipe-seeking, mirroring the top/bottom system bands. Zero off iOS.
  double swipeBackBand(BuildContext context) => swipeBackReservedWidth(
    platform: Theme.of(context).platform,
    systemGestureLeft: MediaQuery.systemGestureInsetsOf(context).left,
  );
  // The center of landscape video is reserved for returning to the watch page.
  // The sides adjust brightness and volume. Each drag seeds from the current value, then
  // tracks finger movement; a swipe across ~70% of the height covers 0→100%.
  void onVDragDown(DragDownDetails d) {
    final width = MediaQuery.sizeOf(context).width;
    final x = d.localPosition.dx;
    if (watchPageEnabled &&
        MediaQuery.orientationOf(context) == Orientation.landscape &&
        x >= width / 3 &&
        x <= width * 2 / 3) {
      fullscreenExitStartY = pinching ? double.infinity : d.globalPosition.dy;
    } else {
      fullscreenExitStartY = null;
    }
  }
  Future<void> onVDragStart(DragStartDetails d) async {
    dragGestureActive = false;
    if (fullscreenExitStartY != null) return;
    dragIsBrightness = dragIsBrightnessSide(
      x: d.localPosition.dx,
      width: MediaQuery.of(context).size.width,
      swapSides: gestureSwapSides,
    );
    if (!verticalGestureAllowed(
      masterEnabled: gesturesEnabled,
      brightnessEnabled: brightnessGestureEnabled,
      volumeEnabled: volumeGestureEnabled,
      isBrightness: dragIsBrightness,
      locked: locked,
    )) {
      return;
    }
    dragGestureActive = true;
    lastHudPct = -1; // fresh swipe → don't tick on the first sample
    if (dragIsBrightness) {
      try {
        dragValue = await ScreenBrightness.instance.application;
      } catch (_) {
        dragValue = 0.5;
      }
    } else {
      // CloudStream-style: the 0–200% slider maps 0–100% to the REAL system
      // volume and 100–200% to mpv's software boost. Seed from whichever is
      // active so the drag continues from the current level (1.0 = 200%).
      final boost =
          sl<PlaybackPrefs>().volumeBoost; // 100..200 (100 = no boost)
      final double combined = boost > 100
          ? boost /
                100.0 // boosted → 1..2
          : (await FlutterVolumeController.getVolume()) ?? 0.5; // system → 0..1
      dragValue = (combined / 2).clamp(0.0, 1.0);
    }
  }
  void onVDragUpdate(DragUpdateDetails d) {
    final start = fullscreenExitStartY;
    if (start != null) {
      final distance = d.globalPosition.dy - start;
      fullscreenRotationPull.value = distance > 0 ? distance : 0;
      return;
    }
    if (!dragGestureActive || pinching) return;
    final h = MediaQuery.of(context).size.height;
    // Drag up (negative delta) increases the value.
    dragValue =
        (dragValue +
                slideDeltaScaled(
                  -d.primaryDelta!,
                  h,
                  dragIsBrightness
                      ? brightnessSlideHeights
                      : volumeSlideHeights,
                  gestureSensitivity,
                ))
            .clamp(0.0, 1.0);
    if (dragIsBrightness) {
      ScreenBrightness.instance
          .setApplicationScreenBrightness(dragValue)
          .catchError((_) {});
    } else {
      // 0–200% slider: 0–100% drives the REAL system volume; >100% pins the
      // system at max and adds mpv's software gain (CloudStream's model).
      final combined = (dragValue * 2).clamp(0.0, 2.0); // 0..2
      FlutterVolumeController.setVolume(combined.clamp(0.0, 1.0));
      final boost = combined <= 1.0 ? 100 : (combined * 100).round();
      if (boost != sl<PlaybackPrefs>().volumeBoost) psC.setVolumeBoost(boost);
    }
    // Haptic tick when the value crosses a landmark (min / system-max / boost).
    final pct = ((dragIsBrightness ? 1 : 2) * dragValue * 100).round();
    if (lastHudPct >= 0) {
      for (final b
          in (dragIsBrightness ? const [0, 100] : const [0, 100, 200])) {
        if ((lastHudPct - b) * (pct - b) <= 0 && lastHudPct != pct) {
          AppHaptics.selection();
          break;
        }
      }
    }
    lastHudPct = pct;
    setState(() {
      hudVisible = true;
      hudValue = dragValue;
      hudIsBrightness = dragIsBrightness;
    });
  }
  void onVDragEnd(DragEndDetails d) {
    final start = fullscreenExitStartY;
    fullscreenExitStartY = null;
    fullscreenRotationPull.value = 0;
    if (start != null) {
      if (d.globalPosition.dy - start >= watchPageRotationSwipeDistance) {
        enterWatchPage();
      }
      return;
    }
    if (!dragGestureActive) return;
    dragGestureActive = false;
    hudTimer?.cancel();
    hudTimer = Timer(const Duration(milliseconds: 500), () {
      if (mounted) setState(() => hudVisible = false);
    });
  }
  // Horizontal swipe across the surface scrubs the position; a time bubble shows
  // the target while dragging, and the seek commits on release.
  void onHDragStart(DragStartDetails d) {
    if (!swipeSeekEnabled || locked) return;
    if (psDuration <= Duration.zero) return; // can't scrub without a duration
    hSeekStart = psC.player.state.position;
    hSeekTarget = hSeekStart;
    setState(() => hSeeking = true);
  }
  void onHDragUpdate(DragUpdateDetails d) {
    if (!hSeeking || pinching) return;
    final w = MediaQuery.of(context).size.width;
    // Full width is a minute or a few (see gesture_math.dart), so a swipe is a
    // fine move; the seek bar is for long jumps.
    final deltaMs = scrubDeltaMsScaled(
      d.primaryDelta!,
      w,
      psDuration.inMilliseconds,
      gestureSensitivity,
    );
    var t = hSeekTarget.inMilliseconds + deltaMs;
    t = t.clamp(0, psDuration.inMilliseconds);
    setState(() => hSeekTarget = Duration(milliseconds: t));
  }
  void onHDragEnd(DragEndDetails d) {
    if (!hSeeking) return;
    psC.seekTo(hSeekTarget);
    setState(() => hSeeking = false);
    bumpControls();
  }
  // ── Pinch-to-zoom — raw-pointer driven so it never fights the 1-finger
  // gestures above. Two fingers down → start; their spread sets the zoom and
  // their midpoint pans; releasing a finger ends it (snapping back to fit when
  // near 1×). The video is scaled by [psZoom]/[zoomPan] in build(). ──────────
  void psOnPointerDown(PointerDownEvent e) {
    pointers[e.pointer] = e.position;
    if (pointers.length > 1 && fullscreenExitStartY != null) {
      fullscreenExitStartY = double.infinity;
      fullscreenRotationPull.value = 0;
    }
    if (pointers.length == 2 && !locked) startPinch();
  }
  void psOnPointerMove(PointerMoveEvent e) {
    if (!pointers.containsKey(e.pointer)) return;
    pointers[e.pointer] = e.position;
    if (pinching && pointers.length >= 2) updatePinch();
  }
  void psOnPointerUp(PointerEvent e) {
    pointers.remove(e.pointer);
    if (pointers.length < 2 && pinching) endPinch();
  }
  void startPinch() {
    final p = pointers.values.toList();
    pinchBaseDist = (p[0] - p[1]).distance;
    pinchBaseFocal = Offset((p[0].dx + p[1].dx) / 2, (p[0].dy + p[1].dy) / 2);
    pinchBaseZoom = psZoom;
    pinchBasePan = zoomPan;
    setState(() {
      pinching = true;
      hSeeking = false; // cancel any 1-finger scrub the first finger started
      hudVisible = false; // and any brightness/volume HUD
    });
  }
  void updatePinch() {
    if (pinchBaseDist <= 0) return;
    final p = pointers.values.toList();
    final dist = (p[0] - p[1]).distance;
    final focal = Offset((p[0].dx + p[1].dx) / 2, (p[0].dy + p[1].dy) / 2);
    final z = (pinchBaseZoom * dist / pinchBaseDist).clamp(1.0, 4.0);
    setState(() {
      psZoom = z;
      zoomPan = clampPan(pinchBasePan + (focal - pinchBaseFocal), z);
    });
  }
  void endPinch() {
    setState(() {
      pinching = false;
      if (psZoom < 1.08) {
        // pinched back near fit → snap cleanly to 1× and recentre
        psZoom = 1.0;
        zoomPan = Offset.zero;
      }
    });
  }
  /// Keep the panned, zoomed video from sliding past its own edges.
  Offset clampPan(Offset pan, double zoom) {
    final size = MediaQuery.of(context).size;
    final maxX = (zoom - 1) * size.width / 2;
    final maxY = (zoom - 1) * size.height / 2;
    return Offset(
      pan.dx.clamp(-maxX, maxX).toDouble(),
      pan.dy.clamp(-maxY, maxY).toDouble(),
    );
  }
  // ── Lock / zoom / up-next ─────────────────────────────────────────────────

  /// The user's control arrangement, re-read each build so a change made in
  /// Settings is live the moment you come back to the player.
  PlayerControlsConfig get psBarConfig {
    final p = sl<PlaybackPrefs>();
    return PlayerControlsConfig(
      top: p.playerBarTop ?? PlayerControlsConfig.defaultTop,
      left: p.playerBarLeft ?? PlayerControlsConfig.defaultLeft,
      right: p.playerBarRight ?? PlayerControlsConfig.defaultRight,
    ).sanitised();
  }
  /// Settings, from the top bar. Pushed over the player rather than replacing
  /// it, so the session, position and resolved source survive — coming back
  /// picks up exactly where it left off.
  ///
  /// Playback is paused on the way in: the video is hidden behind the route,
  /// and audio carrying on under a settings list reads as a bug. It resumes
  /// on return only if it was actually playing when you left.
  Future<void> openSettings() async {
    final wasPlaying = psC.player.state.playing;
    if (wasPlaying) psC.togglePlay();
    // Settings is built for portrait, but the player pins landscape and hides
    // the system bars — leaving that in place renders it sideways with no
    // status bar. Hand both back for the trip, then take them again on return.
    await SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    if (!mounted) return;
    await Navigator.of(
      context,
    ).pushSettingsPlain<void>();
    if (!mounted) return;
    // Back to whichever orientation you were watching in — not landscape by
    // default, or a portrait session would end up sideways after a settings trip.
    await lockOrientation();
    applyPlayerSystemUi();
    if (!mounted) return;
    if (wasPlaying && !psC.player.state.playing) psC.togglePlay();
    bumpControls();
  }
  void toggleLock() {
    setState(() {
      locked = !locked;
      if (locked) {
        psControlsVisible = false;
      } else {
        psControlsVisible = true;
        scheduleHide();
      }
    });
  }
  void cycleFit() {
    setState(() => fitIndex = (fitIndex + 1) % PlayerScreenState.fits.length);
    bumpControls(); // the top-bar zoom label reflects the new mode
  }
  /// A manual skip action for the detected segment at [pos].
  Widget? skipButtonFor(Duration pos, {required bool controlsVisible}) {
    if (!skipIntroEnabled) return null;
    for (final iv in psC.currentSkips) {
      // Hide a beat before the interval ends so it doesn't flicker at the edge.
      if (pos >= iv.start && pos < iv.end - const Duration(seconds: 1)) {
        return PlayerSegmentSkipButton(
          key: ValueKey((psC.state.currentIndex, iv.start, iv.type)),
          label: skipLabel(iv.type),
          controlsVisible: controlsVisible,
          onTap: () {
            psC.seekTo(iv.end);
            bumpControls();
          },
        );
      }
    }
    return null;
  }
  /// Re-reads the Skip Intro / MegaSkip prefs after the phone remote changed
  /// them on this TV, so the skip pill and MegaSkip button follow at once.
  void reloadSkipPrefs() {
    final p = sl<PlaybackPrefs>();
    setState(() {
      skipIntroEnabled = p.skipIntro;
      psMegaSkipEnabled = p.megaSkip;
      psMegaSkipSeconds = p.megaSkipSeconds;
    });
  }
  /// MegaSkip: jump forward by the configured seconds (clamped to the end) and
  /// flash a brief "+Ns" indicator (Aniyomi-style). Independent of the accurate
  /// AniSkip OP/ED skip above.
  void megaSkip() {
    psC.seekBy(Duration(seconds: psMegaSkipSeconds));
    bumpControls();
    megaFlashTimer?.cancel();
    setState(() => megaFlash = true);
    megaFlashTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => megaFlash = false);
    });
  }
  Future<void> captureScreenshot() async {
    // Instant camera-flash feedback. It's a Flutter overlay (not in the mpv
    // frame), so it never corrupts the captured image.
    setState(() => flashing = true);
    Future.delayed(const Duration(milliseconds: 130), () {
      if (mounted) setState(() => flashing = false);
    });
    await psC.captureScreenshot(); // saves to gallery + toasts the result
    bumpControls();
  }
  void onEpisodeComplete() {
    // Sleep timer set to "end of episode" — stop here instead of advancing.
    if (sleepEndOfEpisode) {
      psC.player.pause();
      setState(() {
        psSleepActive = false;
        sleepEndOfEpisode = false;
      });
      if (sleepCloseApp) SystemNavigator.pop(); // exit the app
      return;
    }
    if (!psC.hasPlayableNext) return;
    if (!sl<PlaybackPrefs>().autoplayNext) return;
    if (pillShown) return; // the pill is already counting down to the same switch
    upNextTimer?.cancel();
    setState(() {
      upNext = true;
      upNextLeft = 5;
      psControlsVisible = false;
    });
    upNextTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => upNextLeft -= 1);
      if (upNextLeft <= 0) {
        t.cancel();
        playUpNext();
      }
    });
  }
  /// Position tick: show the pill when the credits start, hide it when the
  /// user seeks back before them or the episode changes.
  void syncNextUpPill(Duration pos) {
    if (!mounted || !ready) return;
    final index = psC.state.currentIndex;
    if (pillShown) {
      if (pillIndex != index) {
        hideNextUpPill();
        return;
      }
      final trigger = pillTrigger();
      if (!pillManual &&
          trigger != null &&
          pos.inMilliseconds + 3000 < trigger) {
        hideNextUpPill();
      }
      return;
    }
    if (pillDismissedIndex == index || upNext || locked) return;
    final prefs = sl<PlaybackPrefs>();
    if (!prefs.showNextEpisodePopup || !prefs.autoplayNext) return;
    if (sl<AppMode>().isTv || sleepEndOfEpisode || !psC.hasPlayableNext) return;
    if (!psC.player.state.playing) return;
    final trigger = pillTrigger();
    if (trigger == null || pos.inMilliseconds < trigger) return;
    showNextUpPill(index);
  }
  int? pillTrigger() => nextUpTriggerMs(
    skips: psC.currentSkips,
    durationMs: psC.player.state.duration.inMilliseconds,
    countdownSeconds: sl<PlaybackPrefs>().nextEpisodeCountdownSeconds,
  );
  void showNextUpPill(int index, {bool manual = false}) {
    pillIndex = index;
    pillManual = manual;
    pillTotalMs = sl<PlaybackPrefs>().nextEpisodeCountdownSeconds * 1000;
    pillEndAtMs = DateTime.now().millisecondsSinceEpoch + pillTotalMs;
    pillRemainingMs.value = pillTotalMs;
    setState(() => pillShown = true);
    pillTimer?.cancel();
    pillTimer = Timer.periodic(const Duration(milliseconds: 100), (t) {
      if (!mounted || !pillShown) {
        t.cancel();
        return;
      }
      // Another episode was opened (Next, Previous, the list), or the sleep
      // timer is set to stop here: this card no longer applies.
      if (pillIndex != psC.state.currentIndex || sleepEndOfEpisode) {
        hideNextUpPill();
        return;
      }
      // Paused, locked or buffering: the countdown waits instead of running out.
      if (!pillManual && (locked || !psC.player.state.playing)) {
        pillEndAtMs += 100;
        return;
      }
      final left = pillEndAtMs - DateTime.now().millisecondsSinceEpoch;
      pillRemainingMs.value = left < 0 ? 0 : left;
      if (left <= 0) {
        t.cancel();
        playFromPill();
      }
    });
  }
  void hideNextUpPill() {
    pillTimer?.cancel();
    pillManual = false;
    if (pillShown && mounted) setState(() => pillShown = false);
  }
  void playFromPill() {
    final stale = pillIndex != psC.state.currentIndex;
    hideNextUpPill();
    if (stale) return;
    psC.playNext(auto: true); // same switch as the Up next card and Next button
  }
  void dismissNextUpPill() {
    if (!pillManual) pillDismissedIndex = pillIndex;
    hideNextUpPill();
  }
  Widget buildNextUpPill() {
    // The episode playNext will actually open (it skips filler when asked to).
    final nextIdx = upNextIndex() ?? psC.state.currentIndex + 1;
    final next = nextIdx < psC.episodes.length ? psC.episodes[nextIdx] : null;
    final l10n = context.l10n;
    final epNum = next != null
        ? (episodeNumberInt(next) ?? (nextIdx + 1))
        : (nextIdx + 1);
    final prefix = l10n.nextUpEpisodePrefix('$epNum');
    final name = next == null
        ? ''
        : cleanNextEpisodeTitleText(
            episode: next,
            index: nextIdx,
            showTitle: widget.showTitle,
          );
    final thumb = (next?.thumbnail?.trim().isNotEmpty ?? false)
        ? next!.thumbnail!.trim()
        : (widget.cover ?? '');
    return NextUpPill(
      remainingMs: pillRemainingMs,
      totalMs: pillTotalMs,
      header: l10n.nextUpHeader,
      title: name.isEmpty ? prefix : '$prefix · $name',
      thumbUrl: ImageUrl(thumb),
      thumbHeaders: widget.coverHeaders,
      onPlay: playFromPill,
      onDismiss: dismissNextUpPill,
    );
  }
  /// Full-screen layout: bottom-left, above the control bar when it is up.
  Widget buildNextUpPillFullscreen() => Positioned(
    left: 16,
    bottom: psControlsVisible ? 110 : 24,
    child: SafeArea(child: buildNextUpPill()),
  );
  /// Next button: with the Up Next card on, it opens the card first and plays
  /// when its countdown ends (or Play is tapped); otherwise it skips at once.
  void onNextTap() {
    if (upNext) {
      // The older 5s "Up next" countdown is running: Next means now.
      playUpNext();
      return;
    }
    if (pillShown) {
      // A card the credits opened: Next means "now". A card Next opened is
      // already on its way, so a second tap does nothing.
      if (!pillManual) psC.playNext();
      return;
    }
    final prefs = sl<PlaybackPrefs>();
    if (!prefs.showNextEpisodePopup ||
        sl<AppMode>().isTv ||
        sleepEndOfEpisode ||
        locked ||
        !psC.hasPlayableNext) {
      psC.playNext();
      return;
    }
    psC.prefetchNextNow();
    showNextUpPill(psC.state.currentIndex, manual: true);
  }
  void playUpNext() {
    upNextTimer?.cancel();
    setState(() => upNext = false);
    psC.playNext(auto: true); // binge / Next both honour "Auto-skip filler"
  }
  void dismissUpNext() {
    upNextTimer?.cancel();
    setState(() => upNext = false);
  }
}
