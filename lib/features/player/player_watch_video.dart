// God-file ronde 4: bagian dari PlayerWatchPageState yang diekstrak jadi library
// terpisah (extension), tanpa perubahan perilaku.
import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';
import 'watch_page_info.dart';
import 'watch_page_motion.dart';
import 'player_watch_page.dart';
import 'player_watch_button.dart';

extension PlayerWatchPageStateVideo on PlayerWatchPageState {
  void settled(bool commit) {
    if (commit) {
      widget.onMinimize?.call();
      // If the host refused (nothing to dock), return to the full page.
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        minimize.value = 0;
        setMinimizing(false);
      }
    } else {
      minimize.value = 0;
      restoreFrom = null;
      setMinimizing(false);
    }
  }
  /// Back chevron: the same morph, without a finger.
  void minimizeByTap() {
    // Only a move that is actually running blocks this; a stale flag must not.
    if (settle.isAnimating || widget.onMinimize == null) return;
    setMinimizing(true);
    finishMinimize(0, commit: true);
  }
  Widget videoCard(double h, double sideInset) {
    return Padding(
      // SafeArea already clears the status bar — no double inset.
      padding: EdgeInsets.fromLTRB(sideInset, 4, sideInset, 0),
      child: ClipRRect(
        borderRadius: widget.edgeToEdge
            ? BorderRadius.zero
            : BorderRadius.circular(18),
        child: SizedBox(
          key: const ValueKey('watch-video'),
          height: h,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              widget.video,
              if (!frameUp && widget.loadingOverlay != null)
                Positioned.fill(child: widget.loadingOverlay!),
              const Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 64,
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
              const Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                height: 110,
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
              Positioned.fill(
                child: LayoutBuilder(
                  builder: (context, constraints) => GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTapUp: (details) =>
                        tapVideo(details, constraints.maxWidth),
                    onLongPressStart: widget.onHoldSpeedChanged == null
                        ? null
                        : (_) => startSpeedHold(),
                    onLongPressEnd: widget.onHoldSpeedChanged == null
                        ? null
                        : (_) => endSpeedHold(),
                    onLongPressCancel: widget.onHoldSpeedChanged == null
                        ? null
                        : () => endSpeedHold(),
                  ),
                ),
              ),
              Positioned.fill(
                key: const ValueKey('watch-seek-feedback'),
                child: IgnorePointer(
                  child: videoSeekSide == 0
                      ? const SizedBox.shrink()
                      : Align(
                          alignment: Alignment(
                            videoSeekSide < 0 ? -.65 : .65,
                            0,
                          ),
                          child: videoGestureLabel(
                            '${videoSeekSide < 0 ? '−' : '+'}${videoSeekSeconds}s',
                          ),
                        ),
                ),
              ),
              Positioned(
                key: const ValueKey('watch-speed-feedback'),
                top: 12,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: holdingSpeed
                      ? Center(child: videoGestureLabel('2×', speed: true))
                      : const SizedBox.shrink(),
                ),
              ),
              Positioned(
                top: 6,
                left: 6,
                child: AnimatedOpacity(
                  opacity: wpControlsVisible ? 1 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: IgnorePointer(
                    ignoring: !wpControlsVisible,
                    child: WatchPlayerButton(
                      key: const ValueKey('watch-back'),
                      icon: Icons.arrow_back_ios_new_rounded,
                      label: context.l10n.back,
                      size: 32,
                      iconSize: 18,
                      onTap: widget.onMinimize != null
                          ? minimizeByTap
                          : widget.onBack,
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                bottom: 60,
                child: StreamBuilder<bool>(
                  stream: widget.bufferingStream,
                  initialData: widget.initialBuffering,
                  builder: (context, snapshot) {
                    if (!frameUp) return const SizedBox.shrink();
                    final busy = widget.loading || snapshot.data == true;
                    return AnimatedOpacity(
                      opacity: wpControlsVisible || busy ? 1 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: IgnorePointer(
                        ignoring: !wpControlsVisible && !busy,
                        child: Align(
                          alignment: const Alignment(0, 0.5),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Visibility(
                                visible: wpControlsVisible,
                                maintainState: true,
                                maintainAnimation: true,
                                maintainSize: true,
                                child: WatchPlayerButton(
                                  icon: Icons.skip_previous_rounded,
                                  label: context.l10n.previousEpisode,
                                  size: 44,
                                  iconSize: 24,
                                  onTap: widget.hasPrevious
                                      ? widget.onPrevious
                                      : null,
                                ),
                              ),
                              const SizedBox(width: 16),
                              WatchPlayerButton(
                                key: const ValueKey('watch-play'),
                                icon: playing
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                label: busy
                                    ? context.l10n.loading
                                    : (playing
                                          ? context.l10n.pause
                                          : context.l10n.play),
                                size: 56,
                                iconSize: 32,
                                busy: busy,
                                onTap: busy
                                    ? null
                                    : () {
                                        widget.onTogglePlay();
                                        armHide();
                                      },
                              ),
                              const SizedBox(width: 16),
                              Visibility(
                                visible: wpControlsVisible,
                                maintainState: true,
                                maintainAnimation: true,
                                maintainSize: true,
                                child: WatchPlayerButton(
                                  icon: Icons.skip_next_rounded,
                                  label: context.l10n.nextEpisode,
                                  size: 44,
                                  iconSize: 24,
                                  onTap: widget.nextTitle != null
                                      ? widget.onNext
                                      : null,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              if (widget.loadingStatus != null)
                Positioned(
                  top: 12,
                  left: 50,
                  right: 50,
                  child: IgnorePointer(
                    child: Text(
                      widget.loadingStatus!,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.caption.copyWith(
                        color: Colors.white,
                        shadows: const [
                          Shadow(blurRadius: 6, color: Colors.black),
                        ],
                      ),
                    ),
                  ),
                ),
              if (widget.skipOverlay case final overlay?)
                PositionedDirectional(
                  end: 12,
                  bottom: 48,
                  child: overlay(wpControlsVisible),
                ),
              if (widget.nextUpOverlay case final overlay?)
                PositionedDirectional(
                  start: 12,
                  bottom: wpControlsVisible ? 56 : 12,
                  child: overlay(wpControlsVisible),
                ),
              Positioned(left: 0, right: 0, bottom: 0, child: seekRow()),
            ],
          ),
        ),
      ),
    );
  }
  /// Seek row rebuilds at ~4Hz off the sampled position (not per frame).
  Widget seekRow() {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: AnimatedOpacity(
        opacity: wpControlsVisible ? 1 : 0,
        duration: const Duration(milliseconds: 200),
        child: IgnorePointer(
          ignoring: !wpControlsVisible,
          child: StreamBuilder<Duration?>(
            stream: widget.durationStream,
            initialData: widget.initialDuration,
            builder: (context, durSnap) {
              final total = durSnap.data ?? Duration.zero;
              return StreamBuilder<Duration>(
                stream: sampledPosition,
                initialData: widget.initialPosition,
                builder: (context, posSnap) {
                  final pos = posSnap.data ?? Duration.zero;
                  final maxMs = total.inMilliseconds > 0
                      ? total.inMilliseconds.toDouble()
                      : 1.0;
                  final value = (dragMs ?? pos.inMilliseconds.toDouble())
                      .clamp(0.0, maxMs);
                  final shown = Duration(milliseconds: value.round());
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            SizedBox(
                              height: 24,
                              child: SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  activeTrackColor: AppColors.accent,
                                  inactiveTrackColor: Colors.white.withValues(
                                    alpha: 0.35,
                                  ),
                                  thumbColor: AppColors.accent,
                                  thumbShape: const RoundSliderThumbShape(
                                    enabledThumbRadius: 5,
                                  ),
                                  overlayShape: const RoundSliderOverlayShape(
                                    overlayRadius: 10,
                                  ),
                                  trackHeight: 3,
                                  trackShape:
                                      const RectangularSliderTrackShape(),
                                ),
                                child: Slider(
                                  padding: EdgeInsets.zero,
                                  value: value,
                                  max: maxMs,
                                  onChangeStart: (v) {
                                    startPreview();
                                    setState(() => dragMs = v);
                                    wpPreview?.request(
                                      Duration(milliseconds: v.round()),
                                    );
                                  },
                                  onChanged: (v) {
                                    setState(() => dragMs = v);
                                    wpPreview?.request(
                                      Duration(milliseconds: v.round()),
                                    );
                                  },
                                  onChangeEnd: (v) {
                                    widget.onSeek(
                                      Duration(milliseconds: v.round()),
                                    );
                                    setState(() => dragMs = null);
                                  },
                                ),
                              ),
                            ),
                            if (dragMs != null)
                              Positioned(
                                left:
                                    ((value / maxMs) *
                                                (MediaQuery.sizeOf(
                                                      context,
                                                    ).width -
                                                    32) -
                                            84)
                                        .clamp(
                                          0.0,
                                          MediaQuery.sizeOf(context).width -
                                              32 -
                                              168,
                                        ),
                                bottom: 30,
                                width: 168,
                                child: ScrubBubble(
                                  preview: wpPreview,
                                  time: formatWatchTime(shown),
                                ),
                              ),
                          ],
                        ),
                        SizedBox(
                          // Visual row stays 32dp so the seek bar does
                          // not move; the fullscreen button overflows
                          // to a full 48dp touch target.
                          height: 32,
                          child: Row(
                            children: [
                              Text(
                                '${formatWatchTime(shown)} / ${formatWatchTime(total)}',
                                style: AppText.caption.copyWith(
                                  color: Colors.white,
                                  fontSize: 13,
                                ),
                              ),
                              const Spacer(),
                              SizedBox(
                                width: 48,
                                height: 32,
                                child: OverflowBox(
                                maxHeight: 48,
                                child: MergeSemantics(
                                child: Semantics(
                                  label: context.l10n.readerFullscreen,
                                  child: IconButton(
                                tooltip: context.l10n.readerFullscreen,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints.tightFor(
                                  width: 48,
                                  height: 48,
                                ),
                                icon: const Icon(
                                  Icons.fullscreen_rounded,
                                  color: Colors.white,
                                  size: 24,
                                ),
                                onPressed: () {
                                  flushVideoSeek();
                                  widget.onFullscreen();
                                },
                                  ),
                                ),
                                ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
  // ── Info ─────────────────────────────────────────────────────────────────

  bool get titleShown => frameUp || widget.loadingOverlay == null;
  Widget wpInfo() {
    final l10n = context.l10n;
    // CustomScrollView + SliverList: a 1000-episode title only builds the
    // rows on screen instead of inflating every thumbnail up front (that
    // eager Column is what froze One Piece on entry).
    return WatchPageChange(
      value: grid,
      move: false,
      child: CustomScrollView(
        controller: scroll,
        slivers: [
          SliverToBoxAdapter(
            child: Stack(
              children: [
                ambientBackdrop(belowVideo: true),
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AnimatedOpacity(
                        // Episode name stays hidden behind the startup loader
                        // (space is kept so nothing jumps when it appears).
                        opacity: titleShown ? 1 : 0,
                        duration: const Duration(milliseconds: 250),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: WatchPageChange(
                            value: widget.header.title,
                            child: Text(
                              widget.header.title,
                              style: AppText.headline.copyWith(
                                color: Colors.white,
                                fontSize: 20,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                      if (widget.header.subtitle.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        AnimatedOpacity(
                          opacity: titleShown ? 1 : 0,
                          duration: const Duration(milliseconds: 250),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: WatchPageChange(
                              value: widget.header.subtitle,
                              child: Text(
                                widget.header.subtitle,
                                style: AppText.caption.copyWith(
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      actionRow(l10n),
                      if (widget.header.description != null) ...[
                        const SizedBox(height: 12),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: descriptionCard(),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: commentsRow(l10n),
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (widget.episodes.isNotEmpty)
            SliverToBoxAdapter(child: episodesHeader(l10n)),
          if (paged.isNotEmpty)
            grid && !(widget.isMovie && widget.episodes.length == 1)
                ? SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    sliver: SliverGrid.builder(
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 8,
                            childAspectRatio: 16 / 10,
                          ),
                      itemCount: paged.length,
                      itemBuilder: (context, i) => episodeTile(paged[i]),
                    ),
                  )
                : SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    sliver: SliverList.builder(
                      itemCount: paged.length,
                      itemBuilder: (context, i) => episodeRow(paged[i]),
                    ),
                  ),
        ],
      ),
    );
  }
  Widget actionRow(AppLocalizations l10n) {
    final serverLabel = widget.serverName?.trim().isNotEmpty ?? false
        ? 'Server · ${widget.serverName!.trim().split(RegExp(r"[\r\n]")).first}'
        : l10n.watchServer;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsetsDirectional.only(start: 16, end: 8),
      child: Row(
        children: [
          chip(Icons.dns_outlined, serverLabel, widget.onServer),
          chip(Icons.headphones_outlined, l10n.audio, widget.onAudio),
          chip(Icons.subtitles_outlined, l10n.subtitles, widget.onSubtitles),
          chip(Icons.more_horiz_rounded, l10n.more, widget.onMore),
        ],
      ),
    );
  }
  Widget chip(IconData icon, String label, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: WatchPagePress(
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.surface2,
              borderRadius: BorderRadius.circular(999),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.58,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: Colors.white, size: 18),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.body.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
