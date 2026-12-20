import 'dart:io';
import 'package:flutter/material.dart';
import '../../core/di/injector.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/badge.dart';
import '../../core/ui/ios_edge_policy.dart';
import '../../core/cast/cast_controller.dart';
import 'player_controller.dart';
import 'player_controls_config.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'player_screen.dart';
import 'player_controls_overlay.dart';
import 'player_seek_bar.dart';
import 'player_controls_widgets.dart';
import 'danmaku_quick_button.dart';

extension ControlsOverlayBars on ControlsOverlay {
 // drives the bars' slide-in (top drops, bottom rises)

  /// Overflow sheet that slides up from the bottom (like the Android player's) —
  /// holds the occasional actions so the control bars stay clean.
  void showMore(BuildContext context) {
    ControlsOverlay.showPlayerMorePanel(
      context: context,
      onInteract: onInteract,
      decoderLabel: decoderLabel,
      enhanceActive: enhanceActive,
      onDecoder: onDecoder,
      onEnhance: onEnhance,
      onColorProfile: onColorProfile,
      onScreenshot: onScreenshot,
      sleepActive: sleepActive,
      onSleep: onSleep,
      onPip: onPip,
      onMinimize: onMinimize,
      onSwitchPlayer: onSwitchPlayer,
      ambientActive: ambientActive,
      onAmbientToggle: onAmbientToggle,
      onEq: onEq,
      eqActive: eqActive,
      onAbRepeat: onAbRepeat,
      abRepeatActive: abRepeatActive,
      onDartCast: onDartCast,
    );
  }
  /// Whether [id] sits on any bar. Used so a control that's already placed
  /// doesn't also get drawn by one of the player's own conditional buttons.
  bool placedAnywhere(EntityId id) => barConfig.slotOf(id) != ControlSlot.hidden;
  /// Top-bar versions of the arrangeable controls. Plain [IconButton]s rather
  /// than the bottom bar's chips, so anything moved up here matches the row
  /// it lands in instead of importing the bottom bar's look.
  List<Widget> topButtons(BuildContext context, List<EntityId> ids) {
    final out = <Widget>[];
    for (final id in ids) {
      switch (id) {
        case 'cast':
          // Android only, and only where the Cast framework is actually
          // supported — the setting decides placement, not availability.
          if (Platform.isAndroid) {
            out.add(
              AnimatedBuilder(
                animation: sl<CastController>(),
                builder: (context, _) {
                  final castCtrl = sl<CastController>();
                  if (!castCtrl.castSupported) return const SizedBox.shrink();
                  return IconButton(
                    icon: Icon(
                      castCtrl.state == CastState.connected
                          ? Icons.cast_connected
                          : Icons.cast,
                      color: AppColors.textPrimary,
                    ),
                    tooltip: context.l10n.cast,
                    onPressed: () => castCtrl.pickDevice(),
                  );
                },
              ),
            );
          }
        case 'info':
          if (onInfo != null) {
            out.add(
              IconButton(
                icon: Icon(
                  Icons.info_outline_rounded,
                  color: infoOpen ? AppColors.accent : AppColors.textPrimary,
                ),
                tooltip: context.l10n.playbackStats,
                onPressed: onInfo,
              ),
            );
          }
        case 'danmaku':
          // Self-binding toggle (own pref/gate listeners), not a
          // specFor entry: its icon and enabled state follow the
          // opt-in and the fail-closed gate live.
          out.add(
            DanmakuQuickButton(
              style: DanmakuQuickStyle.topBar,
              onInteract: onInteract,
            ),
          );
        default:
          final spec = specFor(context, id);
          if (spec != null) {
            out.add(
              IconButton(
                icon: Icon(spec.$1, color: AppColors.textPrimary),
                tooltip: spec.$2,
                onPressed: spec.$3,
              ),
            );
          }
      }
    }
    return out;
  }
  /// Icon, tooltip and action for the controls that render the same wherever
  /// they're placed. Returns null when the control isn't available right now
  /// (no second quality to pick, a single-episode item, no PiP support).
  (IconData, String, VoidCallback)? specFor(BuildContext context, EntityId id) {
    final c = controller;
    switch (id) {
      case 'speed':
        return (Icons.speed_rounded, 'Playback speed', onSpeed);
      case 'tracks':
        return (Icons.subtitles_rounded, 'Audio & subtitles', onAudioSubs);
      case 'quality':
        // Nothing to switch inside the stream that's playing -> no button,
        // rather than a menu of other servers pretending to be qualities.
        if (state.qualities.isEmpty && c.mediaVideoTracks.length <= 1) {
          return null;
        }
        return (Icons.high_quality_rounded, 'Quality', onQuality);
      case 'sources':
        return (Icons.layers_rounded, 'Sources', onSources);
      case 'more':
        return (Icons.more_vert_rounded, 'More', () => showMore(context));
      case 'episodes':
        if (onEpisodes == null) return null;
        return (Icons.video_library_outlined, 'Episodes', onEpisodes!);
      case 'fit':
        return (fitIcon(zoomLabel), 'Aspect ratio · $zoomLabel', onZoom);
      case 'rotate':
        return (
          Icons.screen_rotation_rounded,
          portraitMode ? 'Landscape' : 'Portrait',
          onRotate,
        );
      case 'decoder':
        return (Icons.memory_rounded, 'Decoder · $decoderLabel', onDecoder);
      case 'enhance':
        return (
          enhanceActive
              ? Icons.auto_awesome_rounded
              : Icons.auto_awesome_outlined,
          'Anime4K enhancement',
          onEnhance,
        );
      case 'colour':
        return (Icons.palette_outlined, 'Colour', onColorProfile);
      case 'snapshot':
        return (Icons.photo_camera_rounded, 'Snapshot', onScreenshot);
      case 'sleep':
        return (
          sleepActive ? Icons.bedtime_rounded : Icons.bedtime_outlined,
          'Sleep timer',
          onSleep,
        );
      case 'pip':
        if (onPip == null) return null;
        return (
          Icons.picture_in_picture_alt_rounded,
          'Picture-in-picture',
          onPip!,
        );
      case 'eq':
        return (
          eqActive ? Icons.equalizer_rounded : Icons.equalizer_outlined,
          'Equalizer',
          onEq,
        );
      case 'abRepeat':
        return (
          abRepeatActive ? Icons.repeat_one_rounded : Icons.repeat_rounded,
          'A–B repeat',
          onAbRepeat,
        );
    }
    return null; // unknown id — a layout from a newer build
  }
  /// Turns saved control ids into real buttons.
  ///
  /// The availability rules that were baked into the old fixed row still
  /// apply on top of the user's arrangement — Quality with nothing to pick
  /// between, Episodes on a single-episode item and PiP where the device
  /// doesn't support it drop out even if they've been placed on the bar.
  /// Anything unrecognised is skipped rather than crashing, which is what
  /// makes a layout saved by a newer build safe to load.
  List<Widget> barButtons(BuildContext context, List<EntityId> ids) {
    final out = <Widget>[];
    for (final id in ids) {
      if (id == 'danmaku') {
        // Self-binding toggle, like the top-bar case in topButtons.
        out.add(
          DanmakuQuickButton(
            style: DanmakuQuickStyle.bar,
            onInteract: onInteract,
          ),
        );
        continue;
      }
      final spec = specFor(context, id);
      if (spec != null) {
        out.add(BarButton(icon: spec.$1, tooltip: spec.$2, onTap: spec.$3));
      }
    }
    return out;
  }
  Widget buildBody(BuildContext context) {
    final c = controller;
    final ep = c.currentEpisode;
    final epNum = ep.number?.toInt() ?? state.currentIndex + 1;
    // The episode's own name, but only when it's more than a generic
    // "Episode N" / bare number (many sources just echo the number there).
    final epName = ep.title.trim();
    final hasEpName =
        epName.isNotEmpty &&
        epName.toLowerCase() != 'episode $epNum' &&
        epName != '$epNum';
    // Line 1 = show name (falls back to "Episode N" when no show title).
    final primaryTitle = showTitle ?? 'Episode $epNum';
    // Line 2 = "E5 · Episode Name" — only when there's a show name above it to
    // pair with (otherwise line 1 already carries the episode number).
    final secondaryTitle = showTitle == null
        ? null
        : 'E$epNum${hasEpName ? ' · $epName' : ''}';
    // Quality appended to the E-line when enabled — prefers
    // the source's quality label, else the live video height (e.g. "1080p").
    String? qualityLabel;
    if (showQuality) {
      final q = state.active?.quality?.trim();
      if (q != null && q.isNotEmpty && q.toLowerCase() != 'auto') {
        qualityLabel = q;
      } else {
        final h = c.player.state.height ?? 0;
        if (h > 0) qualityLabel = '${h}p';
      }
    }
    final secondaryLine = qualityLabel == null
        ? secondaryTitle
        : (secondaryTitle == null
              ? qualityLabel
              : '$secondaryTitle · $qualityLabel');
    // Not just "is there another entry" — an episode nothing has yet is not a
    // next episode. Shared with the outro pill, the Up-next card and autoplay
    // so every Next affordance agrees.
    final hasNext = c.hasPlayableNext;
    // Movies and one-off items have nowhere to step, so they get a lone play
    // button rather than two arrows that can never do anything.
    final multiEpisode = c.episodes.length > 1;

    return Stack(
      fit: StackFit.expand,
      children: [
        // Top scrim.
        const Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 110,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x59000000), Color(0x00000000)],
                ),
              ),
            ),
          ),
        ),
        // Bottom scrim. There were two of these stacked at each end — 0xCC over
        // 0x99 up top, 0xE6 over 0xB3 down here — which is why showing the
        // controls dropped a heavy curtain over the video. One gentle pass each
        // way is plenty to keep white text legible on a bright frame.
        const Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          height: 170,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [Color(0x8C000000), Color(0x00000000)],
                ),
              ),
            ),
          ),
        ),

        // Top bar.
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            // Vertical insets only. Now that the window draws into the display
            // cutout, the horizontal safe inset is the camera's — and it exists
            // on one edge only, so honouring it shunts the whole bar sideways
            // and the margins stop matching. The cutout sits mid-edge; this bar
            // is pinned to the top, so they never meet.
            left: false,
            right: false,
            child: Padding(
              // 32, not the bottom block's 44, and the difference is on
              // purpose: these are IconButtons, which reserve 12px around the
              // glyph before it draws (8 default padding, plus 4 stretching the
              // 40px button out to the 48px minimum touch target). 32 + 12 puts
              // the back arrow on 44 — the exact line the bottom capsules start
              // at. Writing 44 here would land it at 56 and overshoot inward.
              padding: EdgeInsets.symmetric(
                horizontal: symmetricChromePadding(
                  platform: Theme.of(context).platform,
                  base: 32,
                  paddingLeft: MediaQuery.paddingOf(context).left,
                  paddingRight: MediaQuery.paddingOf(context).right,
                ),
                vertical: 4,
              ),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(
                      Icons.arrow_back_rounded,
                      color: AppColors.textPrimary,
                    ),
                    tooltip: context.l10n.back,
                    onPressed: onBack,
                  ),
                  // Text hit-tests as opaque (RenderParagraph.hitTestSelf is
                  // true), so the title used to eat taps aimed at the video —
                  // a wide dead strip across the top where tapping did nothing.
                  // Nothing here is interactive, so let taps fall through to the
                  // zones below and toggle the controls like anywhere else.
                  Expanded(
                    child: IgnorePointer(
                      child: ShowAfterFirstFrame(
                        // Show / episode names stay hidden behind the startup
                        // loader, then fade in.
                        controller: c,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    primaryTitle,
                                    style: AppText.headline.copyWith(
                                      color: AppColors.textPrimary,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                // Refresh when Tenrai metadata arrives.
                                ValueListenableBuilder<Set<int>>(
                                  valueListenable: c.fillerEpisodes,
                                  builder: (context, _, _) =>
                                      c.isFillerAt(state.currentIndex)
                                      ? const Padding(
                                          padding: EdgeInsetsDirectional.only(
                                            start: 8,
                                          ),
                                          // No colour passed: TagBadge falls back
                                          // to the app accent, so the badge
                                          // follows the user's theme colour.
                                          child: TagBadge(text: 'FILLER'),
                                        )
                                      : const SizedBox.shrink(),
                                ),
                              ],
                            ),
                            if (secondaryLine != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 1),
                                child: Text(
                                  secondaryLine,
                                  style: AppText.caption.copyWith(
                                    color: AppColors.textPrimary.withValues(alpha: 0.7),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Whatever the user put up here, in their order. Cast and
                  // the ⓘ stats toggle live here by default; anything else in
                  // the registry can be moved up in Settings.
                  ...topButtons(context, (barConfig.top).map(EntityId.new).toList()),
                  // Sleep timer armed — a visible accent moon; tap to adjust or
                  // cancel. Only shown while a timer / end-of-episode is set,
                  // and only when Sleep isn't already placed somewhere, or an
                  // armed timer would show two of the same button.
                  if (sleepActive && !placedAnywhere(EntityId('sleep')))
                    IconButton(
                      icon: Icon(
                        Icons.bedtime_rounded,
                        color: AppColors.accent,
                      ),
                      tooltip: context.l10n.sleepTimerOn,
                      onPressed: onSleep,
                    ),
                  // Episodes and ⋮ More live in the bottom bar now — a second
                  // copy up here just split the same action across two places.
                  // Lock stays: it's the one control you want reachable without
                  // looking down at the bar you're about to hide.
                  IconButton(
                    icon: const Icon(
                      Icons.lock_open_rounded,
                      color: AppColors.textPrimary,
                    ),
                    tooltip: context.l10n.lockControls,
                    onPressed: onLock,
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.settings_rounded,
                      color: AppColors.textPrimary,
                    ),
                    tooltip: context.l10n.settingsTooltip,
                    onPressed: onSettings,
                  ),
                  if (onChat != null)
                    IconButton(
                      icon: const Icon(
                        Icons.chat_bubble_outline_rounded,
                        color: AppColors.textPrimary,
                      ),
                      tooltip: context.l10n.chat,
                      onPressed: onChat,
                    ),
                ],
              ),
            ),
          ),
        ),

        // Centre transport — episode step either side of play/pause. The ±10s
        // buttons used to live here, but they jumped a hardcoded 10s while
        // double-tap honoured the user's Double-tap skip setting, so the two
        // disagreed; seeking is covered by double-tap, drag-to-seek and the
        // MegaSkip pill, all of which read the same preference.
        Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (multiEpisode) ...[
                TransportButton(
                  icon: Icons.skip_previous_rounded,
                  label: context.l10n.previousEpisode,
                  onTap: onPrev,
                ),
                const SizedBox(width: 24),
              ],
              StreamBuilder<int?>(
                stream: c.player.stream.width,
                initialData: c.player.state.width,
                builder: (context, frame) {
                  return StreamBuilder<bool>(
                    stream: c.player.stream.buffering,
                    builder: (context, bSnap) {
                      final buffering = bSnap.data ?? c.player.state.buffering;
                      // While buffering, show the spinner IN PLACE OF the play/pause
                      // button — no more spinner-over-button overlap. 58px matches
                      // AnimatedPlayPause's disc exactly, so the episode arrows
                      // don't twitch every time playback stalls.
                      if (buffering) {
                        if ((frame.data ?? 0) <= 0) {
                          return const SizedBox(width: 58, height: 58);
                        }
                        return const SizedBox(
                          width: 58,
                          height: 58,
                          child: Center(
                            child: SizedBox(
                              width: 32,
                              height: 32,
                              child: CircularProgressIndicator(
                                color: AppColors.textPrimary,
                                strokeWidth: 3,
                              ),
                            ),
                          ),
                        );
                      }
                      return StreamBuilder<bool>(
                        stream: c.player.stream.playing,
                        builder: (context, snap) {
                          final playing = snap.data ?? c.player.state.playing;
                          return AnimatedPlayPause(
                            playing: playing,
                            onTap: () {
                              c.togglePlay();
                              onInteract();
                            },
                          );
                        },
                      );
                    },
                  );
                },
              ),
              if (multiEpisode) ...[
                const SizedBox(width: 24),
                TransportButton(
                  icon: Icons.skip_next_rounded,
                  label: context.l10n.nextEpisode2,
                  onTap: hasNext
                      ? () {
                          onNext();
                          onInteract();
                        }
                      : null,
                ),
              ],
            ],
          ),
        ),

        // Bottom: seek row + buttons. Rises into place as it fades in — the
        // motion reads as instant even when the tap resolves a beat later.
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: AnimatedSlide(
            offset: visible ? Offset.zero : const Offset(0, 0.14),
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            child: SafeArea(
              top: false,
              // Vertical inset only — the bottom one keeps the bar clear of the
              // gesture nav. See the top bar for why the horizontal cutout inset
              // is skipped: it lands on one edge only and pushed this whole block
              // sideways, leaving a fat gap on the camera side and a thin one
              // opposite. The camera sits mid-edge, well clear of this bar.
              left: false,
              right: false,
              child: Padding(
                // One margin for the whole block — timestamp, progress bar and
                // both button groups share it, so every edge lines up. Kept wide
                // so the controls sit clear of the screen edges.
                padding: EdgeInsets.fromLTRB(
                  symmetricChromePadding(
                    platform: Theme.of(context).platform,
                    base: 44,
                    paddingLeft: MediaQuery.paddingOf(context).left,
                    paddingRight: MediaQuery.paddingOf(context).right,
                  ),
                  0,
                  symmetricChromePadding(
                    platform: Theme.of(context).platform,
                    base: 44,
                    paddingLeft: MediaQuery.paddingOf(context).left,
                    paddingRight: MediaQuery.paddingOf(context).right,
                  ),
                  14,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Duration tracker (off-screen listener via StreamBuilder).
                    StreamBuilder<Duration>(
                      stream: c.player.stream.duration,
                      initialData: c.player.state.duration,
                      builder: (context, snap) {
                        final d = snap.data ?? duration;
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (d > Duration.zero) onDurationChanged(d);
                        });
                        return PlayerSeekBar(
                          controller: c,
                          duration: d > Duration.zero ? d : duration,
                          onInteract: onInteract,
                          // MegaSkip — manual jump-forward, riding the timestamp's
                          // line rather than a row of its own above it.
                          trailing: megaSkipEnabled
                              ? MegaSkipPill(
                                  seconds: megaSkipSeconds,
                                  onTap: onMegaSkip,
                                )
                              : null,
                        );
                      },
                    ),
                    const SizedBox(height: 2),
                    // Control bar under the progress bar: the pickers ride in one
                    // translucent group on the left, episode list + fit mode in
                    // another on the right. Two groups rather than seven floating
                    // chips — the split reads at a glance, and every button is the
                    // same width so nothing shifts as the video changes.
                    LayoutBuilder(
                      builder: (context, constraints) {
                        // Rendered from the user's saved arrangement rather than
                        // a fixed row. Untouched prefs give the defaults, which
                        // are the exact layout that shipped before the Settings
                        // screen existed — so nobody's bar moves unless they
                        // move it.
                        final left = barButtons(context, (barConfig.left).map(EntityId.new).toList());
                        final right = barButtons(context, (barConfig.right).map(EntityId.new).toList());
                        // Buttons are a uniform 48 (12 padding + 24 icon + 12)
                        // and each group adds 8 of its own, so the width the bar
                        // wants is arithmetic rather than something to measure.
                        const buttonWidth = 48.0;
                        const groupPadding = 8.0;
                        double groupWidth(int n) =>
                            n == 0 ? 0 : n * buttonWidth + groupPadding;
                        final wanted =
                            groupWidth(left.length) + groupWidth(right.length);

                        if (wanted <= constraints.maxWidth) {
                          return Row(
                            children: [
                              if (left.isNotEmpty) BarGroup(children: left),
                              const Spacer(),
                              if (right.isNotEmpty) BarGroup(children: right),
                            ],
                          );
                        }
                        // Narrower than the bar wants — portrait, or a bar the
                        // user has loaded up in Settings. The Spacer pins the
                        // groups to opposite edges and can't give any width back,
                        // so the right-hand group would run off-screen and take
                        // its buttons out of reach. Scroll the pair instead:
                        // everything stays tappable, and nothing about the
                        // landscape layout above changes.
                        return SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              if (left.isNotEmpty) BarGroup(children: left),
                              if (left.isNotEmpty && right.isNotEmpty)
                                const SizedBox(width: 8),
                              if (right.isNotEmpty) BarGroup(children: right),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
