import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../core/models/media_item.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/poster_source/custom_poster_prefs.dart';
import '../../core/search/algolia_catalog_search.dart';
import '../../core/search/local_catalog_fallback.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/poster_card.dart';
import '../../core/ui/reveal_item.dart';
import '../../core/ui/row_skeleton.dart';
import '../../l10n/l10n.dart';
import 'search_source_section.dart';

/// BE8 UI consumption: the global-catalog group at the top of the
/// all-sources search results.
///
/// The seam ([AlgoliaCatalogSearch]) is unconfigured in the default
/// build — no index and no search-only key have been provisioned by
/// the owner yet — so this section renders nothing and makes no
/// network call until a build carries the dart-defines. The same
/// honest nothing is rendered when the seam reports gated
/// (incognito, identity not loaded), an empty query, or an
/// empty result set: the per-source results below stay the whole
/// screen, exactly as before this section existed.
///
/// A configured-but-failed lookup is the one failure shown, with a
/// retry, because silently dropping a group the build was provisioned
/// for would read as "no such title" instead of "catalog down".
class AlgoliaCatalogSection extends StatefulWidget {
  const AlgoliaCatalogSection({
    super.key,
    required this.query,
    required this.tagsFor,
    required this.openDetail,
    required this.showInfo,
    this.search,
    this.fallbackItems = const [],
  });

  final String query;
  final List<String> Function(MediaItem item) tagsFor;
  final void Function(MediaItem item) openDetail;
  final void Function(MediaItem item) showInfo;

  /// Resolved by the host from DI; null (or unconfigured) renders
  /// nothing. Injectable so tests never touch the service locator.
  final AlgoliaCatalogSearch? search;

  /// MB2: judul di perangkat (riwayat/perpustakaan) untuk fallback
  /// lokal saat Algolia belum terkonfigurasi, tergerbang, gagal,
  /// atau kosong. Nol jaringan; UI melabelinya jujur.
  final List<MediaItem> fallbackItems;

  @override
  State<AlgoliaCatalogSection> createState() => _AlgoliaCatalogSectionState();
}

enum _Phase { hidden, loading, ready, readyLocal, failed }

class _AlgoliaCatalogSectionState extends State<AlgoliaCatalogSection> {
  _Phase _phase = _Phase.hidden;
  List<MediaItem> _items = const [];
  CancelToken? _cancelToken;
  int _generation = 0;

  AlgoliaCatalogSearch? get _search => widget.search;

  @override
  void initState() {
    super.initState();
    _run(initial: true);
  }

  @override
  void didUpdateWidget(AlgoliaCatalogSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query != widget.query) _run();
  }

  @override
  void dispose() {
    _generation++;
    _cancelToken?.cancel();
    super.dispose();
  }

  void _run({bool initial = false}) {
    final search = _search;
    // Unconfigured (the default build) or not registered (tests that
    // pump the search screen without full DI): render nothing, call
    // nothing. A too-short query is the seam's emptyQuery anyway, but
    // skipping here also avoids flashing the loading skeleton.
    if (search == null ||
        !search.isConfigured ||
        widget.query.trim().length < 2) {
      _cancelToken?.cancel();
      _generation++;
      final local = widget.query.trim().length < 2
          ? const <MediaItem>[]
          : localCatalogFallback(widget.query, widget.fallbackItems);
      if (local.isNotEmpty ||
          _phase != _Phase.hidden ||
          _items.isNotEmpty) {
        void apply() {
          _phase = local.isEmpty ? _Phase.hidden : _Phase.readyLocal;
          _items = local;
        }

        if (initial) {
          apply();
        } else {
          setState(apply);
        }
      }
      return;
    }
    final generation = ++_generation;
    _cancelToken?.cancel();
    final token = CancelToken();
    _cancelToken = token;
    void applyLoading() {
      _phase = _Phase.loading;
      _items = const [];
    }

    if (initial) {
      applyLoading();
    } else {
      setState(applyLoading);
    }
    search.search(widget.query, limit: 20, cancelToken: token).then((result) {
      // A newer query (or disposal) superseded this lookup; its
      // results belong to a query no longer on screen.
      if (!mounted || generation != _generation) return;
      setState(() {
        switch (result.status) {
          case AlgoliaSearchStatus.ok:
            if (result.items.isNotEmpty) {
              _items = result.items;
              _phase = _Phase.ready;
            } else {
              _applyLocalFallback();
            }
          case AlgoliaSearchStatus.failed:
            final local =
                localCatalogFallback(widget.query, widget.fallbackItems);
            if (local.isNotEmpty) {
              _items = local;
              _phase = _Phase.readyLocal;
            } else {
              _items = const [];
              _phase = _Phase.failed;
            }
          case AlgoliaSearchStatus.notConfigured:
          case AlgoliaSearchStatus.gated:
            _applyLocalFallback();
          case AlgoliaSearchStatus.emptyQuery:
            _items = const [];
            _phase = _Phase.hidden;
        }
      });
    });
  }

  void _applyLocalFallback() {
    final local = localCatalogFallback(widget.query, widget.fallbackItems);
    _items = local;
    _phase = local.isEmpty ? _Phase.hidden : _Phase.readyLocal;
  }

  @override
  Widget build(BuildContext context) {
    final body = _body(context);
    if (_phase == _Phase.hidden) return body;
    // The divider below the group, so hosts can drop this section
    // above their own results without knowing whether it rendered.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [body, const SearchSectionGap()],
    );
  }

  Widget _body(BuildContext context) {
    switch (_phase) {
      case _Phase.hidden:
        return const SizedBox.shrink();
      case _Phase.loading:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            SearchSectionHeader(
              name: context.l10n.globalCatalog,
              count: 0,
              pending: true,
            ),
            const RowSkeleton(),
          ],
        );
      case _Phase.failed:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            SearchSectionHeader(
              name: context.l10n.globalCatalog,
              count: 0,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      context.l10n.globalCatalogUnavailable,
                      style: AppText.caption,
                    ),
                  ),
                  TextButton(
                    onPressed: () => _run(),
                    child: Text(
                      context.l10n.retry,
                      style: AppText.body.copyWith(color: AppColors.accent),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      case _Phase.ready:
      case _Phase.readyLocal:
        final wide = posterLayout(context) == PosterCardLayout.wide;
        final itemW = wide ? 184.0 : 124.0;
        final itemH = wide ? 146.0 : 210.0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            SearchSectionHeader(
              name: _phase == _Phase.readyLocal
                  ? context.l10n.onThisDevice
                  : context.l10n.globalCatalog,
              count: _items.length,
            ),
            SizedBox(
              height: itemH,
              child: ListView.builder(
                scrollCacheExtent: ScrollCacheExtent.pixels(
                  MediaQuery.accessibleNavigationOf(context)
                      ? double.infinity
                      : 600,
                ),
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: _items.length,
                itemBuilder: (context, i) {
                  final item = _items[i];
                  return Padding(
                    padding: const EdgeInsetsDirectional.only(end: 12),
                    child: SizedBox(
                      width: itemW,
                      child: RepaintBoundary(
                        child: RevealItem(
                          index: i,
                          child: PosterCard(
                            title: item.title,
                            logoItem: item,
                            surface: CustomPosterSurface.search,
                            imageUrl: item.cover,
                            genres: item.genres,
                            isAdult: item.isAdult,
                            tags: widget.tagsFor(item),
                            scoreBadge: item.score,
                            cellWidth: itemW,
                            onTap: () => widget.openDetail(item),
                            onLongPress: () => widget.showInfo(item),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
    }
  }
}
