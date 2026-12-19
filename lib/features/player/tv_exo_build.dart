// God-file ronde 4: bagian dari TvExoPlayerScreenState yang diekstrak jadi library
// terpisah (extension), tanpa perubahan perilaku.
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../../core/di/injector.dart';
import '../../core/models/episode_title.dart';
import '../../core/playback/filler_service.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/skip_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/playback/tv_playback_helpers.dart';
import '../../core/tv/tv_keys.dart';
import '../../core/ui/badge.dart';
import '../../l10n/l10n.dart';
import 'tv_exo_controller.dart';
import 'tv_track_menu.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'tv_exo_player_screen.dart';
import '../../core/live_activity/local_live_activity.dart' show provenSafeTitle;
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/playback/tv_track_helpers.dart' show tvEpisodeUrl;
import 'danmaku_provider.dart';
import 'danmaku_quick_button.dart';
import 'danmaku_player_overlay.dart';

extension TvExoPlayerScreenStateBuild on TvExoPlayerScreenState {
  void disposeBody() {
    if (widget.pollSources != null) unawaited(sourceLookup.dispose());
    // Android pauses (and often disposes) this screen when the Exo surface
    // attaches — that is not leaving the player. A delayed clear here races
    // duration and wipes the Discord progress bar.
    final life = WidgetsBinding.instance.lifecycleState;
    if (life != AppLifecycleState.paused &&
        life != AppLifecycleState.hidden &&
        life != AppLifecycleState.inactive) {
      announceBrowsing();
    }
    loadGen++; // supersede any in-flight torrent resolve so it stops itself
    stopTorrent();
    scope.dispose();
    final c = teC;
    if (c != null) {
      // Persist final position before releasing.
      final ep = teEp;
      if (ep != null && c.duration.value > 0) {
        widget.resume.save(
          widget.sourceId,
          resumeShowId,
          EpisodeId(ep.id),
          Duration(milliseconds: c.position.value),
          Duration(milliseconds: c.duration.value),
        );
        saveHistory(flush: true);
      }
      c.dispose();
    }
    dio.close();
    WakelockPlus.disable(); // release the keep-awake lock on exit
    rootFocus.dispose();
    upNextFocus.dispose();
    for (final n in rowFocusNodes) {
      n.dispose();
    }
    episodesScope.dispose();
    selectedRangeFocus.dispose();
    currentEpisodeFocus.dispose();
    teFillerEps.dispose();
    unawaited(danmakuPosition.close());
    unawaited(danmakuPlaying.close());
  }
  Widget buildBody(BuildContext context) {
    final overlayOpen =
        menuOpen ||
        speedMenuOpen ||
        episodesOpen ||
        searchResults != null ||
        upNextCountdown != null;
    return PopScope(
      // While an overlay is up, Back closes IT (the TV remote Back is a route
      // pop, not a key event, so this — not the menu's onKeyEvent — is what
      // actually catches it); only pop the player when nothing is open.
      // Netflix-style Back ladder: dismiss whatever is showing before exiting.
      // An open overlay closes first; then the visible controls/progress bar
      // hide; only a Back with nothing on screen pops the player.
      canPop: !overlayOpen && !controlsVisible,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (searchResults != null) {
          stampOverlayClose();
          setState(() => searchResults = null);
          rootFocus.requestFocus();
        } else if (episodesOpen) {
          closeEpisodes();
        } else if (menuOpen) {
          closeMenu();
        } else if (speedMenuOpen) {
          closeSpeedMenu();
        } else if (upNextCountdown != null) {
          cancelUpNext();
        } else if (controlsVisible && !justClosedOverlay) {
          // (the guard: one Back press = one ladder rung, never two)
          controlsHideTimer?.cancel();
          setState(() => controlsVisible = false);
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Focus(
          focusNode: rootFocus,
          autofocus: true,
          onKeyEvent: onKey,
          onFocusChange: (f) {
            // Root regained focus (e.g. ▲ out of the row, or an overlay closed) —
            // clear the row flag so the auto-hide resumes.
            if (f && controlRowFocused) {
              setState(() => controlRowFocused = false);
            }
          },
          child: Stack(
            children: [
              Positioned.fill(
                child: PlatformViewLink(
                  viewType: 'zangetsu/exoplayer_view',
                  surfaceFactory: (context, controller) => AndroidViewSurface(
                    controller: controller as AndroidViewController,
                    gestureRecognizers:
                        const <Factory<OneSequenceGestureRecognizer>>{},
                    hitTestBehavior: PlatformViewHitTestBehavior.transparent,
                  ),
                  onCreatePlatformView: (params) {
                    // initExpensiveAndroidView (Hybrid Composition) + the native
                    // default SurfaceView PlayerView — the exact combination
                    // that shipped WORKING in v1.7.0. TextureView + texture-layer
                    // composition were tried and made video BLACK on some TVs,
                    // so both are reverted.
                    final controller =
                        PlatformViewsService.initExpensiveAndroidView(
                            id: params.id,
                            viewType: 'zangetsu/exoplayer_view',
                            layoutDirection: TextDirection.ltr,
                            creationParams: sl<PlaybackPrefs>().exoBufferParams,
                            creationParamsCodec: const StandardMessageCodec(),
                            onFocus: () => params.onFocusChanged(true),
                          )
                          ..addOnPlatformViewCreatedListener(
                            params.onPlatformViewCreated,
                          )
                          ..addOnPlatformViewCreatedListener(((int v) => (onViewCreated)(EntityNumericId(v))))
                          ..create();
                    return controller;
                  },
                ),
              ),
              // Touchscreen: tap empty video to show/hide chrome. Sits above the
              // PlatformView and under the controls overlay so visible pills still
              // receive taps.
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: toggleControlsFromTouch,
                ),
              ),
              // Danmaku layer over the video, under chrome/menus. Same
              // fail-closed overlay + empty production registry as the
              // phone player: default OFF/opt-in, Kids/incognito/
              // identity/NSFW gate inside PlayerDanmakuOverlay, and no
              // provider call at all while the gate is closed.
              if (teC != null && teEp != null)
                Positioned.fill(
                  child: IgnorePointer(
                    child: PlayerDanmakuOverlay(
                      playingStream: danmakuPlaying.stream,
                      initialPlaying: teC!.playing.value,
                      positionStream: danmakuPosition.stream,
                      initialPosition: Duration(
                        milliseconds: teC!.position.value,
                      ),
                      provenSafeContent: provenSafeTitle(
                        genres: widget.showGenres,
                        isAdult: widget.showIsAdult,
                      ),
                      request: DanmakuRequest(
                        sourceId: widget.sourceId,
                        episodeId: EpisodeId(teEp!.id),
                        episodeUrl: tvEpisodeUrl(teEp!.url, teCategory),
                        showUrl: widget.showUrl,
                        showTitle: widget.showTitle,
                        episodeNumber: teEp!.number,
                        season: teEp!.season,
                        category: teCategory,
                        malId: widget.malId,
                        tmdbId: widget.tmdbId,
                        tmdbIsTv: widget.tmdbIsTv,
                        imdbId: widget.imdbId,
                      ),
                    ),
                  ),
                ),
              if (resolvingEpisode && activeSource == null && error == null)
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(
                        width: 52,
                        height: 52,
                        child: CircularProgressIndicator(strokeWidth: 3),
                      ),
                      if (widget.showTitle != null &&
                          widget.showTitle!.trim().isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 48),
                          child: Text(
                            context.l10n.findingTitle(widget.showTitle!.trim()),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              if (error != null)
                Center(
                  child: Text(
                    error!,
                    style: const TextStyle(color: Colors.white, fontSize: 18),
                  ),
                ),
              if (torrentPhase != null)
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 16),
                      Text(
                        torrentPhase!,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                ),
              // Centered buffering spinner — shown even when the controls are
              // hidden, so a stall during playback always reads.
              if (teC != null)
                ValueListenableBuilder<bool>(
                  valueListenable: teC!.buffering,
                  builder: (_, buf, _) => buf && error == null
                      ? const Center(
                          child: SizedBox(
                            width: 48,
                            height: 48,
                            child: CircularProgressIndicator(strokeWidth: 3),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              if (teC != null && controlsVisible) controlsOverlay(teC!),
              if (episodesOpen && teC != null) episodesOverlay(),
              if (teC != null)
                Positioned(
                  right: 40,
                  bottom: 120,
                  child: ValueListenableBuilder<int>(
                    valueListenable: teC!.position,
                    builder: (_, pos, _) {
                      final children = <Widget>[];
                      final skip = sl<PlaybackPrefs>().skipIntro
                          ? activeSkipInterval(teSkips, pos)
                          : null;
                      if (skip != null) {
                        children.add(
                          pillButton(
                            skipLabel(skip.type),
                            () => teC?.seek(skip.end.inMilliseconds),
                          ),
                        );
                      }
                      // The manual "+Ns" jump pill rides with the controls — it
                      // fades out on the same 5s timer instead of sitting on the
                      // video the whole episode. (The AniSkip pill above still
                      // shows for its interval, Netflix-style.)
                      if (controlsVisible) {
                        final secs = sl<PlaybackPrefs>().megaSkipSeconds;
                        final showMega = sl<PlaybackPrefs>().megaSkip;
                        children.add(
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              speedPill(),
                              if (showMega) ...[
                                const SizedBox(width: 8),
                                pillButton('+${secs}s', () {
                                  final c = teC;
                                  if (c != null) {
                                    c.seek(c.position.value + secs * 1000);
                                  }
                                }),
                              ],
                            ],
                          ),
                        );
                      }
                      if (children.isEmpty) return const SizedBox.shrink();
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (final w in children)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: w,
                            ),
                        ],
                      );
                    },
                  ),
                ),
              if (upNextCountdown != null && autoNextIndex != null)
                Positioned(
                  right: 40,
                  bottom: 160,
                  child: Focus(
                    focusNode: upNextFocus,
                    onKeyEvent: (_, e) {
                      if (e is! KeyDownEvent) return KeyEventResult.ignored;
                      if (okKeys.contains(e.logicalKey)) {
                        cancelUpNext();
                        teNext(auto: true);
                        return KeyEventResult.handled;
                      }
                      if (backKeys.contains(e.logicalKey)) {
                        cancelUpNext();
                        return KeyEventResult.handled;
                      }
                      return KeyEventResult.ignored;
                    },
                    child: Builder(
                      builder: (context) {
                        final nextIdx = autoNextIndex!;
                        final nextEp = teEpisodes[nextIdx];
                        final n = nextEp.number?.toInt() ?? (nextIdx + 1);
                        final nextTitle =
                            episodeDisplayTitle(nextEp, number: n) ??
                            'Episode $n';
                        return Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(12),
                            border:
                                Border.all(color: AppColors.accent, width: 2),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Up next: $nextTitle',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Playing in $upNextCountdown…  (OK to play now, Back to cancel)',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
              if (speedMenuOpen)
                TvTrackMenu(
                  key: const ValueKey('menu-speed'),
                  title: context.l10n.speed,
                  options: [
                    for (final s in kTvSpeeds)
                      TvMenuOption(
                        label: s == 1.0 ? context.l10n.normalSpeed : '$s×',
                        selected: (speed - s).abs() < 0.001,
                        onSelect: () => setSpeed(s),
                      ),
                  ],
                  onClose: closeSpeedMenu,
                  onInteract: bumpMenuHide,
                ),
              if (menuOpen && teC != null)
                TvTrackMenu(
                  key: ValueKey('menu-$menuTitle-${menuStack.length}'),
                  title: menuTitle,
                  options: buildMenuOptions(teC!),
                  onClose: popOrCloseMenu,
                  onInteract: bumpMenuHide,
                ),
              if (searchResults != null)
                TvTrackMenu(
                  title: context.l10n.onlineSubtitles,
                  onClose: () {
                    setState(() => searchResults = null);
                    rootFocus.requestFocus();
                  },
                  options: [
                    for (final r in searchResults!)
                      TvMenuOption(
                        label: r.name,
                        trailing: r.language,
                        showCheck: false,
                        onSelect: () => applySearchResult(r),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
  /// Netflix-style Hybrid controls: title + episode label under a top scrim,
  /// and a polished scrubber + focusable button row under a bottom scrim. OK
  /// still play/pauses and ◀▶ still seek from the root; ▼ drops into the row.
  Widget controlsOverlay(TvExoController c) {
    final ep = teEp;
    final epLabel = ep == null
        ? null
        : episodePresenceDetails(ep, fallbackNumber: teIndex + 1);
    final buttons = <({IconData icon, String label, VoidCallback onTap})>[
      (
        icon: Icons.video_library_outlined,
        label: context.l10n.episodes,
        onTap: openEpisodes,
      ),
      (icon: Icons.subtitles_outlined, label: context.l10n.audioSubs, onTap: openMenu),
      // hasPlayableNext, not "is there another entry": teNext() already
      // refuses an episode nothing has yet, so without this the button
      // appeared and then did nothing when pressed — worse than no button.
      if (hasPlayableNext)
        (icon: Icons.skip_next_rounded, label: context.l10n.nextEpisode, onTap: teNext),
    ];
    return Positioned.fill(
      child: Stack(
        children: [
          Column(
            children: [
              // ── Top scrim + title / episode ────────────────────────────────────
              GestureDetector(
                onTap: toggleControlsFromTouch,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(48, 36, 48, 56),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.black87, Colors.transparent],
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.showTitle ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (epLabel != null) ...[
                        const SizedBox(height: 4),
                        ValueListenableBuilder<Set<int>>(
                          valueListenable: teFillerEps,
                          builder: (context, fillers, _) {
                            final isFiller =
                                ep != null && isFillerEpisode(ep, fillers);
                            return Row(
                              children: [
                                Text(
                                  epLabel,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.7),
                                    fontSize: 16,
                                  ),
                                ),
                                if (isFiller) ...[
                                  const SizedBox(width: 8),
                                  const TagBadge(text: 'FILLER'),
                                ],
                              ],
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              // Empty mid-video: tap play/pauses while chrome is up.
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: toggleControlsFromTouch,
                ),
              ),
              // ── Bottom scrim + scrubber + button row ───────────────────────────
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(48, 44, 48, 34),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Colors.black, Colors.transparent],
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ValueListenableBuilder<int>(
                      valueListenable: c.position,
                      builder: (_, pos, _) => ValueListenableBuilder<int>(
                        valueListenable: c.duration,
                        builder: (_, dur, _) {
                          final displayPos = scrubMs ?? pos;
                          final frac = dur > 0
                              ? (displayPos / dur).clamp(0.0, 1.0)
                              : 0.0;
                          return Row(
                            children: [
                              Text(
                                fmt(displayPos),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                // ExcludeFocus: D-pad must not land on the
                                // slider (◀▶ still seek from the root).
                                child: ExcludeFocus(
                                  child: SliderTheme(
                                    data: SliderTheme.of(context).copyWith(
                                      trackHeight: 6,
                                      thumbShape: const RoundSliderThumbShape(
                                        enabledThumbRadius: 8,
                                      ),
                                      overlayShape:
                                          const RoundSliderOverlayShape(
                                            overlayRadius: 14,
                                          ),
                                      activeTrackColor: AppColors.accent,
                                      inactiveTrackColor: Colors.white24,
                                      thumbColor: AppColors.accent,
                                      overlayColor: AppColors.accent
                                          .withValues(alpha: 0.25),
                                    ),
                                    child: Slider(
                                      value: frac.toDouble(),
                                      onChangeStart: dur > 0
                                          ? (_) {
                                              controlsHideTimer?.cancel();
                                              setState(() {
                                                scrubbing = true;
                                                scrubMs = displayPos;
                                              });
                                            }
                                          : null,
                                      onChanged: dur > 0
                                          ? (v) {
                                              setState(() {
                                                scrubMs = (v * dur).round();
                                              });
                                            }
                                          : null,
                                      onChangeEnd: dur > 0
                                          ? (v) {
                                              final target = (v * dur).round();
                                              c.seek(target);
                                              setState(() {
                                                scrubbing = false;
                                                scrubMs = null;
                                              });
                                              bumpControls();
                                            }
                                          : null,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                fmt(dur),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < buttons.length; i++)
                          controlRowButton(
                            i,
                            buttons.length + 1,
                            buttons[i].icon,
                            buttons[i].label,
                            buttons[i].onTap,
                          ),
                        // Danmaku toggle, last in the row. Live state:
                        // rebuilds on opt-in/incognito/profile flips so
                        // it never disagrees with Settings. Off + gate
                        // closed stays focusable (remote users can land
                        // on it and hear why) but activating is a no-op;
                        // turning off is always allowed.
                        AnimatedBuilder(
                          animation: Listenable.merge([
                            PlaybackPrefs.danmakuChanges,
                            IncognitoMode.notifier,
                            if (sl.isRegistered<ViewerProfileStore>())
                              sl<ViewerProfileStore>().active,
                            if (sl.isRegistered<ViewerProfileStore>())
                              sl<ViewerProfileStore>().identityRevision,
                          ]),
                          builder: (context, _) {
                            final on = danmakuOptInOn();
                            final enabled = on || danmakuCanEnableNow();
                            final l10n = context.l10n;
                            final label =
                                '${l10n.danmakuComments}: '
                                '${on ? l10n.on : l10n.off}';
                            return controlRowButton(
                              buttons.length,
                              buttons.length + 1,
                              on
                                  ? Icons.comment_rounded
                                  : Icons.comment_outlined,
                              'Danmaku',
                              () {
                                if (!enabled) return;
                                bumpControls();
                                unawaited(toggleDanmakuOptIn());
                              },
                              semanticLabel: enabled
                                  ? label
                                  : '$label. '
                                        '${l10n.danmakuCommentsUnavailableSubtitle}',
                              dimmed: !enabled,
                            );
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          // Center play glyph while paused (matches native remote OK feedback).
          ValueListenableBuilder<bool>(
            valueListenable: c.playing,
            builder: (_, playing, _) {
              if (playing) return const SizedBox.shrink();
              return IgnorePointer(
                child: Center(
                  child: Container(
                    width: 86,
                    height: 86,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 48,
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
