import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../core/async/latest_only.dart';
import 'package:hutatsu/core/collections/dedupe.dart';
import '../../core/models/media_item.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_back_button.dart';
import '../../core/tv/tv_dpad_region.dart';
import '../../core/tv/tv_focusable.dart';
import '../../core/ui/tv_poster_tile.dart';
import '../../core/ui/poster_card.dart';
import '../../core/poster_source/custom_poster_prefs.dart';
import '../../core/zmode/metadata_filters.dart';
import '../../core/zmode/zmode_ids.dart';
import '../../l10n/l10n.dart';
import '../search/meta_filter_sheet.dart';

/// TV variant of [SeeAllScreen]: a full-screen D-pad-navigable poster grid.
///
/// Constructor is byte-compatible with [SeeAllScreen] so the caller's
/// `if (isTv)` branch is a one-line forwarding return.
///
/// When [onLoadMore] is provided the grid paginates: as D-pad focus / scroll
/// approaches the last rows the next page is fetched and appended. When it's
/// null the grid is a fixed list over [items] — identical to the pre-pagination
/// behaviour, so search / JS / non-paginating callers are unchanged.
class SeeAllScreenTv extends StatefulWidget {
  const SeeAllScreenTv({
    super.key,
    required this.title,
    required this.items,
    required this.onTap,
    this.onLongPress,
    this.tagsFor,
    this.onLoadMore,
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

  /// Optional per-item poster badges (e.g. SUB/DUB/MOVIE). Mirrors
  /// [SeeAllScreen.tagsFor] so callers are unchanged.
  final List<String> Function(MediaItem)? tagsFor;

  /// Optional next-page fetcher for infinite scroll. `page` is 1-based and the
  /// initial [items] ARE page 1, so the first call requests page 2. Returning an
  /// empty list (or only already-seen items) ends pagination. Null → fixed list.
  final Future<List<MediaItem>> Function(int page)? onLoadMore;

  /// Query/filter fetcher, same empty-query contract as the
  /// phone twin (RB4 siklus 38, jarum review37): paging routes
  /// through here with the SUBMITTED query, '' before any
  /// search, and a short first page index-loads page 2 on
  /// open — so `onSearch('', filters, page)` for page > 1
  /// must browse the catalogue (production streaming does),
  /// never error or return empty. A future search-only caller
  /// whose empty-query semantics differ must not pass
  /// [onSearch] alone.
  final Future<MediaItemPage> Function(
    String query,
    MetaFilters filters,
    int page,
  )?
  onSearch;
  final ZKind? filterKind;
  final MetaFilters initialFilters;
  final CustomPosterSurface surface;

  /// Deadline for [onSearch]/[onLoadMore] fetches (RB4 siklus 35,
  /// phone twin): only some callers wrap their fetch in a timeout,
  /// so a hung source spun this grid forever with no Retry.
  /// Future.timeout does not cancel the fetch underneath (no
  /// CancelToken in the chain); a late result is discarded by the
  /// generation check. Seam so tests prove the hang path.
  final Duration actionTimeout;

  @override
  State<SeeAllScreenTv> createState() => _SeeAllScreenTvState();
}

class _SeeAllScreenTvState extends State<SeeAllScreenTv> {
  /// 6 columns keeps the cards near the home-rail ~140 dp scale on a 1080p TV
  /// (5 rendered them oversized).

  late final List<MediaItem> _items = [...widget.items];
  final ScrollController _controller = ScrollController();

  /// The last page already loaded — the initial [items] are page 1.
  int _page = 1;
  bool _loading = false;
  bool _end = false;

  /// True when the last next-page fetch failed: pagination is NOT
  /// over (the page did not advance), the footer says so honestly
  /// and offers Retry instead of silently ending the grid
  /// (RB4 siklus 33, jarum review32 #1).
  bool _loadMoreFailed = false;

  /// True when the first search page failed: an honest error with
  /// Retry, never a fake "no results" (RB4 siklus 34, jarum
  /// review33 #1).
  bool _queryFailed = false;

  /// The query/filters whose pages are on screen, captured when
  /// [_runQuery] starts (RB4 siklus 35, phone twin). Load-more
  /// must page THIS query, not the live text field.
  String _activeQuery = '';
  late MetaFilters _activeFilters;
  bool _showNextPage = false;

  /// Consecutive fetched pages that added nothing new
  /// (empty or all duplicates, hasMore still true). The TV
  /// index trigger has no extent guard -- D-pad prefetch is
  /// deliberate -- so without this cap a server answering
  /// empty/duplicate hasMore=true pages was fetched without
  /// bound while the last cells stayed built (siklus45,
  /// jarum review44; phone twin siklus44). Sparse paging
  /// stays legal: the manual next-page button and scroll
  /// paging continue, only the automatic chain stops.
  int _noFreshPages = 0;
  static const _maxAutoNoFreshPages = 3;
  bool _searching = false;
  final _latestQuery = LatestOnly();
  late MetaFilters _filters;
  final TextEditingController _queryController = TextEditingController();
  // RB4 siklus53 (jarum review52 #4): after a query
  // replaces the grid, focus must land somewhere a remote
  // can use -- first result, Retry on failure, the search
  // toggle on empty. Probed: submit left focus dead in
  // the scope and arrows never reached the result.
  final _firstResultFocus = FocusNode();
  final _searchToggleFocus = FocusNode();
  final _retryFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _filters = widget.initialFilters;
    _activeFilters = widget.initialFilters;
    if (widget.onLoadMore != null || widget.onSearch != null) {
      _controller.addListener(_onScroll);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _queryController.dispose();
    _firstResultFocus.dispose();
    _searchToggleFocus.dispose();
    _retryFocus.dispose();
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

  /// Index-based trigger: when a cell within the last two rows is BUILT (D-pad
  /// focus scrolled the grid enough to lazily build it), fetch the next page.
  /// Complements [_onScroll] for the case where the first page fits without
  /// scrolling. Scheduled post-frame so it never calls setState during build.
  void _maybeLoadFromIndex(int index) {
    // Search-only grids page through onSearch (RB4 siklus 37,
    // jarum mundur siklus36): _loadMore and _onScroll already
    // handle that mode, so requiring onLoadMore here left a
    // short first page that fits without scrolling stuck —
    // no scroll, no index trigger, page 2 never requested.
    if ((widget.onLoadMore == null && widget.onSearch == null) ||
        _loading ||
        _end ||
        _loadMoreFailed ||
        _queryFailed ||
        _noFreshPages >= _maxAutoNoFreshPages) {
      return;
    }
    if (index < _items.length - tvPosterGridColumns(context) * 2) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Re-check at fire time (RB4 siklus 34, jarum review33 #2):
      // a callback scheduled before an instant failure must not
      // auto-retry past the anti-hammer guard.
      if (!mounted ||
          _loading ||
          _end ||
          _loadMoreFailed ||
          _queryFailed ||
          _noFreshPages >= _maxAutoNoFreshPages) {
        return;
      }
      _loadMore();
    });
  }

  Future<void> _loadMore() async {
    final loader = widget.onLoadMore;
    if ((loader == null && widget.onSearch == null) ||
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
      } else {
        next = await loader!(_page + 1).timeout(widget.actionTimeout);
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
    _focusAfterQuery(failed: failed, generation: generation);
  }

  bool get _focusDead {
    final primary = FocusManager.instance.primaryFocus;
    return primary == null || primary is FocusScopeNode;
  }

  /// Move D-pad focus onto the query outcome, but only
  /// when focus is dead (scope/null) -- a user who
  /// already D-padded away, or reopened the search
  /// field, while the query loaded keeps their place.
  void _focusAfterQuery({required bool failed, required LatestOnlyToken generation}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_latestQuery.isCurrent(generation)) return;
      // RB4 siklus55 (jarum review54 #4a): the dead-focus
      // check comes FIRST. A query finishing while the
      // user already D-padded away (live focus) must not
      // drag the scroll to the top either -- anti-steal
      // covers scroll, not only focus.
      if (!_focusDead) return;
      // RB4 siklus54 (jarum review53 #4): a query submitted
      // from a deep scroll kept the deep offset -- the
      // first result tile was never built, so requesting
      // its focus did nothing and results opened mid-grid.
      // New results start at the top; jump first, then
      // focus on the next frame once tile zero exists.
      if (_items.isNotEmpty &&
          _controller.hasClients &&
          _controller.position.pixels != 0) {
        _controller.jumpTo(0);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_latestQuery.isCurrent(generation)) {
            return;
          }
          _focusQueryOutcome(failed: failed);
        });
        return;
      }
      _focusQueryOutcome(failed: failed);
    });
  }

  void _focusQueryOutcome({required bool failed}) {
    if (!_focusDead) return;
    if (_items.isNotEmpty) {
      _firstResultFocus.requestFocus();
    } else if (failed) {
      _retryFocus.requestFocus();
    } else {
      _searchToggleFocus.requestFocus();
    }
  }

  Future<void> _openFilters() async {
    final kind = widget.filterKind;
    if (kind == null) return;
    final picked = await showMetaFilterDialog(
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
    final paginating = widget.onLoadMore != null || widget.onSearch != null;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        automaticallyImplyLeading: false,
        toolbarHeight: 72,
        titleSpacing: 16,
        // Header and grid are sibling D-pad regions: leaving the
        // grid for back/search/filter and pressing back down
        // restores the poster that was focused (TvDpadRegion),
        // instead of landing on the geometrically nearest one.
        title: TvDpadRegion(
          memoryKey: 'see-all/header',
          child: Row(
            children: [
              const TvBackButton(),
              const SizedBox(width: 16),
              Expanded(
                child: _searching
                    ? TextField(
                        key: const ValueKey('tv-see-all-search-field'),
                        controller: _queryController,
                        autofocus: true,
                        textInputAction: TextInputAction.search,
                        style: AppText.headline.copyWith(
                          color: AppColors.textPrimary,
                        ),
                        decoration: InputDecoration(
                          hintText: context.l10n.search2,
                          hintStyle: AppText.headline.copyWith(
                            color: AppColors.textTertiary,
                          ),
                          border: InputBorder.none,
                          isDense: true,
                        ),
                        onSubmitted: _runQuery,
                      )
                    : Text(
                        widget.title,
                        style: AppText.headline,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
              ),
              if (widget.onSearch != null) ...[
                TvFocusable(
                  key: const ValueKey('tv-see-all-search'),
                  focusNode: _searchToggleFocus,
                  variant: TvFocusVariant.float,
                  semanticLabel: context.l10n.search2,
                  onTap: _toggleSearch,
                  builder: (focused) => Padding(
                    padding: const EdgeInsets.all(12),
                    child: Icon(
                      _searching ? Icons.close_rounded : Icons.search_rounded,
                      color: focused ? AppColors.accent : AppColors.textPrimary,
                    ),
                  ),
                ),
                TvFocusable(
                  key: const ValueKey('tv-see-all-filter'),
                  variant: TvFocusVariant.float,
                  semanticLabel: context.l10n.filters,
                  onTap: _openFilters,
                  builder: (focused) => Padding(
                    padding: const EdgeInsets.all(12),
                    child: Icon(
                      Icons.filter_list_rounded,
                      color: focused || _filters.isNotEmpty
                          ? AppColors.accent
                          : AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      body: Stack(
        children: [
          if (widget.onSearch != null && _items.isEmpty)
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_loading)
                    const CircularProgressIndicator()
                  else if (_queryFailed) ...[
                    Text(context.l10n.failedToLoad),
                    const SizedBox(height: 12),
                    TvFocusable(
                      key: const ValueKey('tv-see-all-query-retry'),
                      focusNode: _retryFocus,
                      semanticLabel: context.l10n.retry,
                      onTap: () => _runQuery(_queryController.text),
                      child: ExcludeFocus(
                        child: TextButton.icon(
                          onPressed: () => _runQuery(_queryController.text),
                          icon: const Icon(Icons.refresh_rounded),
                          label: Text(context.l10n.retry),
                        ),
                      ),
                    ),
                  ] else if (_loadMoreFailed) ...[
                    Text(context.l10n.failedToLoad),
                    const SizedBox(height: 12),
                    TvFocusable(
                      key: const ValueKey('tv-see-all-load-more-retry'),
                      semanticLabel: context.l10n.retry,
                      onTap: _loadMore,
                      child: ExcludeFocus(
                        child: TextButton.icon(
                          onPressed: _loadMore,
                          icon: const Icon(Icons.refresh_rounded),
                          label: Text(context.l10n.retry),
                        ),
                      ),
                    ),
                  ] else
                    Text(context.l10n.noResults),
                  if (_showNextPage &&
                      !_loading &&
                      !_queryFailed &&
                      !_loadMoreFailed) ...[
                    const SizedBox(height: 12),
                    TvFocusable(
                      key: const ValueKey('tv-see-all-next-page'),
                      semanticLabel: context.l10n.next,
                      onTap: _loadMore,
                      child: ExcludeFocus(
                        child: TextButton.icon(
                          onPressed: _loadMore,
                          icon: const Icon(Icons.arrow_forward_rounded),
                          label: Text(context.l10n.next),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          if (_items.isNotEmpty)
            TvDpadRegion(
              memoryKey: 'see-all/grid',
              child: GridView.builder(
                scrollCacheExtent: ScrollCacheExtent.pixels(800), controller: paginating ? _controller : null,
                padding: const EdgeInsets.fromLTRB(40, 8, 40, 40),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: tvPosterGridColumns(context),
                  // Match the grid geometry to the chosen title placement.
                  childAspectRatio: tvPosterGridAspect(context),
                  crossAxisSpacing: 18,
                  mainAxisSpacing: 22,
                ),
                itemCount: _items.length,
                itemBuilder: (context, i) {
                  if (paginating) _maybeLoadFromIndex(i);
                  final item = _items[i];
                  return TvPosterTile(
                    autofocus: i == 0,
                    focusNode: i == 0 ? _firstResultFocus : null,
                    title: item.title,
                    logoItem: item,
                    surface: widget.surface,
                    imageUrl: item.cover,
                    wideImageUrl: item.banner,
                    headers: item.coverHeaders,
                    genres: item.genres,
                    isAdult: item.isAdult,
                    scoreBadge: item.score,
                    qualityBadge: item.quality,
                    dubBadge: item.dubBadge,
                    tags: widget.tagsFor?.call(item) ?? const [],
                    onTap: () => widget.onTap(item),
                    onLongPress: widget.onLongPress == null
                        ? null
                        : () => widget.onLongPress!(item),
                  );
                },
              ),
            ),
          // Bottom loading indicator while the next page is in flight (only in
          // the paginating configuration, so non-paginating callers are unchanged).
          if (paginating && _loading && _items.isNotEmpty)
            const Positioned(
              bottom: 12,
              left: 0,
              right: 0,
              child: Center(
                child: SizedBox(
                  width: 26,
                  height: 26,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
          if (_loadMoreFailed && !_loading && _items.isNotEmpty)
            Positioned(
              bottom: 8,
              left: 0,
              right: 0,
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
                    TvFocusable(
                      key: const ValueKey('tv-see-all-load-more-retry'),
                      semanticLabel: context.l10n.retry,
                      onTap: _loadMore,
                      child: ExcludeFocus(
                        child: TextButton.icon(
                          onPressed: _loadMore,
                          icon: const Icon(Icons.refresh_rounded),
                          label: Text(context.l10n.retry),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (_showNextPage && _items.isNotEmpty && !_loadMoreFailed)
            Positioned(
              bottom: 8,
              left: 0,
              right: 0,
              child: Center(
                child: TvFocusable(
                  key: const ValueKey('tv-see-all-next-page'),
                  semanticLabel: context.l10n.next,
                  onTap: _loadMore,
                  child: ExcludeFocus(
                    child: TextButton.icon(
                      onPressed: _loadMore,
                      icon: const Icon(Icons.arrow_forward_rounded),
                      label: Text(context.l10n.next),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
