import 'dart:async';
import 'package:flutter/material.dart';
import 'stremio_discover_sheet.dart';
import '../../core/async/latest_only.dart';
import 'package:hutatsu/core/collections/dedupe.dart';
import '../../core/models/media_item.dart';
import '../../core/stremio/stremio_provider.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/poster_card.dart';
import '../../core/ui/states.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class StremioDiscoverGrid extends StatefulWidget {
  const StremioDiscoverGrid({
    super.key,
    required this.selection,
    required this.provider,
    required this.itemBuilder,
  });

  final StremioDiscoverSelection selection;
  final StremioProvider provider;
  final Widget Function(MediaItem item) itemBuilder;

  @override
  State<StremioDiscoverGrid> createState() => StremioDiscoverGridState();
}

class StremioDiscoverGridState extends State<StremioDiscoverGrid> {
  final List<MediaItem> _items = [];
  var _page = 0;
  var _loading = false;
  var _hasMore = true;
  var _failed = false;
  final _latestDiscover = LatestOnly();

  @override
  void initState() {
    super.initState();
    widget.provider.manager.addListener(_addonChanged);
    unawaited(_load());
  }

  @override
  void dispose() {
    widget.provider.manager.removeListener(_addonChanged);
    super.dispose();
  }

  void _addonChanged() {
    final current = widget.provider.manager.byId(widget.selection.addon.id);
    if (current != null &&
        current.enabled &&
        current.revision == widget.selection.addon.revision) {
      return;
    }
    _latestDiscover.invalidate();
    setState(() {
      _items.clear();
      _page = 0;
      _loading = false;
      _hasMore = true;
      _failed = true;
    });
  }

  Future<void> _load() async {
    if (_loading || !_hasMore) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    final selection = widget.selection;
    final generation = _latestDiscover.next();
    try {
      final page = await widget.provider
          .browseCatalog(
            installationId: InstallationId(selection.addon.id),
            type: selection.catalog.type,
            catalogId: CatalogId(selection.catalog.id),
            genre: selection.genre,
            page: _page + 1,
          )
          .timeout(const Duration(seconds: 15));
      if (!mounted || !_latestDiscover.isCurrent(generation)) return;
      final fresh = appendDeduped(_items, page, (item) => item.identityKey);
      setState(() {
        _items.addAll(fresh);
        _page++;
        _hasMore = selection.catalog.isPaged && fresh.isNotEmpty;
      });
    } catch (_) {
      if (mounted && _latestDiscover.isCurrent(generation)) setState(() => _failed = true);
    } finally {
      if (mounted && _latestDiscover.isCurrent(generation)) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _items.isEmpty) {
      return const Padding(padding: EdgeInsets.all(20), child: SkeletonGrid());
    }
    if (_failed && _items.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Could not load this catalogue', style: AppText.body),
            TextButton(onPressed: _load, child: const Text('Retry')),
          ],
        ),
      );
    }
    if (_items.isEmpty) {
      return Center(child: Text('No titles found', style: AppText.body));
    }
    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: (event) {
            if (!_failed &&
                _hasMore &&
                !_loading &&
                event.metrics.axis == Axis.vertical &&
                event.metrics.extentAfter < 600) {
              unawaited(_load());
            }
            return false;
          },
          child: GridView.builder(
            padding: EdgeInsets.fromLTRB(
              16,
              6,
              16,
              MediaQuery.paddingOf(context).bottom + 36,
            ),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: posterGridColumns(context),
              childAspectRatio: posterGridAspect(context),
              crossAxisSpacing: 12,
              mainAxisSpacing: 16,
            ),
            itemCount: _items.length,
            itemBuilder: (context, index) => widget.itemBuilder(_items[index]),
          ),
        ),
        if (_loading || _failed)
          Positioned(
            bottom: 8,
            left: 0,
            right: 0,
            child: Center(
              child: _failed
                  ? TextButton(
                      onPressed: _load,
                      child: const Text('Retry loading more'),
                    )
                  : const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
            ),
          ),
      ],
    );
  }
}
