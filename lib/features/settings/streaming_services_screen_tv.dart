import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/metadata/streaming_providers.dart';
import '../../core/metadata/streaming_service.dart';
import '../../core/models/home_section.dart';
import '../../core/models/media_item.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_focusable.dart';
import '../../core/ui/streaming_prefs.dart';
import '../../core/zmode/metadata_repository.dart';
import '../../core/zmode/tmdb_catalogue.dart';
import '../../core/zmode/zmode_ids.dart';
import '../../l10n/l10n.dart';
import '../home/streaming_service_card.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// TV twin of the phone streaming-services grid.
///
/// Same rules: TMDB's own logos, browsing only. Only the interaction
/// model differs — every tile is a [TvFocusable] so the D-pad walks
/// the grid and OK opens the service. There is no pin action on
/// either screen (no pin storage exists); an earlier version of
/// this doc promised a held-OK pin that was never wired
/// (RB4 siklus 32, jarum review31 #3).
class StreamingServicesScreenTv extends StatefulWidget {
  const StreamingServicesScreenTv({
    super.key,
    this.actionTimeout = const Duration(seconds: 30),
    this.listOverride,
    this.browseOverride,
    this.loadMoreOverride,
  });

  /// Deadline for the service list load and the first browse page.
  /// A hung metadata fetch must not spin forever or swallow the OK
  /// press, and a failed browse must not open an empty see-all as
  /// if it had succeeded (RB4 siklus 30). Seam for tests.
  final Duration actionTimeout;

  /// Test seams: replace the list / first-page browse fetches so
  /// hang/throw paths are provable. Null runs the real fetch.
  final Future<List<StreamingService>> Function()? listOverride;
  final Future<List<MediaItem>> Function()? browseOverride;

  /// Test seam: replaces the see-all next-page fetch so the
  /// load-more deadline is provable. Null runs the real fetch.
  final Future<List<MediaItem>> Function(int page)? loadMoreOverride;

  @override
  State<StreamingServicesScreenTv> createState() =>
      _StreamingServicesScreenTvState();
}

class _StreamingServicesScreenTvState extends State<StreamingServicesScreenTv> {
  /// Six across matches the see-all grid on a 1080p panel.
  static const int _columns = 6;

  late Future<List<StreamingService>> _future;

  /// True while a tile open is in flight: repeat OK presses are
  /// ignored instead of double-pushing the see-all page.
  bool _openBusy = false;

  /// True while a see-all detail route is open: repeat OK presses
  /// on a see-all tile are ignored instead of pushing the detail
  /// twice (RB4 siklus 32, jarum review31 #2).
  bool _detailBusy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future =
        (widget.listOverride?.call() ??
                sl<StreamingProvidersService>().list(StreamingPrefs.region))
            .timeout(widget.actionTimeout);
  }

  void _retry() {
    setState(_load);
  }

  Future<void> _open(StreamingService s) async {
    if (_openBusy) return;
    _openBusy = true;
    final more = BrowseMore(
      sourceId: ZmodeIds.sourceId,
      kind: 'zm_video',
      categoryId: CategoryId(TmdbCatalogue.wpRowId(ProviderId(s.id))),
    );
    List<MediaItem> first;
    // Deadline boundary (RB4 siklus 34, jarum review33 #4):
    // Future.timeout does NOT cancel the fetch underneath — the
    // browseMore chain (MetadataRepository -> provider) takes no
    // CancelToken, so true cancellation would need threading one
    // through core, outside this screen. What timeout DOES
    // guarantee, and the tests pin: a late completion/error after
    // the deadline is discarded (no double push, no unhandled
    // error), so a retry may run concurrently with the stale
    // fetch at the cost of bandwidth only. See-all dedupe +
    // page-not-advanced keep a concurrent retry from duplicating
    // items or skipping a page.
    try {
      first = await (widget.browseOverride?.call() ??
              sl<MetadataRepository>().browseMore(more, 1))
          .timeout(widget.actionTimeout);
    } catch (_) {
      _openBusy = false;
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(content: Text(context.l10n.somethingWentWrong)),
        );
      return;
    }
    if (!mounted) {
      _openBusy = false;
      return;
    }
    // Busy is held across the push (RB4 siklus 35, phone twin):
    // releasing it before the route opened let a repeat tap race
    // the push, and a throwing push was unhandled.
    try {
      await Navigator.of(context).pushSeeAllTv<void>(SeeAllTvRouteArgs(
        title: s.name,
        items: first,
        onTap: _openDetailFromSeeAll,
        // Deadline on every next page too: a hung browseMore must not
        // spin the see-all footer forever. The see-all screen catches
        // the timeout and shows its Retry footer without ending
        // pagination (RB4 siklus 32+33).
        onLoadMore: (page) =>
            (widget.loadMoreOverride?.call(page) ??
                    sl<MetadataRepository>().browseMore(more, page))
                .timeout(widget.actionTimeout),
      ));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(content: Text(context.l10n.somethingWentWrong)),
          );
      }
    } finally {
      _openBusy = false;
    }
  }

  Future<void> _openDetailFromSeeAll(MediaItem m) async {
    if (_detailBusy) return;
    _detailBusy = true;
    try {
      await Navigator.of(context)
          .pushDetail<void>(DetailRouteArgs(item: m));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(content: Text(context.l10n.somethingWentWrong)),
        );
    } finally {
      _detailBusy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: FutureBuilder<List<StreamingService>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.failedToLoad,
                      style: AppText.body.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      autofocus: true,
                      onPressed: _retry,
                      child: Text(l10n.retry),
                    ),
                  ],
                ),
              );
            }
            final services = snap.data ?? const <StreamingService>[];
            if (services.isEmpty) {
              return Center(
                child: Text(
                  l10n.streamingServicesEmpty,
                  style: AppText.body.copyWith(color: AppColors.textSecondary),
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(48, 24, 48, 4),
                  child: Text(l10n.streamingServices, style: AppText.headline),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(48, 0, 48, 16),
                  child: Text(
                    l10n.streamingServicesMetadataNote,
                    style: AppText.caption.copyWith(
                      color: AppColors.textTertiary,
                    ),
                  ),
                ),
                Expanded(
                  child: GridView.builder(
                    padding: const EdgeInsets.fromLTRB(48, 0, 48, 32),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: _columns,
                          // The card's own ratio plus room for the caption.
                          childAspectRatio: 128 / 92,
                          mainAxisSpacing: 16,
                          crossAxisSpacing: 16,
                        ),
                    itemCount: services.length,
                    itemBuilder: (context, i) => _tile(services[i], i == 0),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _tile(StreamingService s, bool autofocus) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: StreamingServiceCard(
            key: ValueKey('tv-service-${s.id}'),
            service: s,
            width: double.infinity,
            height: double.infinity,
            autofocus: autofocus,
            onTap: () => _open(s),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          s.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: AppText.caption.copyWith(color: AppColors.textSecondary),
        ),
      ],
    );
  }
}
