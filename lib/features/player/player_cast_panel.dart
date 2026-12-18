import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../core/di/injector.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/cast/cast_controller.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Chromecast transport, shown while casting.

class CastRemotePanel extends StatefulWidget {
  const CastRemotePanel({super.key,     required this.deviceName,
    required this.showTitle,
    required this.cover,
    required this.onBack,
    required this.onStop,
    required this.onSources,
    required this.onAudioSubs,
    this.loadError,
  });

  final String deviceName;
  final String? showTitle;
  final ImageUrl? cover;
  final String? loadError;
  final VoidCallback onBack;
  final VoidCallback onStop;
  final VoidCallback onSources;
  final VoidCallback onAudioSubs;

  @override
  State<CastRemotePanel> createState() => CastRemotePanelState();
}

class CastRemotePanelState extends State<CastRemotePanel> {
  // While the user drags the seek thumb, hold the value locally so the live
  // cast position stream doesn't yank it back.
  double? dragMs;

  static String fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return d.inHours > 0 ? '${d.inHours}:$m:$s' : '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black.withValues(alpha: 0.92),
      child: SafeArea(
        child: Column(
          children: [
            // Top bar — back + "Casting to <TV>" heading.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back, color: AppColors.textPrimary),
                    tooltip: context.l10n.back,
                    onPressed: widget.onBack,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.cast_connected,
                              color: AppColors.accent,
                              size: 18,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Casting to ${widget.deviceName}',
                              style: AppText.caption.copyWith(
                                color: AppColors.accent,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        if (widget.showTitle != null)
                          Text(
                            widget.showTitle!,
                            style: AppText.headline.copyWith(
                              color: AppColors.textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Poster + transport (or error). Landscape + the extra source /
            // caption buttons leave ~195px here — hide the poster then, and
            // scroll if even the controls don't fit.
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: widget.loadError != null
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 32,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.cast_connected,
                                      color: AppColors.textPrimary.withValues(alpha: 0.38),
                                      size: 56,
                                    ),
                                    const SizedBox(height: 20),
                                    Text(
                                      "This source can't be cast — try another source.",
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: AppColors.textPrimary.withValues(alpha: 0.7),
                                        fontSize: 16,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : AnimatedBuilder(
                              animation: sl<CastController>(),
                              builder: (context, _) {
                                final castCtrl = sl<CastController>();
                                final isPlaying = castCtrl.isPlaying;
                                // Poster (120) + gap (24) + transport (72).
                                final showPoster =
                                    widget.cover != null &&
                                    widget.cover!.isNotEmpty &&
                                    constraints.maxHeight >= 280;
                                return Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    if (showPoster)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 24,
                                        ),
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          child: CachedNetworkImage(
                                            imageUrl: widget.cover!,
                                            height: 120,
                                            fit: BoxFit.contain,
                                            errorWidget: (_, _, _) =>
                                                const SizedBox.shrink(),
                                          ),
                                        ),
                                      ),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          iconSize: 40,
                                          icon: const Icon(
                                            Icons.replay_10,
                                            color: AppColors.textPrimary,
                                          ),
                                          tooltip:
                                              context.l10n.rewind10Seconds,
                                          onPressed: () {
                                            final target =
                                                castCtrl.position -
                                                const Duration(seconds: 10);
                                            castCtrl.seek(
                                              target < Duration.zero
                                                  ? Duration.zero
                                                  : target,
                                            );
                                          },
                                        ),
                                        const SizedBox(width: 24),
                                        IconButton(
                                          iconSize: 56,
                                          icon: Icon(
                                            isPlaying
                                                ? Icons.pause_circle_filled
                                                : Icons.play_circle_filled,
                                            color: AppColors.textPrimary,
                                          ),
                                          tooltip: isPlaying
                                              ? 'Pause'
                                              : 'Play',
                                          onPressed: () => isPlaying
                                              ? castCtrl.pause()
                                              : castCtrl.play(),
                                        ),
                                        const SizedBox(width: 24),
                                        IconButton(
                                          iconSize: 40,
                                          icon: const Icon(
                                            Icons.forward_10,
                                            color: AppColors.textPrimary,
                                          ),
                                          tooltip:
                                              context.l10n.forward10Seconds,
                                          onPressed: () {
                                            final dur = castCtrl.duration;
                                            final target =
                                                castCtrl.position +
                                                const Duration(seconds: 10);
                                            castCtrl.seek(
                                              dur > Duration.zero &&
                                                      target > dur
                                                  ? dur
                                                  : target,
                                            );
                                          },
                                        ),
                                      ],
                                    ),
                                  ],
                                );
                              },
                            ),
                    ),
                  );
                },
              ),
            ),

            // Seek bar + stop button at the bottom.
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: AnimatedBuilder(
                animation: sl<CastController>(),
                builder: (context, _) {
                  final castCtrl = sl<CastController>();
                  final pos = castCtrl.position;
                  final dur = castCtrl.duration;
                  final totalMs = dur.inMilliseconds > 0
                      ? dur.inMilliseconds.toDouble()
                      : 1.0;
                  final posMs = pos.inMilliseconds
                      .clamp(0, totalMs.toInt())
                      .toDouble();
                  final value = (dragMs ?? posMs).clamp(0.0, totalMs);

                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Time + seek bar + total — hidden when load failed.
                      if (widget.loadError == null) ...[
                        Row(
                          children: [
                            Text(
                              fmt(Duration(milliseconds: value.round())),
                              style: AppText.caption.copyWith(
                                color: AppColors.textPrimary,
                              ),
                            ),
                            Expanded(
                              child: SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  activeTrackColor: AppColors.accent,
                                  inactiveTrackColor: AppColors.textPrimary.withValues(alpha: 0.24),
                                  thumbColor: AppColors.textPrimary,
                                  overlayColor: AppColors.accentSoft,
                                  trackHeight: 3,
                                  thumbShape: const RoundSliderThumbShape(
                                    enabledThumbRadius: 7,
                                  ),
                                  overlayShape: const RoundSliderOverlayShape(
                                    overlayRadius: 16,
                                  ),
                                ),
                                child: Slider(
                                  min: 0,
                                  max: totalMs,
                                  value: value,
                                  onChangeStart: dur <= Duration.zero
                                      ? null
                                      : (v) => setState(() => dragMs = v),
                                  onChanged: dur <= Duration.zero
                                      ? null
                                      : (v) => setState(() => dragMs = v),
                                  onChangeEnd: dur <= Duration.zero
                                      ? null
                                      : (v) {
                                          castCtrl.seek(
                                            Duration(milliseconds: v.round()),
                                          );
                                          setState(() => dragMs = null);
                                        },
                                ),
                              ),
                            ),
                            Text(
                              fmt(dur),
                              style: AppText.caption.copyWith(
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                      ],

                      Row(
                        children: [
                          Expanded(
                            child: TextButton.icon(
                              onPressed: widget.onSources,
                              icon: Icon(
                                Icons.dns_outlined,
                                color: AppColors.textPrimary.withValues(alpha: 0.7),
                                size: 18,
                              ),
                              label: Text(
                                context.l10n.sources,
                                style: TextStyle(color: AppColors.textPrimary.withValues(alpha: 0.7)),
                              ),
                              style: TextButton.styleFrom(
                                backgroundColor: AppColors.textPrimary.withValues(alpha: 0.12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextButton.icon(
                              onPressed: widget.onAudioSubs,
                              icon: Icon(
                                Icons.subtitles_outlined,
                                color: AppColors.textPrimary.withValues(alpha: 0.7),
                                size: 18,
                              ),
                              label: Text(
                                context.l10n.audioSubs,
                                style: TextStyle(color: AppColors.textPrimary.withValues(alpha: 0.7)),
                              ),
                              style: TextButton.styleFrom(
                                backgroundColor: AppColors.textPrimary.withValues(alpha: 0.12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),

                      // Stop casting button — always visible.
                      TextButton.icon(
                        onPressed: widget.onStop,
                        icon: Icon(
                          Icons.cast,
                          color: AppColors.textPrimary.withValues(alpha: 0.7),
                          size: 18,
                        ),
                        label: Text(
                          'Stop casting',
                          style: TextStyle(color: AppColors.textPrimary.withValues(alpha: 0.7)),
                        ),
                        style: TextButton.styleFrom(
                          backgroundColor: AppColors.textPrimary.withValues(alpha: 0.12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Brightness / volume HUD — a compact dark side-rail bar with a percentage on
// top, a vertical fill track and an icon at the bottom, pinned to the half being
// swiped while the user drags (MX Player / CloudStream-style).
// ─────────────────────────────────────────────────────────────────────────────
