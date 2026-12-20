// God-file ronde 4: bagian dari PlayerWatchPageState yang diekstrak jadi library
// terpisah (extension), tanpa perubahan perilaku.
import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/frosted_surface.dart';
import '../../core/models/episode_filter.dart';
import '../../l10n/l10n.dart';
import 'watch_page_info.dart';
import 'watch_page_motion.dart';
import 'player_watch_page.dart';

extension PlayerWatchPageStateEpisodes on PlayerWatchPageState {
  Widget descriptionCard() {
    final l10n = context.l10n;
    return FrostedSurface(
      blur: false,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedSize(
        duration: watchPageMotionEnabled(context)
            ? const Duration(milliseconds: 220)
            : Duration.zero,
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              WatchPageChange(
                value: widget.header.description,
                child: Text(
                  widget.header.description!,
                  style: AppText.body.copyWith(color: AppColors.textSecondary),
                  maxLines: expanded ? null : 3,
                  overflow: expanded ? null : TextOverflow.ellipsis,
                ),
              ),
              GestureDetector(
                onTap: () => setState(() => expanded = !expanded),
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    expanded ? l10n.watchSeeLess : l10n.watchSeeMore,
                    style: AppText.body.copyWith(
                      color: AppColors.accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
  Widget commentsRow(AppLocalizations l10n) {
    return GestureDetector(
      onTap: widget.onComments,
      child: FrostedSurface(
        blur: false,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(
                Icons.chat_bubble_outline_rounded,
                color: AppColors.accent,
                size: 22,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.watchComments,
                      style: AppText.body.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      l10n.watchComingSoon,
                      style: AppText.caption.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
  /// The episode list header, mirroring the detail screen: a season
  /// dropdown pill on the left, jump / reverse / grid actions on the right,
  /// and a horizontal 1-50 style range row below for long titles. The
  /// scrolling rows below ARE the up-next and the picker.
  Widget episodesHeader(AppLocalizations l10n) {
    final multiSeason = widget.seasons != null && widget.seasons!.length > 1;
    final showRanges = ordered.length > kEpisodeRangeChunk;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                widget.isMovie
                    ? l10n.movie
                    : '${l10n.watchEpisodes} (${widget.episodes.length})',
                style: AppText.body.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              if (!widget.isMovie) ...[
                roundBtn(
                  Icons.search_rounded,
                  l10n.findEpisode,
                  () => openJumpDialog(l10n),
                ),
                const SizedBox(width: 8),
              ],
              if (!widget.isMovie || widget.episodes.length > 1) ...[
                roundBtn(
                  grid ? Icons.view_list_rounded : Icons.grid_view_rounded,
                  grid ? l10n.listView : l10n.gridView,
                  () => setState(() => grid = !grid),
                ),
                const SizedBox(width: 8),
              ],
              moreMenu(l10n),
            ],
          ),
          if (multiSeason || showRanges)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  if (multiSeason) seasonPill(l10n),
                  if (multiSeason && showRanges) const SizedBox(width: 8),
                  if (showRanges)
                    Expanded(
                      child: SizedBox(
                        height: 32,
                        child: ListView.separated(
                          key: const ValueKey('watch_ranges'),
                          scrollDirection: Axis.horizontal,
                          padding: EdgeInsets.zero,
                          clipBehavior: Clip.none,
                          itemCount: rangeCount,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (context, i) {
                            final sel = i == range.clamp(0, rangeCount - 1);
                            return Material(
                              animationDuration: watchPageMotionEnabled(context)
                                  ? const Duration(milliseconds: 180)
                                  : Duration.zero,
                              color: sel
                                  ? AppColors.accent
                                  : AppColors.surface2,
                              borderRadius: BorderRadius.circular(999),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () => setState(() {
                                  revealRequest++;
                                  range = i;
                                }),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  child: Center(
                                    child: Text(
                                      rangeLabel(i),
                                      style: AppText.caption.copyWith(
                                        color: sel
                                            ? Colors.white
                                            : AppColors.textSecondary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
  /// Round action button, same shape language as the detail header.
  Widget roundBtn(IconData icon, String semantic, VoidCallback onTap) {
    return Semantics(
      button: true,
      label: semantic,
      child: Material(
        color: AppColors.surface2,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(icon, color: AppColors.textPrimary, size: 20),
          ),
        ),
      ),
    );
  }
  Widget moreMenu(AppLocalizations l10n) {
    return PopupMenuButton<WatchEpisodeAction>(
      tooltip: l10n.more,
      icon: const Icon(Icons.more_vert_rounded, size: 20),
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(
        backgroundColor: AppColors.surface2,
        fixedSize: const Size.square(36),
        minimumSize: const Size.square(36),
        maximumSize: const Size.square(36),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: const CircleBorder(),
      ),
      color: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      onSelected: (action) {
        if (action == WatchEpisodeAction.autoplay) {
          widget.onAutoplayChanged(!widget.autoplay);
          return;
        }
        setState(() {
          reversed = !reversed;
          range = 0;
          scrollToCurrent();
        });
      },
      itemBuilder: (_) => [
        episodeMenuItem(
          WatchEpisodeAction.reverse,
          Icons.swap_vert_rounded,
          l10n.watchReverseOrder,
          reversed,
        ),
        episodeMenuItem(
          WatchEpisodeAction.autoplay,
          Icons.play_circle_outline_rounded,
          l10n.watchAutoplay,
          widget.autoplay,
        ),
      ],
    );
  }
  PopupMenuItem<WatchEpisodeAction> episodeMenuItem(
    WatchEpisodeAction action,
    IconData icon,
    String label,
    bool checked,
  ) => PopupMenuItem(
    value: action,
    child: Row(
      children: [
        Icon(icon, size: 20),
        const SizedBox(width: 12),
        Expanded(
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 20,
          height: 20,
          child: checked ? const Icon(Icons.check_rounded, size: 18) : null,
        ),
      ],
    ),
  );
  /// Season dropdown pill. Opens the same kind of bottom sheet the detail
  /// screen uses; picking filters the inline list in place.
  Widget seasonPill(AppLocalizations l10n) {
    final selected = widget.selectedSeason ?? widget.seasons!.first;
    final label = '${l10n.season} $selected';
    return Material(
      color: AppColors.surface2,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openSeasonSheet(l10n),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              WatchPageChange(
                value: label,
                child: Text(label, style: AppText.headline),
              ),
              const SizedBox(width: 6),
              const Icon(
                Icons.keyboard_arrow_down_rounded,
                color: AppColors.textPrimary,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }
  Future<void> openSeasonSheet(AppLocalizations l10n) async {
    final seasons = widget.seasons ?? const <int>[];
    final picked = await showModalBottomSheet<int?>(
      context: context,
      backgroundColor: AppColors.surface,
      barrierColor: Colors.black54,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      sheetAnimationStyle: watchPageMotionEnabled(context)
          ? const AnimationStyle(
              duration: Duration(milliseconds: 200),
              reverseDuration: Duration(milliseconds: 180),
            )
          : (MediaQuery.disableAnimationsOf(context)
                ? AnimationStyle.noAnimation
                : null),
      builder: (ctx) => WatchPageMenuEntrance(
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
                child: Text(l10n.season, style: AppText.title),
              ),
              const Divider(height: 1, color: AppColors.hairline),
              Flexible(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(ctx).size.height * 0.6,
                  ),
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.only(bottom: 12),
                    children: [
                      for (final s in seasons)
                        seasonSheetRow(
                          ctx,
                          label: '${l10n.season} $s',
                          selected: widget.selectedSeason == s,
                          onTap: () => Navigator.pop(ctx, s),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked != widget.selectedSeason ||
        (picked == null && widget.selectedSeason != null)) {
      widget.onSelectSeason?.call(picked);
    }
  }
  Widget seasonSheetRow(
    BuildContext ctx, {
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: AppText.body.copyWith(
                  color: selected ? AppColors.accent : AppColors.textPrimary,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
            ),
            if (selected) Icon(Icons.check_rounded, color: AppColors.accent),
          ],
        ),
      ),
    );
  }
  /// Jump to an episode number: switches to its range page, then scrolls
  /// the row into view. Unknown numbers dismiss quietly.
  Future<void> openJumpDialog(AppLocalizations l10n) async {
    final go = await showDialog<int>(
      context: context,
      builder: (ctx) => _JumpEpisodeDialog(l10n: l10n),
    );
    if (go == null || !mounted) return;
    final at = widget.episodes.indexWhere((e) => e.number?.toInt() == go);
    final target = at >= 0 ? at : go - 1;
    if (target < 0 || target >= widget.episodes.length) return;
    revealEp(widget.episodes[target].index, force: true);
  }
  Future<void> episodeMenu(WatchPageEpisode ep) async {
    final watched = widget.isEpisodeWatched?.call(ep.index) ?? ep.watched;
    final action = await showModalBottomSheet<WatchRowAction>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => WatchPageMenuEntrance(
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Text(
                  ep.heading,
                  style: AppText.headline,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (widget.onSetWatched != null)
                ListTile(
                  leading: Icon(
                    watched
                        ? Icons.remove_done_rounded
                        : Icons.check_circle_outline_rounded,
                  ),
                  title: Text(
                    watched ? 'Mark as unwatched' : 'Mark as watched',
                  ),
                  onTap: () => Navigator.pop(ctx, WatchRowAction.watched),
                ),
              if (widget.onPlayMirror != null &&
                  (ep.unavailableReason ?? '').trim().isEmpty)
                ListTile(
                  leading: const Icon(Icons.swap_horiz_rounded),
                  title: Text(context.l10n.playMirror),
                  onTap: () => Navigator.pop(ctx, WatchRowAction.mirror),
                ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (action == WatchRowAction.watched) {
      widget.onSetWatched?.call(ep.index, !watched);
    }
    if (action == WatchRowAction.mirror) widget.onPlayMirror?.call(ep.index);
  }
  Widget episodeRow(WatchPageEpisode ep) {
    final reason = (ep.unavailableReason ?? '').trim();
    final dead = reason.isNotEmpty;
    // Detail-screen row, unchanged: no card, no dividers — whitespace only.
    // The heading glows for the playing episode; dead rows dim with the
    // catalogue's own reason in the meta line.
    final row = Padding(
      padding: const EdgeInsets.fromLTRB(0, 10, 0, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 116,
                  height: 65,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ep.thumb.isEmpty
                          ? Container(color: AppColors.surface2)
                          : CachedNetworkImage(
                              imageUrl: ep.thumb,
                              httpHeaders: widget.coverHeaders,
                              fit: BoxFit.cover,
                              memCacheWidth: 320,
                              errorWidget: (_, _, _) =>
                                  Container(color: AppColors.surface2),
                            ),
                      if (ep.watched && !ep.current)
                        const Align(
                          alignment: Alignment.bottomRight,
                          child: Padding(
                            padding: EdgeInsets.all(4),
                            child: Icon(
                              Icons.check_circle_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ),
                      if (ep.current)
                        const Center(
                          child: Icon(
                            Icons.play_circle_filled_rounded,
                            color: Colors.white,
                            size: 28,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedDefaultTextStyle(
                      duration: watchPageMotionEnabled(context)
                          ? const Duration(milliseconds: 180)
                          : Duration.zero,
                      style: AppText.body.copyWith(
                        color: dead
                            ? AppColors.textTertiary
                            : ep.current
                            ? AppColors.accent
                            : ep.watched
                            ? AppColors.textSecondary
                            : Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                      child: Text(
                        ep.heading,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (ep.meta.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          ep.meta,
                          style: AppText.caption.copyWith(
                            color: AppColors.textSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
              ),
              if (!dead && widget.downloadButton != null) ...[
                const SizedBox(width: 8),
                widget.downloadButton!(ep),
              ],
            ],
          ),
          if (ep.synopsis.isNotEmpty && !dead)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                ep.synopsis,
                style: AppText.caption.copyWith(
                  color: AppColors.textSecondary,
                  fontStyle: FontStyle.italic,
                  height: 1.4,
                ),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ),
    );
    final interactive = Material(
      type: MaterialType.transparency,
      child: InkWell(
        key: rowKey(ep.index),
        onTap: dead ? null : () => widget.onOpenEpisode(ep.index),
        onLongPress: widget.onSetWatched == null && widget.onPlayMirror == null
            ? null
            : () => episodeMenu(ep),
        splashColor: AppColors.accentSoft,
        highlightColor: AppColors.surface,
        child: row,
      ),
    );
    return dead ? Opacity(opacity: .55, child: interactive) : interactive;
  }
  Widget episodeTile(WatchPageEpisode ep) {
    final reason = (ep.unavailableReason ?? '').trim();
    final dead = reason.isNotEmpty;
    final label = ep.number != null
        ? '${ep.number!.toInt()}'
        : '${ep.index + 1}';
    final tile = AnimatedContainer(
      key: rowKey(ep.index),
      duration: watchPageMotionEnabled(context)
          ? const Duration(milliseconds: 180)
          : Duration.zero,
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: ep.current
            ? AppColors.accent.withValues(alpha: 0.16)
            : AppColors.surface2,
        borderRadius: BorderRadius.circular(12),
        border: ep.current ? Border.all(color: AppColors.accent) : null,
      ),
      alignment: Alignment.center,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          splashColor: AppColors.accentSoft,
          highlightColor: AppColors.surface,
          onTap: dead ? null : () => widget.onOpenEpisode(ep.index),
          onLongPress:
              widget.onSetWatched == null && widget.onPlayMirror == null
              ? null
              : () => episodeMenu(ep),
          child: Center(
            child: Text(
              label,
              style: AppText.headline.copyWith(
                color: dead
                    ? AppColors.textTertiary
                    : ep.current
                    ? AppColors.accent
                    : ep.watched
                    ? AppColors.textSecondary
                    : Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
    return dead ? Opacity(opacity: .55, child: tile) : tile;
  }
}

/// Jump-to-episode dialog. Owns its [TextEditingController] so disposal
/// happens in [State.dispose], after the route and its exit animation
/// are fully unmounted. Disposing right after `await showDialog` returns
/// is too early: that future completes on pop while the exit animation
/// still rebuilds the TextField, which then throws "A
/// TextEditingController was used after being disposed" and corrupts the
/// element tree for whatever builds next.
class _JumpEpisodeDialog extends StatefulWidget {
  const _JumpEpisodeDialog({required this.l10n});

  final AppLocalizations l10n;

  @override
  State<_JumpEpisodeDialog> createState() => _JumpEpisodeDialogState();
}

class _JumpEpisodeDialogState extends State<_JumpEpisodeDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    return AlertDialog(
      title: Text(l10n.jumpToEpisode),
      content: TextField(
        controller: _controller,
        keyboardType: TextInputType.number,
        autofocus: true,
        decoration: InputDecoration(hintText: l10n.episodeNumber),
        onSubmitted: (v) => Navigator.pop(context, int.tryParse(v.trim())),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: () =>
              Navigator.pop(context, int.tryParse(_controller.text.trim())),
          child: Text(l10n.go),
        ),
      ],
    );
  }
}
