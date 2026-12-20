// Episodes header, season sheet, range chips and jump dialog.
// Extracted from detail_episodes.dart (god-file split round 2); behaviour unchanged.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/ui/app_toast.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';
import 'detail_a11y.dart';
import 'detail_scroll_rhythm.dart';
import '../../core/models/episode_filter.dart';

/// Darken [accent] toward black, hue preserved, until white text on it
/// reaches WCAG AA 4.5:1. The default accent (#FF2D55) gives white only
/// ~3.65:1, so a selected chip filled with the raw accent fails AA for
/// its own label. An accent that already passes is returned untouched.
/// Only for fills that carry white text — never use the result as a text
/// colour on a tint of itself (that lowers label contrast instead).
Color _fillForWhiteText(Color accent) {
  double luminance(Color c) {
    double channel(double v) =>
        v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * channel(c.r) +
        0.7152 * channel(c.g) +
        0.0722 * channel(c.b);
  }

  var fill = accent;
  // White luminance is 1.0, so ratio = 1.05 / (lum + 0.05).
  while (1.05 / (luminance(fill) + 0.05) < 4.5) {
    fill = Color.lerp(fill, Colors.black, 0.08)!;
  }
  return fill;
}
// ─────────────────────────────────────────────────────────────────────────────
// Episodes header with a season picker for multi-season titles.
// ─────────────────────────────────────────────────────────────────────────────

class EpisodesHeader extends StatelessWidget {
  const EpisodesHeader({super.key, 
    this.movieLabel,
    this.versionPicker,
    required this.hasMultipleSeasons,
    required this.seasons,
    required this.currentSeason,
    required this.onSelectSeason,
    this.onRefresh,
    required this.sortDirection,
    required this.onSelectSortDirection,
    required this.unwatchedOnly,
    required this.onToggleUnwatchedOnly,
    required this.bookmarkedOnly,
    this.onToggleBookmarkFilter,
    this.onBulkMark,
    this.onUndoBulkMark,
    required this.grid,
    required this.onToggleView,
    this.onJump,
    this.isReading = false,
    this.onBulkDownload,
  });

  final String? movieLabel;
  final Widget? versionPicker;
  final bool hasMultipleSeasons;
  final List<int> seasons;
  final int currentSeason;
  final ValueChanged<int> onSelectSeason;

  /// Force-refresh the list past the source cache; null hides the menu item.
  final Future<void> Function()? onRefresh;
  /// Ascending/descending by episode/chapter number (checked menu items,
  /// so the current order is stated, not just toggled blind).
  final EpisodeSortDirection sortDirection;
  final ValueChanged<EpisodeSortDirection> onSelectSortDirection;

  /// Hide finished episodes/chapters (partly-watched ones stay).
  final bool unwatchedOnly;
  final VoidCallback onToggleUnwatchedOnly;
  final bool bookmarkedOnly;
  final VoidCallback? onToggleBookmarkFilter;

  /// Mark the whole current season / chapter run watched/read. The caller
  /// confirms first; null hides the menu item (e.g. a film's single row).
  final VoidCallback? onBulkMark;

  /// Undo the last bulk mark; null when there is nothing to undo.
  final VoidCallback? onUndoBulkMark;

  /// Whether the grid view is active (toggles the view icon).
  final bool grid;
  final VoidCallback onToggleView;

  /// Jump-to-episode; null hides the button (short seasons don't need it).
  final VoidCallback? onJump;

  /// True for reading types — the single-season label reads "Chapters".
  final bool isReading;

  /// Download a run of chapters at once; null hides the button. Reading only —
  /// a 200-chapter manga one tap at a time isn't a feature.
  final VoidCallback? onBulkDownload;

  // 48dp hit area (WCAG / Material minimum) with the old 36dp circle
  // visual centred inside it — the look is unchanged, the target is not.
  Widget _circle(IconData icon, VoidCallback onTap, {String? semanticLabel}) =>
      Semantics(
        button: true,
        label: semanticLabel,
        child: SizedBox.square(
          dimension: 48,
          child: Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              customBorder: const CircleBorder(),
              child: Center(
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.surface2,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: AppColors.textPrimary, size: 20),
                ),
              ),
            ),
          ),
        ),
      );

  Widget _seasonStep(
    BuildContext context, {
    required IconData icon,
    required String label,
    required int? target,
  }) => Semantics(
    button: true,
    enabled: target != null,
    label: label,
    child: Material(
      color: AppColors.surface2,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: target == null ? null : () => onSelectSeason(target),
        child: Padding(
          // 20dp icon + 14dp padding each side = 48dp touch target.
          padding: const EdgeInsets.all(14),
          child: Icon(
            icon,
            color: target == null
                ? AppColors.textTertiary
                : AppColors.textPrimary,
            size: 20,
          ),
        ),
      ),
    ),
  );

  Widget _toggleMenuLabel(IconData icon, String label, bool checked) =>
      Semantics(
        checked: checked,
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

  Future<void> _openSheet(BuildContext context) async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: AppColors.surface,
      barrierColor: Colors.black54,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) =>
          SeasonSheet(seasons: seasons, currentSeason: currentSeason),
    );
    if (picked != null) onSelectSeason(picked);
  }

  @override
  Widget build(BuildContext context) {
    // With the Sub/Dub picker in the row, the 48dp hit boxes already
    // leave a 12dp visual gap between the 36dp circles; keeping the old
    // 8dp spacers too overflows a 320dp phone (merge union fix).
    final actionGap = versionPicker == null ? 8.0 : 0.0;
    // Season step buttons need room the 48dp action row does not
    // leave on a phone; the sheet pill alone still switches season
    // there. Wide layouts keep the one-tap steps.
    final showSeasonSteps = MediaQuery.sizeOf(context).width >= 440;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
      child: Row(
        children: [
          // Left: season dropdown pill (multi-season) or a plain label.
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: hasMultipleSeasons
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // One-tap season jump either side of the sheet pill;
                        // disabled (dimmed, no tap) at the first/last season
                        // instead of wrapping around.
                        if (showSeasonSteps) ...[
                          _seasonStep(
                            context,
                            icon: Icons.chevron_left_rounded,
                            label: context.l10n.previousSeason,
                            target: adjacentSeason(seasons, currentSeason, -1),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Flexible(
                          child: Semantics(
                            button: true,
                            child: Material(
                              color: AppColors.surface2,
                              borderRadius: BorderRadius.circular(10),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () => _openSheet(context),
                                child: Container(
                                  constraints:
                                      const BoxConstraints(minHeight: 48),
                                  padding:
                                      const EdgeInsets.fromLTRB(16, 10, 12, 10),
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Flexible(
                                        child: Text(
                                          context.l10n
                                              .seasonNumber(currentSeason),
                                          style: AppText.headline,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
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
                            ),
                          ),
                        ),
                        if (showSeasonSteps) ...[
                          const SizedBox(width: 4),
                          _seasonStep(
                            context,
                            icon: Icons.chevron_right_rounded,
                            label: context.l10n.nextSeason,
                            target: adjacentSeason(seasons, currentSeason, 1),
                          ),
                        ],
                      ],
                    )
                  : Semantics(
                      header: true,
                      child: Text(
                        movieLabel ??
                            (isReading
                                ? context.l10n.chapters
                                : context.l10n.episodes),
                        style: AppText.headline,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
            ),
          ),
          if (versionPicker case final picker?) ...[
            const SizedBox(width: 4),
            picker,
            const SizedBox(width: 4),
          ],
          // Right: episode actions.
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (onBulkDownload != null) ...[
                _circle(
                  Icons.download_rounded,
                  onBulkDownload!,
                  semanticLabel: context.l10n.downloadChapters,
                ),
                SizedBox(width: actionGap),
              ],
              if (onJump != null) ...[
                _circle(
                  Icons.search_rounded,
                  onJump!,
                  semanticLabel: context.l10n.findEpisode,
                ),
                SizedBox(width: actionGap),
              ],
              if (movieLabel == null) ...[
                _circle(
                  grid ? Icons.view_list_rounded : Icons.grid_view_rounded,
                  onToggleView,
                  semanticLabel: grid
                      ? context.l10n.listView
                      : context.l10n.gridView,
                ),
                SizedBox(width: actionGap),
              ],
              PopupMenuButton<EpisodesHeaderAction>(
                tooltip: context.l10n.more,
                // 48dp hit area around the same 36dp visual
                // circle as the neighbouring header buttons,
                // spoken as More (the tooltip alone never
                // reaches the semantics tree as a label).
                icon: Semantics(
                  button: true,
                  label: context.l10n.more,
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: Center(
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: AppColors.surface2,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.more_vert_rounded,
                          size: 20,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
                padding: EdgeInsets.zero,
                style: IconButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  fixedSize: const Size.square(48),
                  minimumSize: const Size.square(48),
                  maximumSize: const Size.square(48),
                  padding: EdgeInsets.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: const CircleBorder(),
                ),
                color: AppColors.surface,
                surfaceTintColor: Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                onSelected: (action) {
                  switch (action) {
                    case EpisodesHeaderAction.sortAscending:
                      onSelectSortDirection(EpisodeSortDirection.ascending);
                    case EpisodesHeaderAction.sortDescending:
                      onSelectSortDirection(EpisodeSortDirection.descending);
                    case EpisodesHeaderAction.unwatchedOnly:
                      onToggleUnwatchedOnly();
                    case EpisodesHeaderAction.bookmarked:
                      onToggleBookmarkFilter?.call();
                    case EpisodesHeaderAction.bulkMark:
                      onBulkMark?.call();
                    case EpisodesHeaderAction.undoBulkMark:
                      onUndoBulkMark?.call();
                    case EpisodesHeaderAction.refresh:
                      onRefresh?.call();
                      showAppToast(
                        context,
                        isReading
                            ? context.l10n.refreshingChapters
                            : context.l10n.refreshingEpisodes,
                      );
                  }
                },
                itemBuilder: (context) => [
                  if (onRefresh != null)
                    PopupMenuItem(
                      value: EpisodesHeaderAction.refresh,
                      child: Row(
                        children: [
                          const Icon(Icons.refresh_rounded, size: 20),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              isReading
                                  ? context.l10n.refreshChapters
                                  : context.l10n.refreshEpisodes,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  PopupMenuItem(
                    value: EpisodesHeaderAction.sortAscending,
                    child: _toggleMenuLabel(
                      Icons.arrow_upward_rounded,
                      context.l10n.sortAscending,
                      sortDirection == EpisodeSortDirection.ascending,
                    ),
                  ),
                  PopupMenuItem(
                    value: EpisodesHeaderAction.sortDescending,
                    child: _toggleMenuLabel(
                      Icons.arrow_downward_rounded,
                      context.l10n.sortDescending,
                      sortDirection == EpisodeSortDirection.descending,
                    ),
                  ),
                  PopupMenuItem(
                    value: EpisodesHeaderAction.unwatchedOnly,
                    child: _toggleMenuLabel(
                      Icons.visibility_off_outlined,
                      isReading
                          ? context.l10n.unreadOnly
                          : context.l10n.unwatchedOnly,
                      unwatchedOnly,
                    ),
                  ),
                  if (onToggleBookmarkFilter != null)
                    PopupMenuItem(
                      value: EpisodesHeaderAction.bookmarked,
                      child: _toggleMenuLabel(
                        Icons.bookmark_border_rounded,
                        context.l10n.bookmarked,
                        bookmarkedOnly,
                      ),
                    ),
                  if (onBulkMark != null)
                    PopupMenuItem(
                      value: EpisodesHeaderAction.bulkMark,
                      child: Row(
                        children: [
                          const Icon(Icons.done_all_rounded, size: 20),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              isReading
                                  ? context.l10n.markAllRead
                                  : context.l10n.markAllWatched,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (onUndoBulkMark != null)
                    PopupMenuItem(
                      value: EpisodesHeaderAction.undoBulkMark,
                      child: Row(
                        children: [
                          const Icon(Icons.undo_rounded, size: 20),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              context.l10n.undoBulkMark,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              SizedBox(width: actionGap),
              // The ⓘ that used to sit here jumped to the Details tab — which
              // is a tap away in the tab bar directly above it. Two controls,
              // same destination, inches apart.
            ],
          ),
        ],
      ),
    );
  }
}

enum EpisodesHeaderAction {
  refresh,
  sortAscending,
  sortDescending,
  unwatchedOnly,
  bookmarked,
  bulkMark,
  undoBulkMark,
}

// Dark, rounded-top bottom sheet listing the available seasons with a coral
// check on the current one. Returns the picked season via Navigator.pop.
class SeasonSheet extends StatelessWidget {
  const SeasonSheet({super.key, required this.seasons, required this.currentSeason});

  final List<int> seasons;
  final int currentSeason;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Grab handle.
          Container(
            margin: const EdgeInsets.only(top: 10, bottom: 6),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.textTertiary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(context.l10n.seasons, style: AppText.title),
            ),
          ),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: 8),
              itemCount: seasons.length,
              itemBuilder: (context0, i) {
                final s = seasons[i];
                final selected = s == currentSeason;
                return Semantics(
                  button: true,
                  selected: selected,
                  label: context.l10n.seasonNumber(s),
                  // ExcludeSemantics below drops the InkWell tap action,
                  // so the semantics node must carry it itself or a
                  // screen-reader double-tap does nothing.
                  onTap: () => Navigator.of(context0).pop(s),
                  child: ExcludeSemantics(
                    child: InkWell(
                  onTap: () => Navigator.of(context0).pop(s),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            context.l10n.seasonNumber(s),
                            style: AppText.body.copyWith(
                              color: selected
                                  ? AppColors.textPrimary
                                  : AppColors.textSecondary,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                        if (selected)
                          Icon(
                            Icons.check_rounded,
                            color: AppColors.accent,
                            size: 22,
                          ),
                        ],
                      ),
                    ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Range chips — horizontal "1–50 / 51–100 / …" selector for long seasons so
// big anime stay navigable without endless scrolling. Selected chip is coral.
// ─────────────────────────────────────────────────────────────────────────────

class RangeChips extends StatelessWidget {
  const RangeChips({super.key, 
    required this.count,
    required this.selected,
    required this.labelFor,
    required this.onSelect,
    this.episodeRanges = false,
  });

  final int count;
  final int selected;
  final String Function(int) labelFor;
  final ValueChanged<int> onSelect;
  final bool episodeRanges;

  @override
  Widget build(BuildContext context) {
    // 48dp hit height; the chip visual (32/34dp) is centred inside it.
    // Selected fill is darkened so its white label reaches AA 4.5:1 —
    // the raw accent only gives white ~3.65:1.
    return SizedBox(
      height: 48,
      child: DetailHorizontalFade(
        child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
        itemCount: count,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final sel = i == selected;
          return Semantics(
            button: true,
            selected: sel,
            label: labelFor(i),
            onTap: () => onSelect(i),
            child: ExcludeSemantics(
              // 48dp hit height around the 32/34dp visual chip:
              // the InkWell owns the full row height, the
              // Container below is the visual pill itself.
              child: Material(
                color: Colors.transparent,
                borderRadius:
                    BorderRadius.circular(episodeRanges ? 999 : 9),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onSelect(i),
                  borderRadius:
                      BorderRadius.circular(episodeRanges ? 999 : 9),
                  child: SizedBox(
                    height: 48,
                    child: Center(
                      child: Container(
                        height: episodeRanges ? 32 : 34,
                        padding: EdgeInsets.symmetric(
                          horizontal: episodeRanges ? 12 : 14,
                        ),
                        decoration: BoxDecoration(
                          color: sel
                              ? _fillForWhiteText(AppColors.accent)
                              : AppColors.surface2,
                          borderRadius: BorderRadius.circular(
                              episodeRanges ? 999 : 9),
                        ),
                        child: Center(
                          widthFactor: 1,
                          child: Text(
                            labelFor(i),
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
                  ),
                ),
              ),
            ),
          );
        },
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Compact episode-number tile for the grid view — coral when it's the resume
// target, dimmed + ✓ when watched, a filler dot, and a resume bar when partly
// watched. Outlined briefly after a jump.
// ─────────────────────────────────────────────────────────────────────────────


class JumpDialog extends StatefulWidget {
  const JumpDialog({super.key});

  @override
  State<JumpDialog> createState() => _JumpDialogState();
}

class _JumpDialogState extends State<JumpDialog> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() => Navigator.of(context).pop(int.tryParse(_ctrl.text.trim()));

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: Text(context.l10n.goToEpisode, style: AppText.headline),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        keyboardType: TextInputType.number,
        style: AppText.body.copyWith(color: AppColors.textPrimary),
        decoration: InputDecoration(
          hintText: context.l10n.episodeNumber,
          hintStyle: AppText.body.copyWith(color: detailMutedText),
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.cancel, style: AppText.body),
        ),
        TextButton(
          onPressed: _submit,
          child: Text(
            context.l10n.go,
            style: AppText.body.copyWith(color: AppColors.accent),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Reading (manga/novel) chapter row — the minimal counterpart to EpisodeRow.
// A 44×62 portrait cover (the series art, dimmed once read), the chapter title
// with no "14." prefix (sources put the number in the title already), a muted
// meta line, and a hairline accent bar while a chapter is part-read. No play
// glyph, no tick, no badges — none of that means anything for a chapter.
//
// Deliberately a separate widget rather than a flag inside EpisodeRow: it
// needs a third of EpisodeRow's inputs, and this way the streaming row's code
// is untouched.
// ─────────────────────────────────────────────────────────────────────────────

