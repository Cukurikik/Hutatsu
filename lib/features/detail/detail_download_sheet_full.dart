// Full presentation of the download sheet.
// Extracted from detail_sheets.dart (god-file split round 2); behaviour unchanged.
import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/app_mode.dart';
import '../../core/di/injector.dart';
import '../../core/models/episode.dart';
import '../../core/models/video_source.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_focusable.dart';
import '../../core/tv/tv_list_focusable.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import 'detail_a11y.dart';
import 'detail_episodes_header.dart';
import 'detail_source_label.dart';
import '../../core/models/episode_filter.dart';

/// Full presentation of the download sheet, extracted from the sheet's
/// state as its own builder class (god-file split round 2). Layout, text,
/// focus order and tap behaviour are unchanged; everything the state owned
/// arrives as a field, getter/setter or callback, so reads and writes still
/// hit the live state exactly where the original code did.
class DownloadSheetFullBuilder {
  const DownloadSheetFullBuilder({
    required this.context,
    required this.isMounted,
    required this.setState,
    required this.title,
    required this.availableCategories,
    required this.coverUrl,
    required this.coverHeaders,
    required this.selectedIds,
    required this.season,
    required this.setSeason,
    required this.query,
    required this.setQuery,
    required this.searchCtrl,
    required this.searchFocus,
    required this.category,
    required this.setCategory,
    required this.sources,
    required this.loadingSources,
    required this.quality,
    required this.setQuality,
    required this.selectedSourceIdx,
    required this.setSelectedSourceIdx,
    required this.submitting,
    required this.downloadBusy,
    required this.multiSeason,
    required this.seasons,
    required this.seasonEps,
    required this.filtered,
    required this.selectedEpisodes,
    required this.allSeasonSelected,
    required this.refreshSize,
    required this.sizeLine,
    required this.budgetLine,
    required this.pickCustomRange,
    required this.selectAllInSeason,
    required this.clearSeason,
    required this.popDownload,
    required this.resolveSources,
    required this.epNumOf,
  });

  final BuildContext context;
  final bool Function() isMounted;
  final void Function(void Function()) setState;
  final String title;
  final List<String> availableCategories;
  final ImageUrl coverUrl;
  final Map<String, String>? coverHeaders;
  final Set<EntityId> selectedIds;
  final int Function() season;
  final void Function(int) setSeason;
  final String Function() query;
  final void Function(String) setQuery;
  final TextEditingController searchCtrl;
  final FocusNode searchFocus;
  final String Function() category;
  final Future<void> Function(String) setCategory;
  final List<VideoSource>? Function() sources;
  final bool Function() loadingSources;
  final String Function() quality;
  final void Function(String) setQuality;
  final int Function() selectedSourceIdx;
  final void Function(int) setSelectedSourceIdx;
  final bool Function() submitting;
  final bool Function() downloadBusy;
  final bool Function() multiSeason;
  final List<int> Function() seasons;
  final List<Episode> Function() seasonEps;
  final List<Episode> Function() filtered;
  final List<Episode> Function() selectedEpisodes;
  final bool Function() allSeasonSelected;
  final void Function() refreshSize;
  final Widget Function(int, {bool centered}) sizeLine;
  final Widget Function() budgetLine;
  final Future<void> Function() pickCustomRange;
  final void Function() selectAllInSeason;
  final void Function() clearSeason;
  final Future<void> Function(List<Episode>) popDownload;
  final Future<void> Function() resolveSources;
  final int Function(Episode, int) epNumOf;

  Widget build(BuildContext context) {
    final count = selectedIds.length;
    refreshSize();
    // Hoisted once per build: filtered() re-runs the search filter over
    // the whole season on every call (measured 0.169 ms at n=1100 with
    // a query), and the card list below called it per visible card,
    // plus an O(n) seasonEps().indexOf per card. The builder is
    // recreated on every sheet rebuild, so these snapshots cannot go
    // stale across a query/season change (both rebuild the sheet).
    final seasonList = seasonEps();
    final filteredList = filtered();
    final seasonIndexes = episodeIdentityIndexes(seasonList);
    final allSelected = allSeasonSelected();
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.only(bottom: 14),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.textTertiary,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(context.l10n.download, style: AppText.title),
            const SizedBox(height: 4),
            Text(
              title,
              style: AppText.caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),

            // ── Season dropdown ────────────────────────────────────────────
            if (multiSeason()) ...[
              const SizedBox(height: 18),
              Text(context.l10n.season, style: AppText.overline),
              const SizedBox(height: 8),
              _seasonDropdown(),
            ],

            // ── Audio (Sub / Dub) — only when the title offers both ─────────
            if (availableCategories.length > 1) ...[
              const SizedBox(height: 18),
              Text(context.l10n.audio, style: AppText.overline),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final c in availableCategories)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: _categoryChip(c),
                    ),
                ],
              ),
            ],

            // ── Source / quality (resolved from the first episode) ─────────
            const SizedBox(height: 18),
            Text(context.l10n.playerInfoSource, style: AppText.overline),
            const SizedBox(height: 8),
            _sourceSection(),
            sizeLine(count),
            budgetLine(),

            // ── Episode multi-select (horizontal thumbnail cards) ──────────
            const SizedBox(height: 20),
            // Filter box — only when there's a list long enough to be worth it.
            if (seasonList.length > 5) ...[
              _episodeSearchField(),
              const SizedBox(height: 14),
            ],
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  context.l10n.selectedEpisodesOfTotal(
                    selectedIds.length,
                    seasonList.length,
                  ),
                  style: AppText.overline,
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Semantics(
                      button: true,
                      enabled: seasonList.isNotEmpty,
                      label: context.l10n.customRange,
                      child: IconButton(
                        tooltip: context.l10n.customRange,
                        onPressed: seasonList.isEmpty
                            ? null
                            : pickCustomRange,
                        // 48dp touch target (was 36dp).
                        constraints: const BoxConstraints.tightFor(
                          width: 48,
                          height: 48,
                        ),
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.tune_rounded, size: 20),
                      ),
                    ),
                    _textBtn(
                      allSelected
                          ? context.l10n.clear
                          : context.l10n.selectAll,
                      allSelected ? clearSeason : selectAllInSeason,
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 118,
              child: filteredList.isEmpty && query().isNotEmpty
                  ? Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        context.l10n.noEpisodesMatch,
                        style: AppText.body.copyWith(
                          color: AppColors.textTertiary,
                        ),
                      ),
                    )
                  : ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsets.zero,
                      itemCount: filteredList.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (c, i) {
                        final ep = filteredList[i];
                        // Pass the ORIGINAL season index so a numberless
                        // episode's E-number fallback stays correct.
                        return _episodeCard(
                          ep,
                          episodeIndexOf(seasonIndexes, seasonList, ep),
                        );
                      },
                    ),
            ),

            // ── Download button ────────────────────────────────────────────
            const SizedBox(height: 16),
            if (sl<AppMode>().isTv)
              TvFocusable(
                autofocus: true,
                onTap: count == 0 || downloadBusy()
                    ? () {}
                    : () => popDownload(selectedEpisodes()),
                semanticLabel: count == 0
                    ? context.l10n.selectEpisodes
                    : context.l10n.downloadCountEpisodes(count),
                child: Material(
                  color: count == 0 ? AppColors.surface2 : AppColors.accent,
                  borderRadius: BorderRadius.circular(10),
                  clipBehavior: Clip.antiAlias,
                  child: SizedBox(
                    height: 50,
                    width: double.infinity,
                    child: Center(
                      // Excluded — semanticLabel above already announces
                      // this same text.
                      child: ExcludeSemantics(
                        child: Text(
                          count == 0
                              ? context.l10n.selectEpisodes
                              : context.l10n.downloadCountEpisodes(count),
                          style: AppText.button.copyWith(
                            color: count == 0
                                ? AppColors.textTertiary
                                : Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              )
            else
              Material(
                color: count == 0 ? AppColors.surface2 : AppColors.accent,
                borderRadius: BorderRadius.circular(10),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: count == 0 || downloadBusy()
                      ? null
                      : () => popDownload(selectedEpisodes()),
                  child: SizedBox(
                    height: 50,
                    width: double.infinity,
                    child: Center(
                      child: Text(
                        count == 0
                            ? context.l10n.selectEpisodes
                            : context.l10n.downloadCountEpisodes(count),
                        style: AppText.button.copyWith(
                          color: count == 0
                              ? AppColors.textTertiary
                              : Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ════════════════════════════════════════════════════════════════════
  // Minimal (number-wheel) presentation. Shares every bit of the classic
  // state above — sub/dub, season, source/quality, search — and returns the
  // identical (quality, category, episodes) result. Only the selection widget
  // (a wheel picking "how many from the top") and the chrome differ.
  // ════════════════════════════════════════════════════════════════════


  Widget _episodeSearchField() {
    return TextField(
      controller: searchCtrl,
      focusNode: searchFocus,
      onChanged: (v) => setState(() => setQuery(v)),
      style: AppText.body.copyWith(color: AppColors.textPrimary),
      cursorColor: AppColors.accent,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        isDense: true,
        hintText: context.l10n.searchEpisodes,
        hintStyle: AppText.body.copyWith(color: AppColors.textTertiary),
        prefixIcon: const Icon(
          Icons.search_rounded,
          color: AppColors.textTertiary,
          size: 20,
        ),
        suffixIcon: query().isEmpty
            ? null
            : Semantics(
                button: true,
                label: context.l10n.clear,
                child: IconButton(
                  icon: const Icon(
                    Icons.close_rounded,
                    color: detailMutedText,
                    size: 20,
                  ),
                  tooltip: context.l10n.clear,
                  onPressed: () {
                    searchCtrl.clear();
                    setState(() => setQuery(''));
                  },
                ),
              ),
        filled: true,
        fillColor: AppColors.surface2,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  Widget _categoryChip(String c) {
    final selected = c == category();
    final label = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      child: Text(
        c == 'dub' ? context.l10n.dub : context.l10n.sub,
        style: AppText.body.copyWith(
          color: selected ? Colors.white : AppColors.textSecondary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
    if (sl<AppMode>().isTv) {
      return TvFocusable(
        onTap: () => setCategory(c),
        semanticLabel: c == 'dub' ? context.l10n.dub : context.l10n.sub,
        child: Material(
          color: selected ? AppColors.accent : AppColors.surface2,
          borderRadius: BorderRadius.circular(8),
          clipBehavior: Clip.antiAlias,
          // label is shared with the phone branch below — exclude it here
          // instead of touching it, so semanticLabel is the only announcement.
          child: ExcludeSemantics(child: label),
        ),
      );
    }
    return Material(
      color: selected ? AppColors.accent : AppColors.surface2,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: () => setCategory(c), child: label),
    );
  }

  Widget _sourceSection() {
    if (!loadingSources() && seasonEps().isEmpty) {
      return Text(context.l10n.noEpisodesToDownload, style: AppText.caption);
    }
    if (loadingSources()) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: AppColors.accent,
            ),
          ),
        ),
      );
    }
    final srcs = sources() ?? const <VideoSource>[];
    if (srcs.isEmpty) {
      // Couldn't resolve here (e.g. HLS-only) — each episode still tries at
      // download time; fall back to best available.
      return Text(
        context.l10n.autoBestAvailable,
        style: AppText.caption.copyWith(color: AppColors.textSecondary),
      );
    }
    final maxH = MediaQuery.of(context).size.height * 0.22;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxH),
      child: SingleChildScrollView(
        child: Column(
          children: [
            for (var i = 0; i < srcs.length; i++) _sourceRow(srcs[i], i),
          ],
        ),
      ),
    );
  }

  Widget _sourceRow(VideoSource s, int i) {
    final sel = i == selectedSourceIdx();
    final label = downloadSourceName(context.l10n, s, i);
    final hasQuality = s.quality != null && s.quality!.trim().isNotEmpty;
    void onTap() {
      if (submitting()) return;
      setState(() {
        setSelectedSourceIdx(i);
        setQuality(hasQuality ? s.quality!.trim() : 'best');
      });
    }

    final content = Row(
      children: [
        Icon(
          sel ? Icons.radio_button_checked : Icons.radio_button_off,
          color: sel ? AppColors.accent : AppColors.textTertiary,
          size: 18,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: AppText.caption.copyWith(color: AppColors.textPrimary),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (hasQuality) ...[
          const SizedBox(width: 8),
          Text(
            s.quality!.trim(),
            style: AppText.caption.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ],
    );
    if (sl<AppMode>().isTv) {
      // Match the Sub/Dub chip: a clean Material with NO own border, and the
      // 8px gap OUTSIDE TvFocusable so its focus ring hugs the row (was offset
      // by an inner margin + fought the row's own border — the "misaligned,
      // day-and-night" highlight testers reported). Selection = accent fill +
      // checked radio; focus = TvFocusable's ring.
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: TvListFocusable(
          // full-width row — scaling overflows the sheet edges
          onTap: onTap,
          semanticLabel: hasQuality ? '$label, ${s.quality!.trim()}' : label,
          child: Material(
            color: sel ? AppColors.accentSoft : AppColors.surface2,
            borderRadius: BorderRadius.circular(10),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              // content is shared with the phone branch below — exclude it
              // here instead of touching it.
              child: ExcludeSemantics(child: content),
            ),
          ),
        ),
      );
    }
    final visual = Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: sel ? AppColors.accentSoft : AppColors.surface2,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: sel ? AppColors.accent : AppColors.hairline,
          width: sel ? 1 : 0.5,
        ),
      ),
      child: content,
    );
    return GestureDetector(onTap: onTap, child: visual);
  }

  /// Season dropdown pill — opens the shared dark season picker sheet.
  Widget _seasonDropdown() {
    Future<void> openPicker() async {
      final picked = await showModalBottomSheet<int>(
        context: context,
        backgroundColor: AppColors.surface,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (_) => SeasonSheet(seasons: seasons(), currentSeason: season()),
      );
      if (picked != null && picked != season()) {
        setState(() {
          setSeason(picked);
          setQuery(''); // don't carry a stale filter into the new season
          searchCtrl.clear();
        });
        resolveSources(); // sources differ per season
      }
    }

    final visual = Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${context.l10n.season} $season()',
              style: AppText.headline,
            ),
          ),
          const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: AppColors.textPrimary,
            size: 22,
          ),
        ],
      ),
    );

    if (sl<AppMode>().isTv) {
      return TvFocusable(
        onTap: openPicker,
        semanticLabel: context.l10n.seasonNumber(season()),
        child: Material(
          color: AppColors.surface2,
          borderRadius: BorderRadius.circular(10),
          clipBehavior: Clip.antiAlias,
          // visual is shared with the phone branch below — exclude it here
          // instead of touching it.
          child: ExcludeSemantics(child: visual),
        ),
      );
    }
    return Material(
      color: AppColors.surface2,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: openPicker, child: visual),
    );
  }

  /// Horizontal episode card: 16:9 thumbnail with a selection check overlay +
  /// "E{n}" and the title beneath. Tap to toggle.
  Widget _episodeCard(Episode e, int i) {
    final sel = selectedIds.contains(e.id);
    final thumb = (e.thumbnail != null && e.thumbnail!.isNotEmpty)
        ? e.thumbnail!
        : coverUrl;
    final epNum = epNumOf(e, i);
    final title = e.title.trim();
    final hasTitle =
        title.isNotEmpty && title != context.l10n.episodeLabel(epNum);
    void onTap() => setState(() {
      if (sel) {
        selectedIds.remove(e.id);
      } else {
        selectedIds.add(e.id);
      }
    });
    final card = SizedBox(
      width: 132,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            // Selection = a thin accent ring around the thumbnail (no heavy
            // colour wash).
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: sel ? AppColors.accent : Colors.transparent,
                width: 2,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Stack(
                children: [
                  SizedBox(
                    width: 132,
                    height: 74, // 16:9
                    child: thumb.isNotEmpty
                        ? CachedNetworkImage(
                            imageUrl: thumb,
                            httpHeaders: coverHeaders,
                            fit: BoxFit.cover,
                            memCacheWidth: 280,
                            placeholder: (c, u) =>
                                ColoredBox(color: AppColors.surface2),
                            errorWidget: (c, u, e) =>
                                ColoredBox(color: AppColors.surface2),
                          )
                        : ColoredBox(color: AppColors.surface2),
                  ),
                  // Small check badge — filled accent only when selected, a
                  // subtle dark chip otherwise (so it reads on any thumbnail).
                  Positioned(
                    top: 5,
                    right: 5,
                    child: Container(
                      decoration: BoxDecoration(
                        color: sel ? AppColors.accent : const Color(0x99000000),
                        shape: BoxShape.circle,
                      ),
                      padding: const EdgeInsets.all(2),
                      child: Icon(
                        sel ? Icons.check_rounded : Icons.add_rounded,
                        size: 14,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            context.l10n.episodeNumberShort(epNum),
            style: AppText.caption.copyWith(
              color: sel ? AppColors.accent : AppColors.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (hasTitle)
            Text(
              title,
              style: AppText.caption.copyWith(color: AppColors.textSecondary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
        ],
      ),
    );
    if (sl<AppMode>().isTv) {
      return TvFocusable(
        onTap: onTap,
        semanticLabel: hasTitle
            ? context.l10n.episodeSemanticWithTitle(epNum, title)
            : context.l10n.episodeSemantic(epNum),
        // card is shared with the phone branch below — exclude it here
        // instead of touching it.
        child: ExcludeSemantics(child: card),
      );
    }
    return GestureDetector(onTap: onTap, child: card);
  }

  Widget _textBtn(String label, VoidCallback onTap) {
    if (sl<AppMode>().isTv) {
      return TvFocusable(
        onTap: onTap,
        semanticLabel: label,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          // Excluded — semanticLabel above already announces this text.
          child: ExcludeSemantics(
            child: Text(
              label,
              style: AppText.caption.copyWith(
                color: AppColors.accent,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      );
    }
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Text(
        label,
        style: AppText.caption.copyWith(
          color: AppColors.accent,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
