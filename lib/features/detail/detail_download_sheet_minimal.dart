// Minimal wheel presentation of the download sheet.
// Extracted from detail_sheets.dart (god-file split round 2); behaviour unchanged.
import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPicker;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/ui/haptics.dart';

import '../../core/models/episode.dart';
import 'episode_filter.dart';
import '../../core/models/video_source.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';

import 'detail_episodes_header.dart';
import 'detail_source_label.dart';

/// Minimal (wheel) presentation of the download sheet, extracted from the
/// sheet's state as its own builder class (god-file split round 2). Layout,
/// text and tap behaviour are unchanged; everything the state owned arrives
/// as a field, getter/setter or callback, so reads and writes still hit the
/// live state exactly where the original code did.
class DownloadSheetMinimalBuilder {
  const DownloadSheetMinimalBuilder({
    required this.context,
    required this.isMounted,
    required this.setState,
    required this.title,
    required this.availableCategories,
    required this.quality,
    required this.setQuality,
    required this.category,
    required this.season,
    required this.setSeason,
    required this.startIdx,
    required this.setStartIdx,
    required this.count,
    required this.setCount,
    required this.selectedSourceIdx,
    required this.setSelectedSourceIdx,
    required this.sources,
    required this.loadingSources,
    required this.downloadBusy,
    required this.multiSeason,
    required this.seasons,
    required this.seasonEps,
    required this.minimalPool,
    required this.minimalEpisodes,
    required this.maxCountOf,
    required this.startNum,
    required this.epNumAt,
    required this.wheelCtrl,
    required this.setCategory,
    required this.resolveSources,
    required this.syncWheel,
    required this.refreshSize,
    required this.sizeLine,
    required this.budgetLine,
    required this.popDownload,
  });

  final BuildContext context;
  final bool Function() isMounted;
  final void Function(void Function()) setState;
  final String title;
  final List<String> availableCategories;
  final String Function() quality;
  final void Function(String) setQuality;
  final String Function() category;
  final int Function() season;
  final void Function(int) setSeason;
  final int Function() startIdx;
  final void Function(int) setStartIdx;
  final int Function() count;
  final void Function(int) setCount;
  final int Function() selectedSourceIdx;
  final void Function(int) setSelectedSourceIdx;
  final List<VideoSource>? Function() sources;
  final bool Function() loadingSources;
  final bool Function() downloadBusy;
  final bool Function() multiSeason;
  final List<int> Function() seasons;
  final List<Episode> Function() seasonEps;
  final List<Episode> Function() minimalPool;
  final List<Episode> Function() minimalEpisodes;
  final int Function() maxCountOf;
  final int Function() startNum;
  final int Function(int) epNumAt;
  final FixedExtentScrollController wheelCtrl;
  final Future<void> Function(String) setCategory;
  final Future<void> Function() resolveSources;
  final void Function() syncWheel;
  final void Function() refreshSize;
  final Widget Function(int, {bool centered}) sizeLine;
  final Widget Function() budgetLine;
  final Future<void> Function(List<Episode>) popDownload;

  String _qualityLabel(AppLocalizations l10n) {
    if (loadingSources()) return '…';
    final srcs = sources() ?? const <VideoSource>[];
    if (srcs.isEmpty) return l10n.auto;
    return (quality().isEmpty || quality() == 'best') ? l10n.best : quality();
  }

  String _rangeLabel(AppLocalizations l10n, List<Episode> eps) {
    int numOf(Episode e, int fallback) => e.number?.toInt() ?? fallback;
    final first = numOf(eps.first, 1);
    final last = numOf(eps.last, eps.length);
    return eps.length == 1
        ? l10n.episodeNumberShort(first)
        : l10n.episodeRange(first, last);
  }

  void _toggleCategory() {
    if (availableCategories.length < 2) return;
    final other = availableCategories.firstWhere(
      (c) => c != category(),
      orElse: () => category(),
    );
    setCategory(other); // resets count() + re-syncs the wheel
  }

  Future<void> _pickSeason() async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => SeasonSheet(seasons: seasons(), currentSeason: season()),
    );
    if (picked == null || picked == season() || !isMounted()) return;
    setState(() {
      setSeason(picked);
      setStartIdx(0);
      setCount(seasonEps().length); // season() already updated above
    });
    await resolveSources();
    syncWheel();
  }

  /// "From E{n}" — a searchable episode list that sets where the block starts.
  /// Picking a start defaults the count to "rest of the season from here".
  Future<void> _pickStart() async {
    final pool = minimalPool();
    if (pool.isEmpty) return;
    final poolIndexes = episodeIdentityIndexes(pool);
    var q = '';
    final picked = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final matches = filterEpisodes(pool, q);
          return SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 12, bottom: 8),
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.textTertiary.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        context.l10n.startFrom,
                        style: AppText.headline,
                      ),
                    ),
                  ),
                  if (pool.length > 8)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                      child: TextField(
                        onChanged: (v) => setSheet(() => q = v),
                        style: AppText.body.copyWith(
                          color: AppColors.textPrimary,
                        ),
                        cursorColor: AppColors.accent,
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: context.l10n.jumpToEpisode2,
                          hintStyle: AppText.body.copyWith(
                            color: AppColors.textTertiary,
                          ),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            color: AppColors.textTertiary,
                            size: 20,
                          ),
                          filled: true,
                          fillColor: AppColors.surface2,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                  const Divider(color: AppColors.hairline, height: 1),
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      padding: EdgeInsets.zero,
                      itemCount: matches.length,
                      itemBuilder: (c, i) {
                        final ep = matches[i];
                        final idx = episodeIndexOf(poolIndexes, pool, ep);
                        final n = ep.number?.toInt() ?? (idx + 1);
                        final title = ep.title.trim();
                        final hasTitle =
                            title.isNotEmpty &&
                            title != context.l10n.episodeLabel(n);
                        return ListTile(
                          title: Text(
                            hasTitle
                                ? context.l10n.episodeWithTitleDot(n, title)
                                : context.l10n.episodeNumberShort(n),
                            style: AppText.body,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: idx == startIdx()
                              ? Icon(
                                  Icons.check_rounded,
                                  color: AppColors.accent,
                                )
                              : null,
                          onTap: () => Navigator.pop(ctx, idx),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (picked == null || !isMounted()) return;
    setState(() {
      setStartIdx(picked.clamp(0, pool.length - 1));
      setCount(pool.length - startIdx()); // default: rest of the season from here
    });
    syncWheel();
  }

  Future<void> _pickQuality() async {
    final srcs = sources() ?? const <VideoSource>[];
    if (srcs.isEmpty) return;
    final picked = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.textTertiary.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  context.l10n.playerInfoSource,
                  style: AppText.headline,
                ),
              ),
            ),
            const Divider(color: AppColors.hairline, height: 1),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                children: [
                  for (var i = 0; i < srcs.length; i++)
                    ListTile(
                      title: Text(
                        downloadSourceName(context.l10n, srcs[i], i),
                        style: AppText.body,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: i == selectedSourceIdx()
                          ? Icon(Icons.check_rounded, color: AppColors.accent)
                          : ((srcs[i].quality?.trim().isNotEmpty ?? false)
                                ? Text(
                                    srcs[i].quality!.trim(),
                                    style: AppText.caption,
                                  )
                                : null),
                      onTap: () => Navigator.pop(ctx, i),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked == null || !isMounted()) return;
    setState(() {
      setSelectedSourceIdx(picked);
      final q = srcs[picked].quality;
      setQuality((q != null && q.trim().isNotEmpty) ? q.trim() : 'best');
    });
  }

  Widget _minimalMetaSeg(String label, {VoidCallback? onTap}) {
    final txt = Text(
      label,
      style: AppText.body.copyWith(
        color: onTap == null ? AppColors.textTertiary : AppColors.textPrimary,
        fontWeight: FontWeight.w600,
        decoration: TextDecoration.underline,
        decorationColor: AppColors.textTertiary,
        decorationStyle: TextDecorationStyle.dotted,
      ),
    );
    if (onTap == null) return txt;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        AppHaptics.selection();
        onTap();
      },
      child: txt,
    );
  }

  Widget _minimalMetaLine() {
    final segs = <Widget>[];
    void add(Widget w) {
      if (segs.isNotEmpty) {
        segs.add(
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              '·',
              style: AppText.body.copyWith(color: AppColors.textTertiary),
            ),
          ),
        );
      }
      segs.add(w);
    }

    if (availableCategories.length > 1) {
      add(
        _minimalMetaSeg(
          category() == 'dub' ? context.l10n.dub : context.l10n.sub,
          onTap: _toggleCategory,
        ),
      );
    }
    if (multiSeason()) {
      add(
        _minimalMetaSeg(context.l10n.seasonNumber(season()), onTap: _pickSeason),
      );
    }
    // "From E{n}" — the movable start point (searchable picker).
    if (minimalPool().length > 1) {
      add(
        _minimalMetaSeg(context.l10n.fromEpisode(startNum()), onTap: _pickStart),
      );
    }
    final srcs = sources() ?? const <VideoSource>[];
    add(
      _minimalMetaSeg(
        _qualityLabel(context.l10n),
        onTap: (loadingSources() || srcs.isEmpty) ? null : _pickQuality,
      ),
    );

    return Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: segs);
  }

  Widget _wheelPicker() {
    final maxCount = maxCountOf().clamp(1, 1 << 30);
    return SizedBox(
      height: 196,
      child: ShaderMask(
        // Fade the neighbours toward the sheet background so the centre number
        // reads as selected — the dimmed-neighbour look of the reference.
        shaderCallback: (rect) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            Colors.white,
            Colors.white,
            Colors.transparent,
          ],
          stops: [0.0, 0.32, 0.68, 1.0],
        ).createShader(rect),
        blendMode: BlendMode.dstIn,
        // Builder form: only the visible wheel items are built. The
        // children-list form built one widget per count (up to the whole
        // season) on every sheet rebuild — and each epNumAt re-sorted
        // the pool — measured 162 ms per build at n=1100, repaid on
        // every wheel tick because onSelectedItemChanged setStates.
        child: CupertinoPicker.builder(
          scrollController: wheelCtrl,
          itemExtent: 62,
          squeeze: 1.15,
          useMagnifier: false,
          backgroundColor: Colors.transparent,
          selectionOverlay: Container(
            decoration: const BoxDecoration(
              border: Border(
                top: BorderSide(color: AppColors.hairline, width: 1),
                bottom: BorderSide(color: AppColors.hairline, width: 1),
              ),
            ),
          ),
          onSelectedItemChanged: (i) {
            AppHaptics.selection();
            setState(() => setCount(i + 1));
          },
          childCount: maxCount,
          itemBuilder: (context, i) => Center(
            // Show the END episode number (E{start}…E{last}), so picking the
            // start at E8 makes the wheel read 8, 9, 10 … not 1, 2, 3.
            child: Text(
              '${epNumAt(startIdx() + i)}',
              style: const TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _minimalTextBtn(String label, {VoidCallback? onTap}) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Text(
          label,
          style: AppText.button.copyWith(
            color: onTap == null ? AppColors.textTertiary : AppColors.accent,
          ),
        ),
      ),
    );
  }

  Widget build(BuildContext context) {
    final pool = minimalPool();
    final eps = minimalEpisodes();
    final count = eps.length;
    final preview = eps.isEmpty
        ? ''
        : context.l10n.episodeCountWithRange(
            count,
            _rangeLabel(context.l10n, eps),
          );
    refreshSize();
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 12, 22, 16),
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
            Text(
              context.l10n.downloadEpisodes,
              style: AppText.title.copyWith(color: AppColors.accent),
            ),
            const SizedBox(height: 4),
            Text(
              title,
              style: AppText.caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 16),
            _minimalMetaLine(),
            const SizedBox(height: 6),
            if (pool.isEmpty)
              SizedBox(
                height: 196,
                child: Center(
                  child: Text(
                    context.l10n.noEpisodes,
                    style: AppText.body.copyWith(color: AppColors.textTertiary),
                  ),
                ),
              )
            else
              _wheelPicker(),
            const SizedBox(height: 2),
            Center(
              child: Text(
                preview,
                style: AppText.caption.copyWith(color: AppColors.textTertiary),
              ),
            ),
            Center(child: sizeLine(count, centered: true)),
            budgetLine(),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                _minimalTextBtn(
                  context.l10n.cancel,
                  onTap: () => Navigator.pop(context),
                ),
                const SizedBox(width: 26),
                _minimalTextBtn(
                  context.l10n.download,
                  onTap: count == 0 || downloadBusy()
                      ? null
                      : () => popDownload(minimalEpisodes()),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

}
