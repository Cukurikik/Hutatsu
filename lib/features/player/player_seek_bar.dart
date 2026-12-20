import 'dart:async';
import 'player_controls_ur5.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/di/injector.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/app_mode.dart';
import 'chapter_markers.dart';
import 'player_controller.dart';
import 'seek_preview.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Scrubber row, its buffered-range track and the thumbnail preview bubble.

class PlayerSeekBar extends StatefulWidget {
  const PlayerSeekBar({
    super.key,
    required this.controller,
    required this.duration,
    required this.onInteract,
    this.onScrubbingChanged,
    this.trailing,
  });

  final PlayerCubit controller;
  final Duration duration;
  final VoidCallback onInteract;
  final ValueChanged<bool>? onScrubbingChanged; // UR5 auto-hide hold

  /// Sits at the far end of the timestamp's line (the MegaSkip pill). Riding
  /// the same row costs no extra height — it used to own a line to itself,
  /// which pushed it well clear of the bar it belongs to.
  final Widget? trailing;

  @override
  State<PlayerSeekBar> createState() => SeekRowState();
}

class SeekRowState extends State<PlayerSeekBar> {
  // While the user is dragging the thumb, hold the value locally so the live
  // position stream doesn't yank it back (which made it feel un-draggable).
  double? dragMs;

  // The live thumb only creeps forward, but the raw position stream fires ~once
  // per decoded frame — so the whole Slider (with its custom buffered track)
  // rebuilt every frame while the controls were up, dragging the panel down to
  // a GPU-bound ~20fps. Sample to ~4Hz: invisible for a slowly-advancing thumb,
  // and scrubbing stays perfectly smooth because it runs off dragMs, not this.
  late final Stream<Duration> livePosition = widget
      .controller
      .player
      .stream
      .position
      .map((p) => Duration(milliseconds: (p.inMilliseconds ~/ 250) * 250))
      .distinct();

  // Tap the right-hand time to flip between total duration and remaining time
  // (a negative countdown, e.g. "−1:00"), CloudStream-style.
  bool showRemaining = false;

  SeekPreview? psPreview;
  ResourceUri? prewarmedUri;

  bool get supportsOnlinePreview {
    if (!Platform.isAndroid || sl<AppMode>().isTv) return false;
    final scheme = Uri.tryParse(widget.controller.previewUri ?? '')?.scheme;
    return scheme == 'https' || scheme == 'http';
  }

  void maybePrewarm() {
    if (widget.duration <= Duration.zero || dragMs != null) return;
    final c = widget.controller;
    final uri = c.previewUri;
    if (uri == null || uri == prewarmedUri || c.isLocalMedia) return;
    if (!supportsOnlinePreview) return;
    prewarmedUri = uri;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (dragMs == null) {
        ensurePreview();
        warmPreview(c.player.state.position);
      }
    });
  }

  void warmPreview(Duration position) {
    psPreview?.warm(
      position,
      duration: widget.duration,
      isBuffering: () => widget.controller.player.state.buffering,
    );
  }

  bool get previewEnabled {
    final c = widget.controller;
    if (c.previewUri == null) return false;
    return c.isLocalMedia || supportsOnlinePreview;
  }

  void ensurePreview() {
    final c = widget.controller;
    if (!previewEnabled) {
      psPreview?.dispose();
      psPreview = null;
      return;
    }
    // Recreate if the active source changed (quality/source switch) so we don't
    // preview a stale URL.
    if (psPreview != null && psPreview!.uri != c.previewUri) {
      psPreview!.dispose();
      psPreview = null;
    }
    psPreview ??= SeekPreview(
      uri: c.previewUri!,
      headers: c.previewHeaders,
      local: c.isLocalMedia,
    );
  }

  void requestPreview(double ms) =>
      psPreview?.request(Duration(milliseconds: ms.round()));

  @override
  void dispose() {
    psPreview?.dispose();
    super.dispose();
  }

  String fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    final h = d.inHours;
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    maybePrewarm();
    final totalMs = widget.duration.inMilliseconds;
    final max = totalMs > 0 ? totalMs.toDouble() : 1.0;
    // Playback time runs left to right even when the app language is RTL.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: StreamBuilder<Duration>(
        stream: livePosition,
        initialData: widget.controller.player.state.position,
        builder: (context, snap) {
          final streamMs = (snap.data ?? Duration.zero).inMilliseconds
              .clamp(0, max.toInt())
              .toDouble();
          // Use the drag value while scrubbing, else the live position.
          final value = (dragMs ?? streamMs).clamp(0.0, max);
          final shownPos = Duration(milliseconds: value.round());
          // Chapter markers (UX14): labelled opening/ending/recap segments
          // from the skip data already fetched for this episode. Shown
          // regardless of the skip-button toggle — markers are information,
          // the toggles only govern automation and the skip pill.
          final chapters = buildChapterMarkers(
            widget.controller.currentSkips,
            widget.duration,
          );
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Elapsed / total sits above the bar so the bar itself can run the
              // full width — easier to scrub, and it reads as one clean line.
              // Tapping still flips the total for a remaining countdown. Anything
              // passed as [trailing] shares this line at the far end.
              Row(
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      setState(() => showRemaining = !showRemaining);
                      widget.onInteract();
                    },
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      // Same translucent chip as the button groups, so the whole
                      // bottom block reads as one set of parts.
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          child: Text(
                            '${fmt(shownPos)} / ${showRemaining ? '-${fmt(widget.duration - shownPos)}' : fmt(widget.duration)}',
                            style: AppText.caption.copyWith(
                              color: AppColors.textPrimary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              height: 1.1,
                              letterSpacing: 0.3,
                              // Fixed-width digits: without these the label twitches
                              // every time a 1 ticks past, since 1 is narrower than
                              // the rest in a proportional face.
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (widget.trailing != null) ...[
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: widget.trailing!,
                    ),
                  ],
                ],
              ),
              SizedBox(
                width: double.infinity,
                child: LayoutBuilder(
                  builder: (context, cons) {
                    final w = cons.maxWidth;
                    final frac = max > 0 ? (value / max).clamp(0.0, 1.0) : 0.0;
                    final bubbleW = seekPreviewBubbleWidth(w);
                    final left = seekPreviewBubbleLeft(
                      fraction: frac,
                      trackWidth: w,
                      bubbleWidth: bubbleW,
                    );
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        SizedBox(
                          width: w,
                          child: StreamBuilder<Duration>(
                            stream: widget.controller.player.stream.buffer,
                            builder: (context, bufSnap) {
                              final bufMs = (bufSnap.data ?? Duration.zero)
                                  .inMilliseconds;
                              final bufferedFrac = totalMs > 0
                                  ? (bufMs / totalMs).clamp(0.0, 1.0)
                                  : 0.0;
                              return SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  activeTrackColor: AppColors.accent,
                                  inactiveTrackColor: AppColors.textPrimary.withValues(alpha: 0.24),
                                  trackShape: BufferedSliderTrackShape(
                                    buffered: bufferedFrac,
                                    bufferedColor: AppColors.textPrimary.withValues(
                                      alpha: 0.55,
                                    ),
                                    marks: [
                                      if (totalMs > 0)
                                        ...widget.controller.abRepeat.value
                                            .markerFractions(widget.duration),
                                      for (final m in chapters) ...[
                                        m.startFraction,
                                        m.endFraction,
                                      ],
                                    ],
                                    segments: [
                                      for (final m in chapters)
                                        (m.startFraction, m.endFraction),
                                    ],
                                  ),
                                  thumbColor: AppColors.textPrimary,
                                  overlayColor: AppColors.accentSoft,
                                  trackHeight: 6,
                                  // Thumb grows while scrubbing (YouTube-style).
                                  thumbShape: RoundSliderThumbShape(
                                    enabledThumbRadius: dragMs != null
                                        ? 11
                                        : 7,
                                  ),
                                  overlayShape: const RoundSliderOverlayShape(
                                    overlayRadius: 18,
                                  ),
                                ),
                                child: Slider(
                                  min: 0,
                                  max: max,
                                  value: value,
                                  // Replaces the default inset — half the overlay
                                  // width (~18px) horizontally, the overlay height
                                  // vertically, which was most of the dead space
                                  // around the bar. Horizontal is the thumb radius
                                  // exactly: the thumb centres on the track's end,
                                  // so anything less and half the dot hangs past
                                  // the line the chips above and below sit on.
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 6,
                                  ),
                                  onChangeStart: totalMs <= 0
                                      ? null
                                      : (v) {
                                          ensurePreview();
                                          setState(() => dragMs = v);
                                          requestPreview(v);
                                          widget.onInteract();
                                        },
                                  onChanged: totalMs <= 0
                                      ? null
                                      : (v) {
                                          setState(() => dragMs = v);
                                          requestPreview(v);
                                          widget.onInteract();
                                        },
                                  onChangeEnd: totalMs <= 0
                                      ? null
                                      : (v) {
                                          final position = Duration(
                                            milliseconds: v.round(),
                                          );
                                          widget.controller.seekTo(position);
                                          setState(() => dragMs = null);
                                          warmPreview(position);
                                          widget.onInteract();
                                        },
                                ),
                              );
                            },
                          ),
                        ),
                        if (dragMs != null)
                          Positioned(
                            left: left,
                            bottom: 26,
                            width: bubbleW,
                            child: PreviewBubble(
                              preview: psPreview,
                              time: fmt(shownPos),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
              if (chapters.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: ChapterMarkerChips(
                    markers: chapters,
                    position: shownPos,
                    onJump: (m) {
                      widget.controller.seekTo(m.start);
                      widget.onInteract();
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Seek-bar track that draws three layers like YouTube/Netflix: faint
/// background (unbuffered), a lighter "buffered" layer up to [buffered]
/// (fetched-ahead), and the accent played layer up to the thumb.
class BufferedSliderTrackShape extends SliderTrackShape
    with BaseSliderTrackShape {
  BufferedSliderTrackShape({
    required this.buffered,
    required this.bufferedColor,
    this.marks = const [],
    this.segments = const [],
  });

  /// Buffered fraction in [0, 1].
  final double buffered;
  final Color bufferedColor;

  /// Chapter/skip marker fractions in [0, 1] (AniSkip OP/ED boundaries),
  /// drawn as small notches poking above/below the track.
  final List<double> marks;

  /// Chapter spans as (start, end) fractions in [0, 1], shaded over the
  /// track so opening/ending/recap read as segments, not just boundaries.
  final List<(double, double)> segments;

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
    double additionalActiveTrackHeight = 2,
  }) {
    final rect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    final radius = Radius.circular(rect.height / 2);
    final canvas = context.canvas;

    // 1. Background (unbuffered remainder).
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, radius),
      Paint()..color = sliderTheme.inactiveTrackColor ?? AppColors.textPrimary.withValues(alpha: 0.24),
    );

    // 2. Buffered (fetched ahead).
    if (buffered > 0) {
      final bw = rect.width * buffered.clamp(0.0, 1.0);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(rect.left, rect.top, bw, rect.height),
          radius,
        ),
        Paint()..color = bufferedColor,
      );
    }

    // 3. Played (up to the thumb).
    final activeRight = thumbCenter.dx.clamp(rect.left, rect.right);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(rect.left, rect.top, activeRight, rect.bottom),
        radius,
      ),
      Paint()..color = sliderTheme.activeTrackColor ?? AppColors.accent,
    );

    // 3b. Chapter segments (opening/ending/recap spans) shaded over the
    // fill so the span itself is visible before and after the playhead.
    if (segments.isNotEmpty) {
      final segPaint = Paint()
        ..color = AppColors.star.withValues(alpha: 0.55);
      for (final (a, b) in segments) {
        final left = rect.left + rect.width * a.clamp(0.0, 1.0);
        final right = rect.left + rect.width * b.clamp(0.0, 1.0);
        if (right <= left) continue;
        canvas.drawRect(
          Rect.fromLTRB(left, rect.top, right, rect.bottom),
          segPaint,
        );
      }
    }

    // 4. Chapter / skip markers (AniSkip OP/ED boundaries) — small notches
    // that overhang the track so they read as markers, not part of the fill.
    if (marks.isNotEmpty) {
      final markPaint = Paint()..color = AppColors.textPrimary.withValues(alpha: 0.95);
      final h = rect.height + 4;
      for (final m in marks) {
        final x = rect.left + rect.width * m.clamp(0.0, 1.0);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(x, rect.center.dy),
              width: 3,
              height: h,
            ),
            const Radius.circular(1.5),
          ),
          markPaint,
        );
      }
    }
  }
}

/// Floating thumbnail shown above the seek-bar thumb while scrubbing. Shows the
/// preview frame once one is available, with a spinner in the box while it's
/// still loading, and the target time beneath it. On sources that can't be
/// previewed at all — or that fail to answer for a few seconds — it falls
/// back to a plain time bubble (no box, no spinner) instead of spinning
/// forever.
class PreviewBubble extends StatelessWidget {
  const PreviewBubble({
    super.key,
    required this.preview,
    required this.time,
    this.width = 168,
    this.delta = '',
  });

  final SeekPreview? preview;
  final String time;
  final double width; // UR5: adaptif trek sempit
  final String delta; // UR5: "+1:23" dari posisi awal drag

  @override
  Widget build(BuildContext context) {
    final p = preview;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (p != null)
          ValueListenableBuilder<bool>(
            valueListenable: p.timedOut,
            builder: (context, timedOut, _) {
              if (timedOut) return const SizedBox.shrink();
              return ValueListenableBuilder<Uint8List?>(
                valueListenable: p.frame,
                builder: (context, bytes, _) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        width: width,
                        height: width * 9 / 16,
                        color: Colors.black,
                        child: bytes == null
                            ? const Center(
                                child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              )
                            : Image.memory(
                                bytes,
                                fit: BoxFit.cover,
                                gaplessPlayback: true,
                              ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.8),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            child: Text(
              delta.isEmpty ? time : '$time  $delta',
              style: AppText.caption.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Small bits.
// ─────────────────────────────────────────────────────────────────────────────

// Netflix-style "Skip intro/ending" pill — fades + slides up when it appears
// (it's mounted only while inside an AniSkip interval), with a ripple + a
// premium rounded look. A press-scale gives tactile feedback.
