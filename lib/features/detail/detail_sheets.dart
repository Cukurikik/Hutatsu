// Download sheet: season/source/quality selection state.
// Split from the detail library into its own library (god-file split
// round 2); the minimal and full presentations live in
// detail_download_sheet_minimal.dart / detail_download_sheet_full.dart.
// Behaviour unchanged.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/async/latest_only.dart';
import '../../core/ui/app_dialog.dart';
import '../../core/download/download_size_estimate.dart';
import '../../core/download/download_prefs.dart';
import '../../core/storage/storage_info.dart';
import 'chapter_download_range_sheet.dart';
import 'chapter_download_selection.dart';
import 'detail_batch_download_plan.dart';
import '../../core/di/injector.dart';
import '../../core/download/download_manager.dart';
import '../../core/models/episode.dart';
import '../../core/models/episode_filter.dart';
import 'package:hutatsu/core/collections/stable_sort.dart';
import '../../core/models/video_source.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import 'detail_download_sheet_full.dart';
import 'detail_download_sheet_minimal.dart';



// Download sheet — season dropdown (multi-season) + a real SOURCE/quality list
// (resolved from the season's first episode, like the player) + tappable
// thumbnail episode rows you multi-select. The selected quality is applied
// separately to each episode; single downloads use the server picker above.
class DownloadSheet extends StatefulWidget {
  const DownloadSheet({
    super.key,
    required this.title,
    required this.episodesBySeason,
    required this.initialSeason,
    required this.resolve,
    required this.coverUrl,
    required this.coverHeaders,
    required this.initialCategory,
    required this.availableCategories,
    required this.resolveEpisodes,
    this.minimal = false,
    this.finishedIds = const {},
    this.inProgressIds = const {},
    this.unavailableIds = const {},
  });

  /// Minimal presentation: a number-wheel "how many episodes" picker instead
  /// of the per-episode thumbnail grid. Same state, same result — only the
  /// selection UI + chrome differ (see DownloadSheetMinimalBuilder).
  final bool minimal;
  final String title;
  final Map<int, List<Episode>> episodesBySeason;
  final int initialSeason;
  final Future<List<VideoSource>> Function(Episode) resolve;
  final ImageUrl coverUrl;
  final Map<String, String>? coverHeaders;

  /// Current sub/dub category + what the title offers. The Sub/Dub toggle is
  /// only shown when [availableCategories] has more than one. Switching it
  /// re-resolves the episode list via [resolveEpisodes].
  final String initialCategory;
  final List<String> availableCategories;
  final Future<Map<int, List<Episode>>> Function(String category)
  resolveEpisodes;

  /// Watched / in-progress / already-downloaded episode ids for the
  /// unwatched-first default selection and budget plan. Empty (the TV
  /// path before it passes them, tests) keeps the whole-season default.
  final Set<EntityId> finishedIds;
  final Set<EntityId> inProgressIds;
  final Set<EntityId> unavailableIds;

  @override
  State<DownloadSheet> createState() => _DownloadSheetState();
}

class _DownloadSheetState extends State<DownloadSheet> {
  String _quality = 'best';
  late int _season;
  late String _category;
  late Map<int, List<Episode>> _episodesBySeason;
  final Set<EntityId> _selectedIds = {};
  late Map<String, Episode> _byId;

  // Real, resolved download sources for the current season's first episode.
  List<VideoSource>? _sources; // null = loading, [] = none found
  bool _loadingSources = true;
  int _selectedSourceIdx = 0;

  // ~size for the selected source (first episode only; totals scale by
  // episode count). Keyed so a stale fetch can't overwrite a newer pick.
  int? _sizePerEpisode;
  bool _sizeSolid = false;
  Object? _sizeKey;
  Episode? _sourceEpisode;
  final _latestSource = LatestOnly();
  final _latestCategory = LatestOnly();
  bool _submitting = false;

  // Storage budget for this batch (bytes), null = no limit. Trims the
  // unwatched-first plan only on a solid size estimate.
  int? _budgetBytes;
  int _budgetExcluded = 0;
  bool get _downloadBusy => _submitting;

  // Episode search/filter (phone + TV). No autofocus so the TV leanback
  // keyboard doesn't pop the moment the sheet opens.
  final _searchCtrl = TextEditingController();
  final _searchFocus = FocusNode();
  String _query = '';

  // ── Minimal (wheel) mode only ──────────────────────────────────────────
  // The wheel picks a contiguous block: [_count] episodes starting at
  // [_startIdx] in the season (both indexing [_minimalPool], sorted by number).
  // The "From E{n}" control moves the start; the wheel picks how many.
  int _count = 0;
  int _startIdx = 0;
  late final FixedExtentScrollController _wheelCtrl;

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocus.dispose();
    _wheelCtrl.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _season = widget.initialSeason;
    _category = widget.initialCategory;
    _episodesBySeason = widget.episodesBySeason;
    _byId = {
      for (final eps in _episodesBySeason.values)
        for (final e in eps) e.id: e,
    };
    // Default to the unwatched-first plan for the current season:
    // in-progress + unwatched, skipping finished and already
    // downloaded/queued. When everything is finished/downloaded the
    // plan is empty and the whole season stays selected so a deliberate
    // re-download is still one tap (Select all / Clear adjust either way).
    final plan = _planFor(_seasonEps);
    _selectedIds.addAll(
      (plan.episodes.isEmpty ? _seasonEps : plan.episodes).map((e) => e.id),
    );
    // Minimal wheel starts at the first planned episode and counts the
    // plan, so it also skips the watched head of the season.
    final pool = _minimalPool;
    _startIdx = plan.episodes.isEmpty
        ? 0
        : pool.indexWhere((e) => e.id == plan.episodes.first.id).clamp(0, pool.length);
    if (_startIdx >= pool.length) _startIdx = 0;
    _count = plan.episodes.isEmpty
        ? _seasonEps.length
        : plan.episodes.length.clamp(1, pool.length - _startIdx);
    _wheelCtrl = FixedExtentScrollController(
      initialItem: (_count - 1).clamp(0, 1 << 30),
    );
    _resolveSources();
  }

  /// Sorted-pool cache, keyed by the season's source list identity.
  /// The getter below was called per wheel item / label / count, and
  /// each call re-sorted the whole season (measured 0.334 ms per sort
  /// at n=1100; the wheel alone repaid it per child). The source list
  /// is replaced wholesale on a season/category switch and never
  /// mutated in place, so identity is a sound cache key; a different
  /// season holding the same list object still sorts identically.
  List<Episode>? _minimalPoolSource;
  List<Episode>? _minimalPoolCache;

  /// The current season's episodes, sorted by number — the wheel indexes into
  /// this so "From E{n}" and the count line up with ascending episode numbers.
  List<Episode> get _minimalPool {
    final source = _episodesBySeason[_season] ?? const <Episode>[];
    final cache = _minimalPoolCache;
    if (cache != null && identical(source, _minimalPoolSource)) {
      return cache;
    }
    final sorted = stableSorted(
      source,
      ((Episode a, Episode b) => (a.number ?? 0).compareTo(b.number ?? 0))
          .thenBy((e) => e.title.toLowerCase())
          .thenBy((e) => e.id),
    );
    _minimalPoolSource = source;
    _minimalPoolCache = sorted;
    return sorted;
  }

  int get _maxCount => (_minimalPool.length - _startIdx).clamp(0, 1 << 30);

  /// The episode number at pool index [idx] — used for the "From E{n}" label
  /// and the wheel, so the wheel reads as real episode numbers (E8, E9 …)
  /// starting at the chosen start, not an abstract 1-based count.
  int _epNumAt(int idx) {
    final pool = _minimalPool;
    if (pool.isEmpty) return 1;
    final j = idx.clamp(0, pool.length - 1);
    return pool[j].number?.toInt() ?? (j + 1);
  }

  int get _startNum => _epNumAt(_startIdx);

  /// Re-align the wheel to [_count] after the pool/start changed underneath it
  /// (season / sub-dub / start). No-op in classic mode (wheel not built).
  void _syncWheel() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_wheelCtrl.hasClients) return;
      final maxIdx = (_maxCount - 1).clamp(0, 1 << 30);
      final target = (_count - 1).clamp(0, maxIdx);
      if (_wheelCtrl.selectedItem != target) _wheelCtrl.jumpToItem(target);
    });
  }

  /// The episodes the wheel currently picks: [_count] episodes from [_startIdx]
  /// — the exact same shape (sorted by number) the classic grid returns.
  List<Episode> get _minimalEpisodes {
    final pool = _minimalPool;
    if (pool.isEmpty) return const [];
    final start = _startIdx.clamp(0, pool.length - 1);
    final n = _count.clamp(1, pool.length - start);
    return pool.sublist(start, start + n);
  }

  /// Switch sub/dub: re-resolve the episode list for [cat] (dub episodes have
  /// different URLs), keep the season if it still exists, then re-resolve the
  /// source/quality options.
  Future<void> _setCategory(String cat) async {
    if (cat == _category || _submitting) return;
    final request = _latestCategory.next();
    _latestSource.invalidate();
    setState(() {
      _category = cat;
      _loadingSources = true;
      _sources = null;
    });
    try {
      final byS = await widget.resolveEpisodes(cat);
      if (!mounted || !_latestCategory.isCurrent(request)) return;
      final seasons = byS.keys.toList()..sort();
      final season = byS.containsKey(_season)
          ? _season
          : (seasons.isEmpty ? _season : seasons.first);
      setState(() {
        _episodesBySeason = byS;
        _byId = {
          for (final eps in byS.values)
            for (final e in eps) e.id: e,
        };
        _season = season;
        final seasonEps = byS[season] ?? const <Episode>[];
        final plan = _planFor(seasonEps);
        _selectedIds
          ..clear()
          ..addAll(
            (plan.episodes.isEmpty ? seasonEps : plan.episodes).map(
              (e) => e.id,
            ),
          );
        _startIdx = 0;
        _count = plan.episodes.isEmpty
            ? seasonEps.length
            : plan.episodes.length;
      });
      await _resolveSources();
      _syncWheel();
    } catch (_) {
      if (mounted && _latestCategory.isCurrent(request)) {
        setState(() {
          _loadingSources = false;
          _sources = [];
          _episodesBySeason = {};
          _byId = {};
          _selectedIds.clear();
          _count = 0;
        });
      }
    }
  }

  int _h(VideoSource s) {
    final m = RegExp(r'(\d{3,4})').firstMatch(s.quality ?? '');
    return m == null ? 0 : int.parse(m.group(1)!);
  }

  /// Resolve the first episode of the current season to show the real
  /// server/quality options (the batch download applies the chosen quality to
  /// every selected episode).
  Future<void> _resolveSources() async {
    final request = _latestSource.next();
    setState(() {
      _loadingSources = true;
      _sources = null;
    });
    final eps = _seasonEps;
    if (eps.isEmpty) {
      setState(() {
        _loadingSources = false;
        _sources = [];
      });
      return;
    }
    try {
      final all = await widget.resolve(eps.first);
      if (!mounted || !_latestSource.isCurrent(request)) return;
      // HLS + direct are both downloadable now; show them all, best first.
      // Equal heights keep provider order (its mirror preference);
      // ranked.first is preselected, so ties must not reshuffle.
      final ranked = stableSorted(
        DownloadManager.sourcesForDownloadCategory(all, _category),
        (a, b) => _h(b).compareTo(_h(a)),
      );
      setState(() {
        _sourceEpisode = eps.first;
        _sources = ranked;
        _selectedSourceIdx = 0;
        _quality = ranked.isNotEmpty
            ? (ranked.first.quality ?? 'best')
            : 'best';
        _loadingSources = false;
      });
    } catch (_) {
      if (mounted && _latestSource.isCurrent(request)) {
        setState(() {
          _loadingSources = false;
          _sources = [];
        });
      }
    }
  }

  /// Refresh the ~size for the selected source. Cheap no-op unless the
  /// source or first episode changed (key guard); safe to call from build.
  /// Only the first episode is fetched — per-episode sizes vary, so every
  /// number shown wears a "~".
  void _refreshSize() {
    final srcs = _sources;
    VideoSource? src;
    if (srcs != null && srcs.isNotEmpty && _selectedSourceIdx < srcs.length) {
      src = srcs[_selectedSourceIdx];
    }
    final first = _sourceEpisode;
    final key = (
      src?.url,
      src?.quality,
      src?.headers?.toString(),
      first?.url,
      first?.runtimeMinutes,
    );
    if (key == _sizeKey) return;
    _sizeKey = key;
    _sizePerEpisode = null;
    _sizeSolid = false;
    if (src == null) return;
    estimateEpisodeBytes(src, runtimeMinutes: first?.runtimeMinutes).then((
      est,
    ) {
      if (!mounted || key != _sizeKey) return;
      setState(() {
        _sizePerEpisode = est?.bytes;
        _sizeSolid = est?.solid ?? false;
      });
      if (_budgetBytes != null && _sizeSolid) _applyBudget(_budgetBytes);
    });
  }

  Widget _sizeLine(int count, {bool centered = false}) {
    final perEp = _sizePerEpisode;
    if (perEp == null || count == 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        context.l10n.downloadSizeEstimate(
          formatApproxBytes(perEp),
          formatApproxBytes(perEp * count),
        ),
        textAlign: centered ? TextAlign.center : TextAlign.start,
        style: AppText.caption.copyWith(color: AppColors.textSecondary),
      ),
    );
  }


  BatchDownloadPlan _planFor(List<Episode> eps) => planBatchDownload(
    episodes: eps,
    finishedIds: widget.finishedIds,
    inProgressIds: widget.inProgressIds,
    unavailableIds: widget.unavailableIds,
    perEpisodeBytes: _sizePerEpisode,
    estimateSolid: _sizeSolid,
    budgetBytes: _budgetBytes,
  );

  /// Apply the chosen budget to the current season's selection. Only a
  /// solid estimate trims; without one the selection is left alone and
  /// the budget line says so instead of pretending.
  void _applyBudget(int? budget) {
    setState(() {
      _budgetBytes = budget;
      final plan = _planFor(_seasonEps);
      _budgetExcluded = plan.excludedByBudget;
      if (plan.budgetEnforced || budget == null) {
        _selectedIds
          ..removeAll(_seasonEps.map((e) => e.id))
          ..addAll(plan.episodes.map((e) => e.id));
        if (widget.minimal) {
          _count = plan.episodes.length.clamp(0, _maxCount);
        }
      }
    });
    _syncWheel();
  }

  Widget _budgetLine() {
    const gib = 1 << 30;
    final options = <(String, int?)>[
      (context.l10n.downloadBudgetNoLimit, null),
      ('1 GB', gib),
      ('2 GB', 2 * gib),
      ('5 GB', 5 * gib),
      ('10 GB', 10 * gib),
    ];
    final skipped = widget.finishedIds.isNotEmpty ||
        widget.unavailableIds.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.downloadStorageBudget, style: AppText.overline),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final (label, value) in options)
                ChoiceChip(
                  label: Text(label),
                  selected: _budgetBytes == value,
                  onSelected: (_) => _applyBudget(value),
                ),
            ],
          ),
          if (skipped)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                context.l10n.downloadSkipsWatched,
                style: AppText.caption.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          if (_budgetBytes != null && _budgetExcluded > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                context.l10n.downloadBudgetTrimmed(_budgetExcluded),
                style: AppText.caption.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Pop with the chosen episodes, warning first when a SOLID estimate
  /// exceeds free storage. Guesses and unknowns skip the warning silently —
  /// no false alarms.
  Future<void> _popDownload(List<Episode> episodes) async {
    if (_downloadBusy || episodes.isEmpty) return;
    final choice = (
      quality: _quality,
      category: _category,
      episodes: List<Episode>.of(episodes),
    );
    final perEp = _sizePerEpisode;
    setState(() => _submitting = true);
    try {
      if (perEp != null && _sizeSolid) {
        final prefs = sl<DownloadPrefs>();
        final total = perEp * episodes.length;
        final free = await StorageInfo.freeBytes(
          destination: prefs.locationUri,
          privateStorage: prefs.keepPrivate,
        );
        if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
        if (free != null && total > free) {
          final go = await AppDialog.confirm(
            context,
            title: context.l10n.storageLowTitle,
            message: context.l10n.storageLowBody(
              formatApproxBytes(total),
              formatApproxBytes(free),
            ),
            confirmLabel: context.l10n.downloadAnyway,
          );
          if (!go || !mounted) return;
        }
      }
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context, choice);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  List<int> get _seasons => _episodesBySeason.keys.toList()..sort();
  bool get _multiSeason => _seasons.length > 1;
  List<Episode> get _seasonEps => _episodesBySeason[_season] ?? const [];

  /// The current season's episodes narrowed by the search query. Equals
  /// [_seasonEps] when the query is empty, so every path below is unchanged
  /// when the user isn't searching.
  List<Episode> get _filtered => filterEpisodes(_seasonEps, _query);

  List<Episode> get _selectedEpisodes => stableSorted(
    _selectedIds.map((id) => _byId[id]).whereType<Episode>().toList(),
    ((Episode a, Episode b) => (a.number ?? 0).compareTo(b.number ?? 0))
        .thenBy((e) => e.title.toLowerCase())
        .thenBy((e) => e.id),
  );

  int _epNum(Episode e, int i) => e.number?.toInt() ?? (i + 1);

  // Select-all / Clear act on the *filtered* view, so "filter to OVA →
  // Select all" grabs just the matches. With no query, _filtered == _seasonEps.
  void _selectAllInSeason() =>
      setState(() => _selectedIds.addAll(_filtered.map((e) => e.id)));

  void _clearSeason() =>
      setState(() => _selectedIds.removeAll(_filtered.map((e) => e.id)));

  bool get _allSeasonSelected =>
      _filtered.isNotEmpty &&
      _filtered.every((e) => _selectedIds.contains(e.id));

  Future<void> _pickCustomRange() async {
    final episodes = _seasonEps;
    if (episodes.isEmpty) return;

    final range = await showModalBottomSheet<({int from, int to})>(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => ChapterDownloadRangeSheet(
        chapters: episodes,
        initialFromIndex: 0,
        initialToIndex: (episodes.length - 1).clamp(0, 9),
        unavailableUrls: const {},
        isChapter: false,
      ),
    );
    if (range == null || !mounted) return;

    final updated = replaceSeasonSelectionWithRange(
      selectedIds: _selectedIds,
      seasonEpisodes: episodes,
      fromIndex: range.from,
      toIndex: range.to,
    );
    setState(() {
      _selectedIds
        ..clear()
        ..addAll((updated).map(EntityId.new));
    });
  }

  @override

  @override
  Widget build(BuildContext context) {
    if (widget.minimal) {
      return DownloadSheetMinimalBuilder(
        context: context,
        isMounted: () => mounted,
        setState: setState,
        title: widget.title,
        availableCategories: widget.availableCategories,
        quality: () => _quality,
        setQuality: (v) => _quality = v,
        category: () => _category,
        season: () => _season,
        setSeason: (v) => _season = v,
        startIdx: () => _startIdx,
        setStartIdx: (v) => _startIdx = v,
        count: () => _count,
        setCount: (v) => _count = v,
        selectedSourceIdx: () => _selectedSourceIdx,
        setSelectedSourceIdx: (v) => _selectedSourceIdx = v,
        sources: () => _sources,
        loadingSources: () => _loadingSources,
        downloadBusy: () => _downloadBusy,
        multiSeason: () => _multiSeason,
        seasons: () => _seasons,
        seasonEps: () => _seasonEps,
        minimalPool: () => _minimalPool,
        minimalEpisodes: () => _minimalEpisodes,
        maxCountOf: () => _maxCount,
        startNum: () => _startNum,
        epNumAt: _epNumAt,
        wheelCtrl: _wheelCtrl,
        setCategory: _setCategory,
        resolveSources: _resolveSources,
        syncWheel: _syncWheel,
        refreshSize: _refreshSize,
        sizeLine: _sizeLine,
        budgetLine: _budgetLine,
        popDownload: _popDownload,
      ).build(context);
    }
    return DownloadSheetFullBuilder(
      context: context,
      isMounted: () => mounted,
      setState: setState,
      title: widget.title,
      availableCategories: widget.availableCategories,
      coverUrl: widget.coverUrl,
      coverHeaders: widget.coverHeaders,
      selectedIds: _selectedIds,
      season: () => _season,
      setSeason: (v) => _season = v,
      query: () => _query,
      setQuery: (v) => _query = v,
      searchCtrl: _searchCtrl,
      searchFocus: _searchFocus,
      category: () => _category,
      setCategory: _setCategory,
      sources: () => _sources,
      loadingSources: () => _loadingSources,
      quality: () => _quality,
      setQuality: (v) => _quality = v,
      selectedSourceIdx: () => _selectedSourceIdx,
      setSelectedSourceIdx: (v) => _selectedSourceIdx = v,
      submitting: () => _submitting,
      downloadBusy: () => _downloadBusy,
      multiSeason: () => _multiSeason,
      seasons: () => _seasons,
      seasonEps: () => _seasonEps,
      filtered: () => _filtered,
      selectedEpisodes: () => _selectedEpisodes,
      allSeasonSelected: () => _allSeasonSelected,
      refreshSize: _refreshSize,
      sizeLine: _sizeLine,
      budgetLine: _budgetLine,
      pickCustomRange: _pickCustomRange,
      selectAllInSeason: _selectAllInSeason,
      clearSeason: _clearSeason,
      popDownload: _popDownload,
      resolveSources: _resolveSources,
      epNumOf: _epNum,
    ).build(context);
  }
}
