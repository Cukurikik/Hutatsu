// God-file ronde 4: bagian dari TvExoPlayerScreenState yang diekstrak jadi library
// terpisah (extension), tanpa perubahan perilaku.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import '../../core/models/episode_title.dart';
import '../../core/playback/filler_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/tv/tv_episode_range_chips.dart';
import '../../core/tv/tv_focusable.dart';
import '../../core/tv/tv_keys.dart';
import '../../core/ui/badge.dart';
import '../../core/models/episode_filter.dart';
import 'tv_exo_player_screen.dart';

extension TvExoPlayerScreenStateControls on TvExoPlayerScreenState {
  /// A focusable pill in the control row. ◀▶ moves along the row, OK activates,
  /// ▲/Back hands focus back to the player root. Returns `handled` for the
  /// arrows so the root's seek handler never fires while the row is focused.
  Widget controlRowButton(
    int index,
    int total,
    IconData icon,
    String label,
    VoidCallback onTap, {
    String? semanticLabel,
    bool dimmed = false,
  }) {
    // container: true makes this the one semantics node for the whole
    // button (mirrors TvFocusable's own Semantics wrap) — the Focus below
    // adds its own focusable/focused bits which merge up into this node
    // instead of forming a second one.
    return Semantics(
      container: true,
      label: semanticLabel ?? label,
      button: true,
      onTap: onTap,
      child: Focus(
        focusNode: rowFocusNodes[index],
        onKeyEvent: (n, e) {
          if (e is! KeyDownEvent) return KeyEventResult.ignored;
          final k = e.logicalKey;
          if (okKeys.contains(k)) {
            onTap();
            return KeyEventResult.handled;
          }
          if (k == LogicalKeyboardKey.arrowLeft) {
            if (index > 0) rowFocusNodes[index - 1].requestFocus();
            return KeyEventResult.handled;
          }
          if (k == LogicalKeyboardKey.arrowRight) {
            if (index < total - 1) rowFocusNodes[index + 1].requestFocus();
            return KeyEventResult.handled;
          }
          if (k == LogicalKeyboardKey.arrowUp || backKeys.contains(k)) {
            exitControlRow();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Builder(
          builder: (context) {
            final focused = Focus.of(context).hasFocus;
            return GestureDetector(
              onTap: () {
                setState(() => controlRowFocused = true);
                rowFocusNodes[index].requestFocus();
                onTap();
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                margin: const EdgeInsets.symmetric(horizontal: 6),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: focused
                      ? AppColors.accent
                      : Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      icon,
                      size: 20,
                      color: dimmed && !focused
                          ? Colors.white38
                          : Colors.white,
                    ),
                    const SizedBox(width: 8),
                    // The Semantics above already announces the label —
                    // exclude this sibling so TalkBack doesn't say it twice.
                    ExcludeSemantics(
                      child: Text(
                        label,
                        style: TextStyle(
                          color: dimmed && !focused
                              ? Colors.white38
                              : Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
  /// Full-screen episode picker (opened from the control row's Episodes button).
  Widget episodesOverlay() {
    final total = teEpisodes.length;
    final rangeCount = episodeRangeCount(total);
    final showRanges = rangeCount > 1;
    final maxRange = rangeCount == 0 ? 0 : rangeCount - 1;
    final rangeIndex = teEpisodeRangeIndex.clamp(0, maxRange);
    final slice = episodeRangeSlice(rangeIndex, total);
    final visibleStart = slice.start;
    final visibleCount = slice.end - slice.start;

    return Positioned(
      right: 0,
      top: 0,
      bottom: 0,
      width: 520,
      child: Container(
        color: Colors.black.withValues(alpha: 0.66),
        padding: const EdgeInsets.fromLTRB(30, 34, 30, 34),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Episodes',
              style: TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: FocusScope(
                node: episodesScope,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (showRanges)
                      TvEpisodeRangeChips(
                        axis: Axis.vertical,
                        count: rangeCount,
                        selected: rangeIndex,
                        selectedChipFocusNode: selectedRangeFocus,
                        episodeReturnFocusNode: currentEpisodeFocus,
                        labelFor: (i) => episodeRangeLabel(teEpisodes, i),
                        onSelect: (i) =>
                            setState(() => teEpisodeRangeIndex = i),
                      ),
                    if (showRanges) const SizedBox(width: 16),
                    Expanded(
                      child: ValueListenableBuilder<Set<int>>(
                        valueListenable: teFillerEps,
                        builder: (context, fillers, _) {
                          return ListView.builder(
                            scrollCacheExtent: ScrollCacheExtent.pixels(2000), primary: false,
                            itemCount: visibleCount,
                            itemBuilder: (context, localI) {
                              final i = visibleStart + localI;
                              final ep = teEpisodes[i];
                              final n = ep.number?.toInt() ?? (i + 1);
                              final title = episodeDisplayTitle(ep, number: n) ??
                                  'Episode $n';
                              final current = i == teIndex;
                              final isFiller = isFillerEpisode(ep, fillers, fallbackNumber: n);
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Focus(
                                  onKeyEvent: (_, event) {
                                    if (!showRanges) {
                                      return KeyEventResult.ignored;
                                    }
                                    if (event is KeyDownEvent &&
                                        event.logicalKey ==
                                            LogicalKeyboardKey.arrowLeft) {
                                      selectedRangeFocus.requestFocus();
                                      return KeyEventResult.handled;
                                    }
                                    return KeyEventResult.ignored;
                                  },
                                  child: TvFocusable(
                                    autofocus: current,
                                    focusNode:
                                        current ? currentEpisodeFocus : null,
                                    scale: 1.0,
                                    onTap: () => playEpisodeAt(i),
                                    child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                      vertical: 14,
                                    ),
                                    decoration: BoxDecoration(
                                      color: current
                                          ? AppColors.accent.withValues(
                                              alpha: 0.22,
                                            )
                                          : Colors.white.withValues(alpha: 0.06),
                                      borderRadius: BorderRadius.circular(10),
                                      border: current
                                          ? Border.all(
                                              color: AppColors.accent,
                                              width: 1.5,
                                            )
                                          : null,
                                    ),
                                    child: Row(
                                      children: [
                                        if (current) ...[
                                          const Icon(
                                            Icons.play_arrow_rounded,
                                            color: Colors.white,
                                            size: 20,
                                          ),
                                          const SizedBox(width: 8),
                                        ],
                                        Expanded(
                                          child: Text(
                                            'Episode $n · $title',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 16,
                                              fontWeight: current
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                        if (isFiller) ...[
                                          const SizedBox(width: 8),
                                          const TagBadge(text: 'FILLER'),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
  String fmt(int ms) {
    final s = ms ~/ 1000;
    final m = s ~/ 60;
    final sec = (s % 60).toString().padLeft(2, '0');
    return '$m:$sec';
  }
  Widget pillButton(String label, VoidCallback onTap) {
    return Focus(
      onKeyEvent: (_, e) {
        if (e is KeyDownEvent && okKeys.contains(e.logicalKey)) {
          onTap();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Builder(
        builder: (context) {
          final focused = Focus.of(context).hasFocus;
          return GestureDetector(
            onTap: () {
              Focus.of(context).requestFocus();
              onTap();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: focused ? AppColors.accent : Colors.white38,
                  width: 2,
                ),
              ),
              child: Text(
                label,
                style: const TextStyle(color: Colors.white, fontSize: 15),
              ),
            ),
          );
        },
      ),
    );
  }
  Widget speedPill() {
    final label = (speed - 1.0).abs() < 0.001 ? '1×' : '$speed×';
    return Focus(
      onKeyEvent: (_, e) {
        if (e is! KeyDownEvent) return KeyEventResult.ignored;
        if (okKeys.contains(e.logicalKey)) {
          openSpeedMenu();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Builder(
        builder: (context) {
          final focused = Focus.of(context).hasFocus;
          return GestureDetector(
            onTap: () {
              Focus.of(context).requestFocus();
              openSpeedMenu();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: focused || speedMenuOpen
                      ? AppColors.accent
                      : Colors.white38,
                  width: 2,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.speed,
                    size: 18,
                    color: Colors.white.withValues(alpha: 0.95),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: const TextStyle(color: Colors.white, fontSize: 15),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
