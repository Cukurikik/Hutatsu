import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import 'player_controller.dart';
import 'player_controls_config.dart';
import 'danmaku_quick_button.dart';
import '../../l10n/l10n.dart';
import 'player_screen.dart';
import 'player_controls_widgets.dart';
import 'player_controls_overlay_bars.dart';

// The controls laid over the video: top bar, centre transport, bottom block.
class ControlsOverlay extends StatelessWidget {
  const ControlsOverlay({super.key,     required this.controller,
    required this.state,
    required this.showTitle,
    required this.duration,
    required this.onDurationChanged,
    required this.onInteract,
    required this.onBack,
    required this.onSpeed,
    required this.onAudioSubs,
    required this.onQuality,
    required this.onSources,
    required this.onLock,
    required this.onRotate,
    required this.portraitMode,
    required this.onSettings,
    required this.barConfig,
    required this.onZoom,
    required this.zoomLabel,
    required this.onPrev,
    required this.onNext,
    required this.onSleep,
    required this.sleepActive,
    required this.decoderLabel,
    required this.onDecoder,
    required this.onEpisodes,
    required this.megaSkipEnabled,
    required this.megaSkipSeconds,
    required this.onMegaSkip,
    this.onPip,
    this.onMinimize,
    this.onSwitchPlayer,
    required this.ambientActive,
    required this.onAmbientToggle,
    this.onChat,
    this.onDartCast,
    this.onInfo,
    this.infoOpen = false,
    this.showQuality = false,
    required this.onScreenshot,
    required this.onEnhance,
    required this.enhanceActive,
    required this.onColorProfile,
    required this.onEq,
    required this.eqActive,
    required this.onAbRepeat,
    required this.abRepeatActive,
    this.visible = true,
  });
  final PlayerCubit controller;
  final PlayerState state;
  final String? showTitle;
  final Duration duration;
  final ValueChanged<Duration> onDurationChanged;
  final VoidCallback onInteract;
  final VoidCallback onBack;
  final VoidCallback onSpeed;
  final VoidCallback onAudioSubs;
  final VoidCallback onQuality;
  final VoidCallback onSources;
  final VoidCallback onLock;
  final VoidCallback
  onRotate;
 // flip between locked landscape and locked portrait
  final bool portraitMode;
 // true while watching upright
  final VoidCallback onSettings;
  /// The user's control arrangement — which bar each control sits on, in what
  /// order. Drives both bars; anything not placed is reachable via ⋮ More.
  final PlayerControlsConfig barConfig;
  final VoidCallback onZoom;
  final String zoomLabel;
  final VoidCallback? onPrev;
 // null = no previous episode
  final VoidCallback onNext;
 // the screen decides: Up Next card or skip
  final VoidCallback onSleep;
  final bool sleepActive;
  final String decoderLabel;
 // current decoder short label (HW/HW+/SW/AUTO)
  final VoidCallback onDecoder;
 // opens the in-player decoder picker
  final VoidCallback? onEpisodes;
 // null = single episode (no picker)
  final bool megaSkipEnabled;
 // MegaSkip pill above the seek bar
  final int megaSkipSeconds;
  final VoidCallback onMegaSkip;
  final VoidCallback? onMinimize;
  final VoidCallback? onPip;
 // null = PiP unsupported (hide the button)
  final VoidCallback? onSwitchPlayer;
 // null = no other engine to switch to
  final bool
  ambientActive;
 // current state of the "Ambient player screen" setting
  final VoidCallback onAmbientToggle;
  final VoidCallback? onChat;
 // in-room chat toggle (null = no active room)
  /// Opens the additional pure-Dart cast panel (AirPlay/DLNA/
  /// Chromecast). Null hides the More-panel row; the native cast
  /// button is separate and unchanged.
  final VoidCallback? onDartCast;
  final VoidCallback? onInfo;
 // toggle the info panel (null = no fields picked)
  final bool infoOpen;
 // whether the info panel is currently shown
  final bool
  showQuality;
 // plain quality text on the top-bar right (with controls)
  final VoidCallback onScreenshot;
 // grab the current frame → gallery
  final VoidCallback onEnhance;
 // opens the video-enhancement (upscaler) picker
  final bool enhanceActive;
 // an upscaling preset is currently on
  final VoidCallback onColorProfile;
  final VoidCallback onEq;
  final bool eqActive;
  final VoidCallback onAbRepeat;
  final bool abRepeatActive;
 // opens the colour-profile picker
  final bool visible;
  /// Shared overflow panel (decoder / enhance / colour / snapshot / sleep /
  /// PiP). The fullscreen overlay and the portrait watch page open the same
  /// panel so the occasional actions live in exactly one place.
  static void showPlayerMorePanel({
    required BuildContext context,
    required VoidCallback onInteract,
    required String decoderLabel,
    required bool enhanceActive,
    required VoidCallback onDecoder,
    required VoidCallback onEnhance,
    required VoidCallback onColorProfile,
    required VoidCallback onScreenshot,
    required bool sleepActive,
    required VoidCallback onSleep,
    required VoidCallback? onPip,
    VoidCallback? onMinimize,
    required VoidCallback? onSwitchPlayer,
    required bool ambientActive,
    required VoidCallback onAmbientToggle,
    required VoidCallback onEq,
    required bool eqActive,
    required VoidCallback onAbRepeat,
    required bool abRepeatActive,
    bool animatePortraitEntrance = false,
    VoidCallback? onFullscreen,
    VoidCallback? onDartCast,
  }) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    onInteract();
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'More',
      barrierColor: Colors.black54,
      transitionDuration: reduced
          ? Duration.zero
          : const Duration(milliseconds: 240),
      pageBuilder: (ctx, _, _) {
        // A bottom sheet, like the Android player's More menu. Capped in width so
        // it doesn't stretch across a landscape screen.
        final size = MediaQuery.of(ctx).size;
        final w = size.width < 520 ? size.width : 520.0;
        return Align(
          alignment: Alignment.bottomCenter,
          child: Material(
            color: Colors.transparent,
            // Solid surface, not glass (C4 — glass lives only in the
            // dock): the More sheet is a panel; the video behind it is
            // not content the user reads through.
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(20),
                ),
                border: const Border(
                  top: BorderSide(color: AppColors.hairline),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: SafeArea(
                top: false,
                child: SizedBox(
                  width: w,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: size.height * 0.9),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 13, 8, 9),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  ctx.l10n.more,
                                  style: AppText.title,
                                ),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.close_rounded,
                                  color: AppColors.textSecondary,
                                ),
                                tooltip: ctx.l10n.close,
                                onPressed: () => Navigator.of(ctx).pop(),
                              ),
                            ],
                          ),
                        ),
                        const Divider(color: AppColors.hairline, height: 1),
                        const SizedBox(height: 4),
                        Flexible(
                          child: SingleChildScrollView(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (onFullscreen != null)
                                  MoreRow(
                                    icon: Icons.fullscreen,
                                    label: ctx.l10n.openingLayoutFullscreen,
                                    onTap: () {
                                      Navigator.pop(ctx);
                                      onFullscreen();
                                    },
                                  ),
                                MoreRow(
                                  icon: Icons.memory_rounded,
                                  label: ctx.l10n.decoderColon(decoderLabel),
                                  onTap: () {
                                    Navigator.pop(ctx);
                                    onDecoder();
                                  },
                                ),
                                MoreRow(
                                  icon: enhanceActive
                                      ? Icons.auto_awesome_rounded
                                      : Icons.auto_awesome_outlined,
                                  label: ctx.l10n.anime4kEnhancement,
                                  onTap: () {
                                    Navigator.pop(ctx);
                                    onEnhance();
                                  },
                                ),
                                MoreRow(
                                  icon: Icons.palette_outlined,
                                  label: ctx.l10n.colour,
                                  onTap: () {
                                    Navigator.pop(ctx);
                                    onColorProfile();
                                  },
                                ),
                                MoreRow(
                                  icon: eqActive
                                      ? Icons.equalizer_rounded
                                      : Icons.equalizer_outlined,
                                  label: ctx.l10n.audioEqualizer,
                                  onTap: () {
                                    Navigator.pop(ctx);
                                    onEq();
                                  },
                                ),
                                MoreRow(
                                  icon: abRepeatActive
                                      ? Icons.repeat_one_rounded
                                      : Icons.repeat_rounded,
                                  label: ctx.l10n.abRepeat,
                                  onTap: () {
                                    Navigator.pop(ctx);
                                    onAbRepeat();
                                  },
                                ),
                                MoreRow(
                                  icon: Icons.photo_camera_rounded,
                                  label: ctx.l10n.snapshot,
                                  onTap: () {
                                    Navigator.pop(ctx);
                                    onScreenshot();
                                  },
                                ),
                                MoreRow(
                                  icon: sleepActive
                                      ? Icons.bedtime_rounded
                                      : Icons.bedtime_outlined,
                                  label: ctx.l10n.sleepTimer,
                                  onTap: () {
                                    Navigator.pop(ctx);
                                    onSleep();
                                  },
                                ),
                                if (onMinimize != null)
                                  MoreRow(
                                    icon: Icons.close_fullscreen_rounded,
                                    label: 'Minimize player',
                                    onTap: () {
                                      Navigator.pop(ctx);
                                      onMinimize();
                                    },
                                  ),
                                if (onPip != null)
                                  MoreRow(
                                    icon: Icons.picture_in_picture_alt_rounded,
                                    label: ctx.l10n.pictureInPicture,
                                    onTap: () {
                                      Navigator.pop(ctx);
                                      onPip();
                                    },
                                  ),
                                if (onSwitchPlayer != null)
                                  MoreRow(
                                    icon: Icons.swap_horiz_rounded,
                                    label: ctx.l10n.switchPlayer,
                                    onTap: () {
                                      Navigator.pop(ctx);
                                      onSwitchPlayer();
                                    },
                                  ),
                                if (onDartCast != null)
                                  MoreRow(
                                    icon: Icons.cast_outlined,
                                    label: ctx.l10n.dartCastTitle,
                                    onTap: () {
                                      Navigator.pop(ctx);
                                      onDartCast();
                                    },
                                  ),
                                MoreRow(
                                  icon: ambientActive
                                      ? Icons.gradient_rounded
                                      : Icons.gradient_outlined,
                                  label: ambientActive
                                      ? ctx.l10n.ambientPlayer
                                      : '${ctx.l10n.ambientPlayer} · ${ctx.l10n.off}',
                                  onTap: () {
                                    Navigator.pop(ctx);
                                    onAmbientToggle();
                                  },
                                ),
                                // Quick danmaku toggle, always reachable
                                // here even while the arrangeable bar
                                // button is still Hidden. The sheet
                                // stays open so the switch flip is
                                // visible; state is shared with
                                // Settings via the same pref.
                                DanmakuQuickButton(
                                  style: DanmakuQuickStyle.moreRow,
                                  onInteract: onInteract,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      transitionBuilder: (ctx, anim, _, child) => reduced
          ? child
          : SlideTransition(
              position: Tween(begin: const Offset(0, 1), end: Offset.zero)
                  .animate(
                    CurvedAnimation(parent: anim, curve: Curves.easeOutCubic),
                  ),
              child: child,
            ),
    );
  }
  @override
  Widget build(BuildContext context) => buildBody(context);
}
// ─────────────────────────────────────────────────────────────────────────────
// Seek row — current time + slider (stream-bound) + total time.
// ─────────────────────────────────────────────────────────────────────────────

/// Fades its child in once the first video frame is up — or playback has
/// started, so audio-only media (no frame, ever) isn't left without a title.
/// Latches: a later source switch resetting the width doesn't hide it again.
class ShowAfterFirstFrame extends StatefulWidget {
  const ShowAfterFirstFrame({super.key, required this.controller, required this.child});

  final PlayerCubit controller;
  final Widget child;

  @override
  State<ShowAfterFirstFrame> createState() => ShowAfterFirstFrameState();
}
class ShowAfterFirstFrameState extends State<ShowAfterFirstFrame> {
  late bool psShown = ready();
  final psSubs = <StreamSubscription<Object?>>[];

  bool ready() {
    final p = widget.controller.player.state;
    return (p.width ?? 0) > 0 || p.playing;
  }

  void check() {
    if (!psShown && mounted && ready()) setState(() => psShown = true);
  }

  @override
  void initState() {
    super.initState();
    final s = widget.controller.player.stream;
    psSubs
      ..add(s.width.listen((_) => check()))
      ..add(s.playing.listen((_) => check()));
  }

  @override
  void dispose() {
    for (final sub in psSubs) {
      sub.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: psShown ? 1 : 0,
    duration: const Duration(milliseconds: 250),
    child: widget.child,
  );
}
