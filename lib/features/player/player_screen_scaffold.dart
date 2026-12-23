// God-file ronde 4: scaffold player diekstrak jadi library terpisah
// (extension), tanpa perubahan perilaku.
// God-file ronde 4: bagian dari PlayerScreenState yang diekstrak jadi library
// terpisah (extension), tanpa perubahan perilaku.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:media_kit_video/media_kit_video.dart';
import '../../core/di/injector.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/skip_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/cast/cast_controller.dart';
import '../watch_together/ui/room_panel.dart';
import '../../core/app_mode.dart';
import 'player_controller.dart';
import 'watch_page_motion.dart';
import 'player_tv_controls.dart';
import 'player_screen.dart';
import 'player_cast_panel.dart';
import 'player_overlays.dart';
import 'player_controls_overlay.dart';
import 'player_controls_widgets.dart';
import 'player_state_overlay.dart';

extension PlayerScreenStateScaffold on PlayerScreenState {
  Widget buildPlayerScaffold(BuildContext context) {
    return TooltipTheme(
      data: TooltipThemeData(
        decoration: BoxDecoration(
          // Same family as the control chips, just opaque enough to stay
          // readable over a bright frame — 0.3 like the bars would vanish.
          color: Colors.black.withValues(alpha: 0.82),
          borderRadius: BorderRadius.circular(10),
        ),
        textStyle: AppText.caption.copyWith(
          color: AppColors.textPrimary,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          height: 1.2,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        margin: const EdgeInsets.symmetric(horizontal: 12),
      ),
      child: Scaffold(
        // The watch page paints its own black and fades it while it is dragged
        // into the mini player; a black Scaffold under it would hide the app
        // that is meant to show through.
        backgroundColor:
            psPresentation == PlayerPresentation.watchPage &&
                psC.state.error == null
            ? Colors.transparent
            : Colors.black,
        body: BlocConsumer<PlayerCubit, PlayerState>(
          bloc: psC,
          // Nothing ever played: this episode is a dead end, so say so in a
          // dialog and hand the viewer back where they came from rather than
          // leaving them on a black screen they have to press Back on. A
          // failure PARTWAY through keeps the in-place error below — they are
          // already watching something, and yanking them out would lose it.
          listener: (context, state) {
            if (state.error != null && !psC.everStarted) {
              handleDeadEnd(state.error!);
            }
          },
          builder: (context, state) {
            // Inside the PiP window: render ONLY the video — no overlay, no
            // gestures, no controls. The same controller keeps the texture live.
            if (psInPip) {
              return Center(
                child: Video(
                  controller: psC.videoController,
                  controls: NoVideoControls,
                  fit: BoxFit.contain,
                ),
              );
            }
            // Portrait watch page (phone only): the stable surface on top,
            // episode info below. It stays up through source resolves — the
            // loading spinner sits on the mini player instead of a black
            // loader screen, and the header is already the new episode
            // (the cubit emits the index before resolving). Torrent progress
            // stays in the miniplayer; errors keep their screen below.
            if (psPresentation == PlayerPresentation.watchPage &&
                state.error == null) {
              return buildWatchPage(state);
            }
            if (state.loadingSources) {
              return PlayerStateOverlay(
                onBack: () => Navigator.of(context).maybePop(),
                child: loadingBackdropBody(
                  'Finding streams…',
                  thumb: psC.currentEpisode.thumbnail,
                ),
              );
            }
            // Torrent source buffering: "Finding peers…" / "Buffering N%".
            if (state.torrentPhase != null) {
              return PlayerStateOverlay(
                onBack: () => Navigator.of(context).maybePop(),
                child: loadingBackdropBody(
                  state.torrentPhase!,
                  thumb: psC.currentEpisode.thumbnail,
                ),
              );
            }
            if (state.error != null) {
              return PlayerStateOverlay(
                onBack: () => Navigator.of(context).maybePop(),
                child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.error_outline,
                        size: 40,
                        color: AppColors.textTertiary,
                      ),
                      const SizedBox(height: 12),
                      // First line is the headline, the rest is what actually
                      // happened. Kept as one string in the state and split here
                      // so the controller stays free of presentation — and so a
                      // message with no second line still renders fine.
                      Text(
                        state.error!.split('\n').first,
                        style: AppText.title.copyWith(fontSize: 17),
                        textAlign: TextAlign.center,
                      ),
                      if (state.error!.contains('\n')) ...[
                        const SizedBox(height: 6),
                        Text(
                          state.error!.split('\n').skip(1).join('\n'),
                          style: AppText.body.copyWith(
                            color: AppColors.textSecondary,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                      const SizedBox(height: 16),
                      TextButton(
                        onPressed: () => psC.openEpisode(state.currentIndex),
                        child: Text(
                          'Try again',
                          style: AppText.body.copyWith(color: AppColors.accent),
                        ),
                      ),
                    ],
                  ),
                ),
                ),
              );
            }
            // Reset any pinch-zoom when the episode changes.
            if (zoomIndex != state.currentIndex) {
              zoomIndex = state.currentIndex;
              psZoom = 1.0;
              zoomPan = Offset.zero;
            }
            // Passive Listener tracks raw pointers for pinch-to-zoom so it never
            // competes with the 1-finger gesture detector inside the Stack.
            return Listener(
              onPointerDown: psOnPointerDown,
              onPointerMove: psOnPointerMove,
              onPointerUp: psOnPointerUp,
              onPointerCancel: psOnPointerUp,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  WatchPageRotationPreview(
                    pull: fullscreenRotationPull,
                    child: buildVideoSurface(),
                  ),

                  // 2. Input layer — D-pad on TV; touch gestures on phone.
                  // On TV: PlayerTvControls owns the Focus/key-handler + bottom bar.
                  // On phone: existing gesture surface (unchanged).
                  if (sl<AppMode>().isTv)
                    Positioned.fill(
                      child: PlayerTvControls(
                        onTogglePlay: psC.togglePlay,
                        onSeekBy: psC.seekBy,
                        onSpeed: openSpeedSheet,
                        onAudioSubs: openAudioSubsSheet,
                        onQuality: openQualitySheet,
                        showQuality:
                            state.qualities.isNotEmpty ||
                            psC.mediaVideoTracks.length > 1,
                        onSources: openSourceSheet,
                        onFit: cycleFit,
                        onNext: psC.hasPlayableNext ? onNextTap : null,
                        onBack: () => Navigator.of(context).maybePop(),
                        onInfo: infoFields.isEmpty
                            ? null
                            : () => setState(
                                () => infoPanelOpen = !infoPanelOpen,
                              ),
                        showInfo: infoFields.isNotEmpty,
                        infoOpen: infoPanelOpen,
                        playingStream: psC.player.stream.playing,
                        initialPlaying: psC.player.state.playing,
                        barVisible: tvBarVisible,
                        onBarChange: (v) => setState(() => tvBarVisible = v),
                        positionStream: psC.player.stream.position,
                        durationStream: psC.player.stream.duration,
                        initialPosition: psC.player.state.position,
                        initialDuration: psC.player.state.duration,
                        skipInfoFor: (pos) {
                          for (final iv in psC.currentSkips) {
                            if (pos >= iv.start &&
                                pos < iv.end - const Duration(seconds: 1)) {
                              return (
                                label: isRecapSkip(iv.type)
                                    ? 'Skip recap'
                                    : iv.type == 'ed'
                                    ? 'Skip ending'
                                    : 'Skip opening',
                                onSkip: () => psC.seekTo(iv.end),
                              );
                            }
                          }
                          return null;
                        },
                      ),
                    )
                  else if (locked)
                    // Locked: a single tap reveals the unlock button, nothing else.
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: toggleControls,
                      ),
                    )
                  else
                    // Phone: drags + long-press live on a bottom layer; taps live on
                    // three zones stacked ABOVE it. Keeping tap off the drag detector
                    // is the fix — a tap no longer competes with (and loses to) a pan
                    // in the gesture arena, so show/hide is instant and reliable. The
                    // centre zone is tap-only (instant toggle); the side zones add
                    // double-tap-to-seek. Vertical = brightness/volume, horizontal =
                    // scrub, long-press = 2× speed.
                    Positioned.fill(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          // Drag + long-press layer (opaque, no tap handler).
                          //
                          // Inset from the top and bottom rather than filling
                          // the screen. Opaque means this claims a swipe before
                          // the system sees it, and filling the screen turned a
                          // pull-down from the top edge into a brightness or
                          // volume drag instead of the notification shade, with
                          // the picture dimming to nothing on the way. Same at
                          // the bottom against the home bar.
                          //
                          // Leaving those two bands uncovered is the only thing
                          // that works: by the time [onVDragStart] could turn
                          // the touch down, this recognizer has already won the
                          // gesture arena and the swipe is eaten either way.
                          //
                          // Taps are untouched. They are their own translucent
                          // layer below this one, still covering the whole
                          // screen, so show/hide and double-tap seek still work
                          // right up to the edges.
                          Positioned(
                            // Left band is iOS swipe-back's (UR16); taps
                            // below still cover the full width.
                            left: swipeBackBand(context),
                            right: 0,
                            top: PlayerScreenState.kEdgeBand,
                            bottom: bottomBand(context),
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onLongPressStart: (holdSpeedEnabled && !locked)
                                  ? (_) {
                                      rateBeforeHold = rateToRestoreAfterHold(
                                        psC.player.state.rate,
                                      );
                                      psC.setRate(2.0);
                                      setState(() => psHolding = true);
                                    }
                                  : null,
                              onLongPressEnd: (holdSpeedEnabled && !locked)
                                  ? (_) {
                                      psC.setRate(rateBeforeHold);
                                      setState(() => psHolding = false);
                                    }
                                  : null,
                              onVerticalDragDown: onVDragDown,
                              onVerticalDragStart: onVDragStart,
                              onVerticalDragUpdate: onVDragUpdate,
                              onVerticalDragEnd: onVDragEnd,
                              onVerticalDragCancel: () {
                                dragGestureActive = false;
                                fullscreenExitStartY = null;
                                fullscreenRotationPull.value = 0;
                              },
                              // Nulled rather than no-op'd when the setting is off:
                              // a live recognizer still joins the gesture arena and
                              // would swallow any tap that drifted sideways, so the
                              // controls would stop toggling on a slightly sloppy tap.
                              onHorizontalDragStart: swipeSeekEnabled
                                  ? onHDragStart
                                  : null,
                              onHorizontalDragUpdate: swipeSeekEnabled
                                  ? onHDragUpdate
                                  : null,
                              onHorizontalDragEnd: swipeSeekEnabled
                                  ? onHDragEnd
                                  : null,
                            ),
                          ),
                          // Tap zones — translucent so drags still reach the layer
                          // below. Thirds match the old seek trigger areas. The
                          // SizedBox.expand gives each zone a full-height hit area.
                          // All three carry a bare onTap (no double-tap recognizer,
                          // which would hold the arena and stall every single tap by
                          // 300ms); tapZone sorts toggle from seek itself.
                          Row(
                            children: [
                              Expanded(
                                child: GestureDetector(
                                  behavior: HitTestBehavior.translucent,
                                  onTap: () => tapZone(-1),
                                  child: const SizedBox.expand(),
                                ),
                              ),
                              Expanded(
                                child: GestureDetector(
                                  behavior: HitTestBehavior.translucent,
                                  onTap: () => tapZone(0),
                                  child: const SizedBox.expand(),
                                ),
                              ),
                              Expanded(
                                child: GestureDetector(
                                  behavior: HitTestBehavior.translucent,
                                  onTap: () => tapZone(1),
                                  child: const SizedBox.expand(),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                  // 3. Buffering spinner when controls are hidden. Faded in/out
                  // (not hard-popped) so a quick stall doesn't flash the spinner.
                  StreamBuilder<bool>(
                    stream: psC.player.stream.buffering,
                    builder: (context, snap) {
                      final show =
                          (snap.data ?? psC.player.state.buffering) &&
                          (psC.player.state.width ?? 0) > 0 &&
                          !psControlsVisible;
                      return IgnorePointer(
                        child: AnimatedOpacity(
                          opacity: show ? 1 : 0,
                          duration: const Duration(milliseconds: 150),
                          // The spinner is kept mounted (so it can fade), but a
                          // CircularProgressIndicator spins forever via a repeating
                          // ticker — which scheduled a Flutter frame every vsync and
                          // pinned the whole player at 60fps even while invisible and
                          // the video sat idle. TickerMode freezes it unless it's
                          // actually showing, letting the panel fall to the video's
                          // real rate. The AnimatedOpacity's own ticker is outside
                          // this, so the fade still plays.
                          child: TickerMode(
                            enabled: show,
                            child: Center(
                              child: SizedBox(
                                width: 36,
                                height: 36,
                                child: CircularProgressIndicator(
                                  color: AppColors.accent,
                                  strokeWidth: 2.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),

                  // 3b. Transient status toast (e.g. auto-failover "Switching
                  // server…" when a started source stalls), pinned near the top.
                  ValueListenableBuilder<String?>(
                    valueListenable: psC.toast,
                    builder: (context, msg, _) {
                      if (msg == null) return const SizedBox.shrink();
                      return Positioned(
                        top: 16,
                        left: 0,
                        right: 0,
                        child: IgnorePointer(
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.8),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                msg,
                                style: const TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),

                  // 4. Double-tap seek indicator: an edge gradient
                  // wash on the tapped side + an icon disc + the running total,
                  // sliding/fading in. Re-keyed per tap so it replays each time.
                  if (seekSide != 0)
                    SeekIndicator(
                      key: ValueKey(seekTick),
                      side: seekSide,
                      accumSeconds: seekAccum,
                    ),

                  // 4b. Brightness / volume HUD (MX/CloudStream-style) while swiping —
                  // a side-rail bar pinned to the half being swiped; fades out on
                  // release (auto-hide).
                  IgnorePointer(
                    child: AnimatedOpacity(
                      opacity: hudVisible ? 1 : 0,
                      duration: Duration(milliseconds: hudVisible ? 120 : 260),
                      curve: Curves.easeOut,
                      child: Align(
                        // Show the indicator on the OPPOSITE side to the swiping
                        // finger, so your hand doesn't cover it: brightness (left
                        // swipe) → right rail; volume (right swipe) → left rail.
                        alignment: hudIsBrightness
                            ? const Alignment(
                                0.88,
                                0.0,
                              ) // brightness → RIGHT rail
                            : const Alignment(-0.88, 0.0), // volume → LEFT rail
                        child: AdjustHud(
                          value: hudValue,
                          isBrightness: hudIsBrightness,
                        ),
                      ),
                    ),
                  ),

                  // 5. 2x-hold chip (top-center). Same translucent-black chip as
                  // the bottom bar rather than the old opaque surface2 block with
                  // accent text. Carried a little more alpha than those, though:
                  // holding for 2x doesn't raise the controls, so this sits on raw
                  // video with no scrim under it to help legibility.
                  if (psHolding)
                    Positioned(
                      top: 12,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.fast_forward_rounded,
                                  color: AppColors.textPrimary,
                                  size: 18,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  '2×',
                                  style: AppText.caption.copyWith(
                                    color: AppColors.textPrimary,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    height: 1.1,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),

                  // 4c. Horizontal drag-to-seek time bubble.
                  if (hSeeking)
                    Center(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.62),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 10,
                          ),
                          child: Text(
                            '${PlayerScreenState.fmtDur(hSeekTarget)} / ${PlayerScreenState.fmtDur(psDuration)}',
                            style: AppText.headline.copyWith(
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),

                  // 6. Controls overlay (phone only — TV uses PlayerTvControls above).
                  if (!sl<AppMode>().isTv && !locked)
                    AnimatedOpacity(
                      opacity: psControlsVisible ? 1 : 0,
                      // Snappy pop-in, gentle fade-out; eased so it reads as fast.
                      duration: Duration(
                        milliseconds: psControlsVisible ? 160 : 240,
                      ),
                      curve: Curves.easeOutCubic,
                      child: IgnorePointer(
                        ignoring: !psControlsVisible,
                        child: ControlsOverlay(
                          controller: psC,
                          state: state,
                          visible: psControlsVisible,
                          showTitle: widget.showTitle,
                          duration: psDuration,
                          zoomLabel: PlayerScreenState.fits[fitIndex].$2,
                          onDurationChanged: (d) {
                            if (mounted && d != psDuration) {
                              setState(() => psDuration = d);
                            }
                          },
                          onInteract: bumpControls,
                          onRotate: toggleOrientation,
                          portraitMode: psPortraitMode,
                          onBack: handlePlayerBack,
                          onSpeed: openSpeedSheet,
                          onAudioSubs: openAudioSubsSheet,
                          onQuality: openQualitySheet,
                          onSources: openSourceSheet,
                          onLock: toggleLock,
                          onSettings: openSettings,
                          barConfig: psBarConfig,
                          onZoom: cycleFit,
                          onMinimize: minimizeAction,
                          onPip: pipSupported ? enterPip : null,
                          onSwitchPlayer: canSwitchToNative
                              ? switchToNativePlayer
                              : null,
                          onSleep: openSleepSheet,
                          sleepActive: psSleepActive,
                          decoderLabel: PlayerScreenState.shortDecoder(psC.decoderMode),
                          onDecoder: openDecoderSheet,
                          onEpisodes: psC.episodes.length > 1
                              ? openEpisodesPanel
                              : null,
                          onNext: onNextTap,
                          onPrev: psC.state.currentIndex > 0
                              ? () {
                                  psC.playPrevious();
                                  bumpControls();
                                }
                              : null,
                          megaSkipEnabled: psMegaSkipEnabled,
                          megaSkipSeconds: psMegaSkipSeconds,
                          onMegaSkip: megaSkip,
                          onChat: (psRoom.room != null)
                              ? () => setState(() => chatOpen = !chatOpen)
                              : null,
                          onInfo: infoFields.isEmpty
                              ? null
                              : () {
                                  setState(
                                    () => infoPanelOpen = !infoPanelOpen,
                                  );
                                  bumpControls();
                                },
                          infoOpen: infoPanelOpen,
                          showQuality: alwaysShowQuality,
                          onScreenshot: captureScreenshot,
                          onEnhance: openEnhanceSheet,
                          enhanceActive:
                              sl<PlaybackPrefs>().videoShaderStyle != 'off',
                          onColorProfile: openColorProfileSheet,
                          ambientActive: sl<PlaybackPrefs>().ambientPlayer,
                          onAmbientToggle: toggleAmbientPlayer,
                          onEq: openEqSheet,
                          eqActive: psC.eqEnabled,
                          onAbRepeat: openAbRepeatSheet,
                          abRepeatActive: psC.abRepeat.value.isActive,
                          onDartCast: openDartCastPanel,
                        ),
                      ),
                    )
                  else if (!sl<AppMode>()
                      .isTv) // phone locked: show unlock button
                    AnimatedOpacity(
                      opacity: psControlsVisible ? 1 : 0,
                      duration: Duration(
                        milliseconds: psControlsVisible ? 160 : 240,
                      ),
                      curve: Curves.easeOutCubic,
                      child: IgnorePointer(
                        ignoring: !psControlsVisible,
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              RoundIconButton(
                                icon: Icons.lock_rounded,
                                onTap: toggleLock,
                                semanticLabel: 'Unlock controls',
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Tap to unlock',
                                style: AppText.caption.copyWith(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                  // 6b. Player info overlay ("stats for nerds") — the fields the
                  // user ticked in Settings, toggled by the ⓘ button (top-left,
                  // below the top bar on phone; Info button in the bar on TV).
                  // Persists until toggled off.
                  if (!locked && infoPanelOpen && infoFields.isNotEmpty)
                    Positioned(
                      left: 16,
                      top: MediaQuery.of(context).padding.top + 58,
                      child: IgnorePointer(
                        child: InfoOverlay(
                          controller: psC,
                          fields: infoFields,
                        ),
                      ),
                    ),

                  // 6b-iii. Camera flash on screenshot capture.
                  Positioned.fill(
                    child: IgnorePointer(
                      child: AnimatedOpacity(
                        opacity: flashing ? 0.85 : 0,
                        duration: const Duration(milliseconds: 110),
                        child: const ColoredBox(color: AppColors.textPrimary),
                      ),
                    ),
                  ),

                  // 6c. Manual skip action for the current segment.
                  if (!locked && !upNext && !sl<AppMode>().isTv)
                    StreamBuilder<Duration>(
                      stream: positionBySecond,
                      builder: (context, snap) {
                        final btn = skipButtonFor(
                          snap.data ?? Duration.zero,
                          controlsVisible: psControlsVisible,
                        );
                        if (btn == null) return const SizedBox.shrink();
                        // Sit low (Netflix-style) while watching; slide up above the
                        // seek bar when the controls are showing so they never clash.
                        return AnimatedAlign(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOut,
                          alignment: Alignment(
                            0.94,
                            psControlsVisible ? 0.4 : 0.74,
                          ),
                          child: btn,
                        );
                      },
                    ),

                  // 6c-ii. MegaSkip lives in the control bar (above the seek bar)
                  // inside ControlsOverlay — see its `megaSkip*` params below.

                  // 6c-iii. Brief centered "+Ns" flash right after a MegaSkip tap.
                  if (megaFlash)
                    IgnorePointer(
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.keyboard_double_arrow_right_rounded,
                                color: AppColors.textPrimary,
                                size: 22,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '+${psMegaSkipSeconds}s',
                                style: AppText.headline.copyWith(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                  // 6d. Outro "Next Episode" pill — lets the user jump ahead near
                  // the end of the episode before the auto "Up next" card appears.
                  // Only when controls are hidden — the control bar already has a
                  // Next button, and this pill would overlap the bottom seek bar.
                  if (!locked && !upNext && !psControlsVisible)
                    buildOutroNextButton(),

                  // 7. Up-next card (auto-advance countdown).
                  if (upNext) buildUpNextCard(),
                  if (pillShown && !upNext && !locked)
                    buildNextUpPillFullscreen(),

                  // 8. In-room chat panel — slides in from the right when chatOpen.
                  // Gated on an active room; collapsed when leaving.
                  if (psRoom.room != null && chatOpen)
                    Positioned(
                      top: 0,
                      bottom: 0,
                      right: 0,
                      child: SafeArea(
                        left: false,
                        right: false,
                        child: RoomChatPanel(
                          controller: psRoom,
                          onClose: () => setState(() => chatOpen = false),
                        ),
                      ),
                    ),

                  // 9. Cast remote panel — replaces the normal gesture + controls
                  // layer while a Chromecast session is active. Consumes all taps so
                  // the gesture layer underneath is inert during casting.
                  AnimatedBuilder(
                    animation: sl<CastController>(),
                    builder: (context, _) {
                      final castCtrl = sl<CastController>();
                      if (castCtrl.state != CastState.connected) {
                        return const SizedBox.shrink();
                      }
                      return Positioned.fill(
                        child: CastRemotePanel(
                          deviceName: castCtrl.deviceName ?? 'TV',
                          showTitle: widget.showTitle,
                          cover: widget.cover,
                          loadError: castCtrl.loadError,
                          onBack: () => Navigator.of(context).maybePop(),
                          onStop: () => castCtrl.stop(),
                          onSources: openSourceSheet,
                          onAudioSubs: () =>
                              openAudioSubsSheet(castMode: true),
                        ),
                      );
                    },
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
