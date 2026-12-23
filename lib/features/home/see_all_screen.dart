import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../core/app_mode.dart';
import '../../core/async/latest_only.dart';
import 'package:hutatsu/core/collections/dedupe.dart';
import '../../core/di/injector.dart';
import '../../core/models/media_item.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/stremio/stremio_poster_shape.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/poster_card.dart';
import '../../core/poster_source/custom_poster_prefs.dart';
import '../../core/ui/reveal_item.dart';
import '../../core/zmode/metadata_filters.dart';
import '../../core/zmode/zmode_ids.dart';
import '../../l10n/l10n.dart';
import '../search/meta_filter_sheet.dart';
import 'see_all_screen_tv.dart';

/// Full-grid view of a single home row ("See All"). Reuses the home's tap /
/// long-press handlers so an item opens the same Detail / info card.
///
/// When [onLoadMore] is provided the grid paginates: scrolling near the bottom
/// fetches the next page and appends it (infinite scroll). A first page short
/// enough to fit without scrolling index-loads page 2 instead (RB4 siklus 38,
/// phone twin of the TV trigger). When it's null the grid is a fixed list
/// over [items] — byte-for-byte the pre-pagination behaviour, so search / JS /
/// non-paginating callers are unchanged.
class SeeAllScreen extends StatefulWidget {
  const SeeAllScreen({
    super.key,
    required this.title,
    required this.items,
    required this.onTap,
    this.onLongPress,
    this.tagsFor,
    this.onLoadMore,
    this.lazyFixedList = false,
    this.onSearch,
    this.filterKind,
    this.initialFilters = const MetaFilters(),
    this.surface = CustomPosterSurface.home,
    this.actionTimeout = const Duration(seconds: 30),
  });

  final String title;
  final List<MediaItem> items;
  final void Function(MediaItem) onTap;
  final void Function(MediaItem)? onLongPress;

  /// Optional per-item poster badges (e.g. SUB/DUB/MOVIE). When null no tags are
  /// drawn — keeps the home "See All" callers unchanged.
  final List<String> Function(MediaItem)? tagsFor;

  /// Optional next-page fetcher for infinite scroll. `page` is 1-based and the
  /// initial [items] ARE page 1, so the first call requests page 2. Returning an
  /// empty list (or only already-seen items) ends pagination. Null → fixed list.
  final Future<List<MediaItem>> Function(int page)? onLoadMore;

  /// For rows that have no server-side paging (legacy JS providers): reveal
  /// [items] in batches on scroll. No extra network — the provider already
  /// returned the whole row — but the grid behaves like an infinite list.
  final bool lazyFixedList;

  /// Optional query/filter fetcher. When set, the app bar exposes search and
  /// filters and the grid can be refreshed without leaving this page.
  ///
  /// Empty-query contract (RB4 siklus 38, jarum review37): paging routes
  /// through this fetcher with the SUBMITTED query, which is '' before any
  /// search — and a short first page index-loads page 2 on open. Callers
  /// must therefore treat `onSearch('', filters, page)` for page > 1 as
  /// browsing the catalogue (the production streaming caller does:
  /// streamingServicePage with an empty query is the catalogue), never as
  /// an error or an empty result. A future search-only caller whose
  /// empty-query semantics differ must not pass [onSearch] alone.
  final Future<MediaItemPage> Function(
    String query,
    MetaFilters filters,
    int page,
  )?
  onSearch;
  final ZKind? filterKind;
  final MetaFilters initialFilters;

  /// Deadline for [onSearch]/[onLoadMore] fetches (RB4 siklus 35):
  /// only some callers wrap their fetch in a timeout, so a hung
  /// source spun this grid forever with no Retry. The deadline
  /// lives here so every caller gets the honest failed state.
  /// Seam so tests prove the hang path. Future.timeout does not
  /// cancel the fetch underneath (no CancelToken in the chain);
  /// a late result is discarded by the generation check.
  final Duration actionTimeout;

  /// Custom Poster Source surface for this grid. See [CustomPosterSurface].
  final CustomPosterSurface surface;

  @override
  State<SeeAllScreen> createState() => _SeeAllScreenState();
}

class _SeeAllScreenState extends State<SeeAllScreen> {
  static const _lazyBatch = 24;

  late final List<MediaItem> _items = [
    ...widget.items.take(
      widget.lazyFixedList ? _lazyBatch : widget.items.length,
    ),
  ];
  int _lazyConsumed = 0;
  final ScrollController _controller = ScrollController();

  /// The last page already loaded — the initial [items] are page 1.
  int _page = 1;
  bool _loading = false;
  bool _end = false;

  /// True when the last next-page fetch failed: pagination is NOT
  /// over (the page did not advance), the footer says so honestly
  /// and offers Retry instead of silently ending the grid. Phone
  /// twin of the TV state (RB4 siklus 34, jarum review33 #1).
  /// Busy is [_loading]; the deadline lives in the caller wrapper
  /// (e.g. streaming 30 s), exactly like TV.
  bool _loadMoreFailed = false;

  /// True when the first search page failed: an honest error with
  /// Retry, never a fake "no results" (RB4 siklus 34).
  bool _queryFailed = false;

  /// The query/filters whose pages are on screen, captured when
  /// [_runQuery] starts (RB4 siklus 35). Load-more must page THIS
  /// query: reading the live text field mixed page 2 of an edited,
  /// unsubmitted query into page 1 of the submitted one.
  String _activeQuery = '';
  late MetaFilters _activeFilters;
  bool _showNextPage = false;

  /// Consecutive fetched pages that added nothing new
  /// (empty or all duplicates, hasMore still true). Sparse
  /// paging is legal (R63), so this never ends paging; it
  /// only caps the automatic short-grid chain (siklus44,
  /// jarum review38): a server that keeps answering
  /// empty/duplicate hasMore=true pages must not be
  /// fetched forever by a grid that cannot scroll. The
  /// manual next-page button and scroll paging continue.
  int _noFreshPages = 0;
  static const _maxAutoNoFreshPages = 3;
  bool _searching = false;
  final _latestQuery = LatestOnly();
  late MetaFilters _filters;
  final TextEditingController _queryController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _filters = widget.initialFilters;
    _activeFilters = widget.initialFilters;
    _lazyConsumed = _items.length;
    if (widget.onLoadMore != null ||
        widget.onSearch != null ||
        widget.lazyFixedList) {
      _controller.addListener(_onScroll);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _queryController.dispose();
    super.dispose();
  }

  void _onScroll() {
    // No auto-retry after a failure: scrolling must not hammer a
    // down source; the footer Retry is the explicit way back.
    if (_loading ||
        _end ||
        _loadMoreFailed ||
        _queryFailed ||
        !_controller.hasClients) {
      return;
    }
    final pos = _controller.position;
    if (pos.pixels >= pos.maxScrollExtent * 0.8) {
      _loadMore();
    }
  }

  /// Index-based trigger (RB4 siklus 38, jarum review37 — phone
  /// twin of the TV trigger, narrowed to the short grid): when
  /// a cell within the last two rows is BUILT and the grid
  /// cannot scroll at all, fetch the next page. A first page
  /// short enough to fit the viewport never fires [_onScroll],
  /// so page 2 was never requested in onLoadMore or
  /// search-only mode. The maxScrollExtent check at fire time
  /// is what keeps this from becoming a prefetch: the build
  /// cache constructs the last rows of a normal scrollable
  /// grid too, and those grids keep paging by scroll exactly
  /// as before (proven by the 30-item tests). A grid still
  /// short after an append chains the next page until it can
  /// scroll, the catalogue ends, or a fetch fails — the
  /// failure guard re-checked at fire time stops any
  /// auto-retry hammering a down source. Scheduled post-frame
  /// so it never calls setState during build.
  /// lazyFixedList batches are local, so on a normal
  /// (scrollable) grid this stays scroll-only and the lazy
  /// reveal is intact; but a batch that fits a very large
  /// screen whole can never scroll (siklus44, jarum
  /// review38), so the same extent==0 guard reveals more
  /// batches until the grid can scroll or the list ends.
  /// The mounted re-check in the callback covers dispose /
  /// query change while it was queued; a tiny extent > 0
  /// needs no trigger because _onScroll's 0.8 threshold is
  /// reachable by that small scroll.
  void _maybeLoadFromIndex(int index) {
    if ((widget.onLoadMore == null &&
            widget.onSearch == null &&
            !widget.lazyFixedList) ||
        _loading ||
        _end ||
        _loadMoreFailed ||
        _queryFailed ||
        _noFreshPages >= _maxAutoNoFreshPages) {
      return;
    }
    if (index < _items.length - posterGridColumns(context) * 2) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _loading ||
          _end ||
          _loadMoreFailed ||
          _queryFailed ||
          _noFreshPages >= _maxAutoNoFreshPages) {
        return;
      }
      if (!_controller.hasClients || _controller.position.maxScrollExtent > 0) {
        return;
      }
      _loadMore();
    });
  }

  Future<void> _loadMore() async {
    final loader = widget.onLoadMore;
    if ((loader == null && widget.onSearch == null && !widget.lazyFixedList) ||
        _loading ||
        _end ||
        _queryFailed) {
      return;
    }
    final generation = _latestQuery.current;
    setState(() {
      _loading = true;
      _showNextPage = false;
      _loadMoreFailed = false;
    });
    List<MediaItem> next = const [];
    MediaItemPage? searchPage;
    var failed = false;
    try {
      if (widget.onSearch != null) {
        searchPage = await widget
            .onSearch!(_activeQuery, _activeFilters, _page + 1)
            .timeout(widget.actionTimeout);
        next = searchPage.items;
      } else if (loader != null) {
        next = await loader(_page + 1).timeout(widget.actionTimeout);
      } else if (widget.lazyFixedList) {
        // Raw offset, not _items.length: a batch that dedupes away
        // must still be consumed, or the next scroll re-reads it and
        // a fully duplicate batch ends the list before later uniques.
        // Keep consuming batches until one adds something (or the
        // fixed list is exhausted, which is the real end).
        next = widget.items.skip(_lazyConsumed).take(_lazyBatch).toList();
        _lazyConsumed += next.length;
        while (appendDeduped(_items, next, (m) => m.identityKey).isEmpty &&
            _lazyConsumed < widget.items.length) {
          final batch = widget.items
              .skip(_lazyConsumed)
              .take(_lazyBatch)
              .toList();
          _lazyConsumed += batch.length;
          next = [...next, ...batch];
        }
      }
    } catch (_) {
      // A failed page is not the end of the catalogue: keep _end
      // false and _page unadvanced so Retry refetches this page.
      failed = true;
    }
    if (!mounted || !_latestQuery.isCurrent(generation)) return;
    if (failed) {
      setState(() {
        _loading = false;
        _loadMoreFailed = true;
        _showNextPage = false;
      });
      return;
    }
    // Canonical identity (MediaItem.identityKey); the initial page
    // itself is shown as delivered, only later pages dedupe.
    final fresh = appendDeduped(_items, next, (m) => m.identityKey);
    _noFreshPages = fresh.isEmpty ? _noFreshPages + 1 : 0;
    setState(() {
      _loading = false;
      if (searchPage != null) {
        _page += 1;
        _items.addAll(fresh);
        _end = !searchPage.hasMore;
        _showNextPage = searchPage.hasMore;
      } else if (fresh.isEmpty) {
        // Nothing new (empty page or all duplicates) → we've hit the end.
        _end = true;
      } else {
        _items.addAll(fresh);
        _page += 1;
      }
    });
  }

  Future<void> _runQuery(String query) async {
    final search = widget.onSearch;
    if (search == null) return;
    final generation = _latestQuery.next();
    _activeQuery = query.trim();
    _activeFilters = _filters;
    setState(() {
      _items.clear();
      _page = 1;
      _noFreshPages = 0;
      _end = false;
      _loadMoreFailed = false;
      _queryFailed = false;
      _loading = true;
      _showNextPage = false;
    });
    var first = const MediaItemPage(items: <MediaItem>[], hasMore: false);
    var failed = false;
    try {
      first = await search(
        query.trim(),
        _filters,
        1,
      ).timeout(widget.actionTimeout);
    } catch (_) {
      // A failed first page is not "no results": say so and offer
      // Retry instead of an empty grid that looks like an answer.
      failed = true;
    }
    if (!mounted || !_latestQuery.isCurrent(generation)) return;
    final fresh = dedupeBy(first.items, (m) => m.identityKey);
    setState(() {
      _items.addAll(fresh);
      _loading = false;
      _queryFailed = failed;
      _end = !failed && !first.hasMore;
      _showNextPage = !failed && first.hasMore;
    });
  }

  Future<void> _openFilters() async {
    final kind = widget.filterKind;
    if (kind == null) return;
    final picked = await showMetaFilterSheet(
      context,
      kind,
      _filters,
      showStatus: false,
    );
    if (!mounted || picked == null) return;
    setState(() => _filters = picked);
    await _runQuery(_queryController.text);
  }

  void _toggleSearch() {
    if (!_searching) {
      setState(() => _searching = true);
      return;
    }
    final hadQuery = _queryController.text.trim().isNotEmpty;
    _queryController.clear();
    FocusScope.of(context).unfocus();
    setState(() => _searching = false);
    if (hadQuery) _runQuery('');
  }

  @override
  Widget build(BuildContext context) {
    if (sl<AppMode>().isTv) {
      return SeeAllScreenTv(
        title: widget.title,
        items: widget.items,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        tagsFor: widget.tagsFor,
        onLoadMore: widget.onLoadMore,
        onSearch: widget.onSearch,
        actionTimeout: widget.actionTimeout,
        filterKind: widget.filterKind,
        initialFilters: widget.initialFilters,
        surface: widget.surface,
      );
    }
    final cellW = posterGridCellWidth(context);
    final aspects = [
      for (final item in _items)
        stremioPosterAspect(
          item,
          landscape: posterLayout(context) == PosterCardLayout.wide,
        ),
    ];
    final heights = [
      for (var i = 0; i < aspects.length; i++)
        aspects[i] == null
            ? cellW / posterGridAspect(context)
            : posterCellHeight(
                cellW,
                artAspectRatio: aspects[i],
                textScaler: MediaQuery.textScalerOf(context),
                titleInside: posterTitleInside(
                  context,
                  wide: aspects[i]! > 1,
                  item: _items[i],
                ),
              ),
    ];
    final gridHeight = heights.fold<double>(0, (a, b) => a > b ? a : b);

    final paginating =
        widget.onLoadMore != null ||
        widget.onSearch != null ||
        widget.lazyFixedList;
    // A trailing spinner cell spanning the full row while a page is loading.
    final showSpinner = paginating && _loading;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        title: _searching
            ? TextField(
                key: const ValueKey('see-all-search-field'),
                controller: _queryController,
                autofocus: true,
                textInputAction: TextInputAction.search,
                style: AppText.body.copyWith(color: AppColors.textPrimary),
                decoration: InputDecoration(
                  hintText: context.l10n.search2,
                  border: InputBorder.none,
                  isDense: true,
                ),
                onSubmitted: _runQuery,
              )
            : Text(widget.title, style: AppText.headline),
        actions: widget.onSearch == null
            ? null
            : [
                IconButton(
                  key: const ValueKey('see-all-search'),
                  tooltip: context.l10n.search2,
                  onPressed: _toggleSearch,
                  icon: Icon(
                    _searching ? Icons.close_rounded : Icons.search_rounded,
                  ),
                ),
                IconButton(
                  key: const ValueKey('see-all-filter'),
                  tooltip: context.l10n.filters,
                  onPressed: _openFilters,
                  icon: Icon(
                    Icons.filter_list_rounded,
                    color: _filters.isEmpty ? null : AppColors.accent,
                  ),
                ),
              ],
      ),
      body: widget.onSearch != null && _items.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_loading)
                    const CircularProgressIndicator()
                  else if (_queryFailed) ...[
                    Text(context.l10n.failedToLoad),
                    const SizedBox(height: 12),
                    TextButton.icon(
                      key: const ValueKey('see-all-query-retry'),
                      onPressed: () => _runQuery(_queryController.text),
                      icon: const Icon(Icons.refresh_rounded),
                      label: Text(context.l10n.retry),
                    ),
                  ] else if (_loadMoreFailed) ...[
                    Text(context.l10n.failedToLoad),
                    const SizedBox(height: 12),
                    TextButton.icon(
                      key: const ValueKey('see-all-load-more-retry'),
                      onPressed: _loadMore,
                      icon: const Icon(Icons.refresh_rounded),
                      label: Text(context.l10n.retry),
                    ),
                  ] else
                    Text(context.l10n.noResults),
                  if (_showNextPage &&
                      !_loading &&
                      !_queryFailed &&
                      !_loadMoreFailed) ...[
                    const SizedBox(height: 12),
                    TextButton.icon(
                      key: const ValueKey('see-all-next-page'),
                      onPressed: _loadMore,
                      icon: const Icon(Icons.arrow_forward_rounded),
                      label: Text(context.l10n.next),
                    ),
                  ],
                ],
              ),
            )
          : GridView.builder(
              scrollCacheExtent: ScrollCacheExtent.pixels(800),
              controller: paginating ? _controller : null,
              padding: const EdgeInsets.all(16),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: posterGridColumns(context),
                childAspectRatio: gridHeight > 0
                    ? cellW / gridHeight
                    : posterGridAspect(context),
                crossAxisSpacing: 12,
                mainAxisSpacing: 16,
              ),
              itemCount: _items.length,
              itemBuilder: (context, i) {
                _maybeLoadFromIndex(i);
                final item = _items[i];
                return RevealItem(
                  index: i,
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: SizedBox(
                      height: heights[i],
                      child: PosterCard(
                        title: item.title,
                        logoItem: item,
                        surface: widget.surface,
                        imageUrl: item.cover,
                        wideImageUrl: item.banner,
                        genres: item.genres,
                        isAdult: item.isAdult,
                        headers: item.coverHeaders,
                        tags: widget.tagsFor?.call(item) ?? const [],
                        qualityBadge: item.quality,
                        scoreBadge: item.score,
                        dubBadge: item.dubBadge,
                        cellWidth: cellW,
                        wideOverride: aspects[i] == null
                            ? null
                            : aspects[i]! > 1,
                        onTap: () => widget.onTap(item),
                        onLongPress: widget.onLongPress == null
                            ? null
                            : () => widget.onLongPress!(item),
                      ),
                    ),
                  ),
                );
              },
            ),
      // Bottom loading indicator while the next page is in flight. Only rendered
      // in the paginating configuration, so non-paginating callers are unchanged.
      bottomNavigationBar: showSpinner && _items.isNotEmpty
          ? const SizedBox(
              height: 48,
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          : (_queryFailed || _loadMoreFailed) &&
                !_loading &&
                (_items.isNotEmpty || widget.onSearch == null)
          ? SizedBox(
              height: 56,
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      context.l10n.failedToLoad,
                      style: AppText.body.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 16),
                    TextButton.icon(
                      key: ValueKey(
                        _queryFailed
                            ? 'see-all-query-retry'
                            : 'see-all-load-more-retry',
                      ),
                      onPressed: _queryFailed
                          ? () => _runQuery(_queryController.text)
                          : _loadMore,
                      icon: const Icon(Icons.refresh_rounded),
                      label: Text(context.l10n.retry),
                    ),
                  ],
                ),
              ),
            )
          : _showNextPage && _items.isNotEmpty && !_loadMoreFailed
          ? SizedBox(
              height: 56,
              child: Center(
                child: TextButton.icon(
                  key: const ValueKey('see-all-next-page'),
                  onPressed: _loadMore,
                  icon: const Icon(Icons.arrow_forward_rounded),
                  label: Text(context.l10n.next),
                ),
              ),
            )
          : null,
    );
  }
}
