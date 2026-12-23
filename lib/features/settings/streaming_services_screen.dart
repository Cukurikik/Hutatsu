import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/metadata/streaming_providers.dart';
import '../../core/metadata/streaming_service.dart';
import '../../core/models/home_section.dart';
import '../../core/models/media_item.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/streaming_prefs.dart';
import '../../core/zmode/metadata_repository.dart';
import '../../core/zmode/tmdb_catalogue.dart';
import '../../core/zmode/zmode_ids.dart';
import '../../l10n/l10n.dart';
import '../home/streaming_service_card.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Browse films and series by the service that carries them where you are.
///
/// Logos come from TMDB's own `logo_path`, served from its image CDN like any
/// poster — no brand artwork lives in this repo.
///
/// This screen browses a CATALOGUE. It does not play anything: a title opens
/// Detail and resolves through the user's own sources exactly like every other
/// title in the app. The note under the header says so, because a grid of
/// service logos invites the opposite assumption.
class StreamingServicesScreen extends StatefulWidget {
  const StreamingServicesScreen({
    super.key,
    this.actionTimeout = const Duration(seconds: 30),
    this.listOverride,
    this.browseOverride,
    this.loadMoreOverride,
  });

  /// Deadline for the service list load and the first browse page,
  /// mirroring the TV twin (RB4 siklus 33, jarum review32 #3): a
  /// hung metadata fetch must not spin forever or swallow the tap,
  /// and a failed browse must not open an empty see-all as if it
  /// had succeeded. Seam for tests.
  final Duration actionTimeout;

  /// Test seams: replace the list / first-page browse fetches so
  /// hang/throw paths are provable. Null runs the real fetch.
  final Future<List<StreamingService>> Function()? listOverride;
  final Future<List<MediaItem>> Function()? browseOverride;

  /// Test seam: replaces the see-all next-page fetch so the
  /// load-more deadline is provable. Null runs the real fetch.
  final Future<List<MediaItem>> Function(int page)? loadMoreOverride;

  @override
  State<StreamingServicesScreen> createState() =>
      _StreamingServicesScreenState();
}

class _StreamingServicesScreenState extends State<StreamingServicesScreen> {
  late Future<List<StreamingService>> _future;

  /// True while a tile open is in flight: repeat taps are ignored
  /// instead of double-pushing the see-all page.
  bool _openBusy = false;

  /// True while a see-all detail route is open: repeat taps on a
  /// see-all tile are ignored instead of pushing the detail twice.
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

  void _showOpenError() {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(content: Text(context.l10n.somethingWentWrong)),
      );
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
      _showOpenError();
      return;
    }
    if (!mounted) {
      _openBusy = false;
      return;
    }
    // Busy is held across the push (RB4 siklus 35): releasing it
    // before the route opened let a repeat tap race the push, and
    // a throwing push was unhandled. Mirrors _openDetailFromSeeAll.
    try {
      await Navigator.of(context).pushSeeAll<void>(SeeAllRouteArgs(
        title: s.name,
        items: first,
        onTap: _openDetailFromSeeAll,
        // Deadline on every next page too: a hung browseMore must not
        // spin the see-all footer forever.
        onLoadMore: (page) =>
            (widget.loadMoreOverride?.call(page) ??
                    sl<MetadataRepository>().browseMore(more, page))
                .timeout(widget.actionTimeout),
      ));
    } catch (_) {
      _showOpenError();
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
      _showOpenError();
    } finally {
      _detailBusy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        title: Text(l10n.streamingServices, style: AppText.headline),
      ),
      body: FutureBuilder<List<StreamingService>>(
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
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  l10n.streamingServicesEmpty,
                  textAlign: TextAlign.center,
                  style: AppText.body.copyWith(color: AppColors.textSecondary),
                ),
              ),
            );
          }
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Text(
                    l10n.streamingServicesMetadataNote,
                    style: AppText.caption.copyWith(
                      color: AppColors.textTertiary,
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                sliver: SliverGrid(
                  // Same proportions as the Home rail's cards, and the same
                  // widget — the two must not drift into different designs for
                  // the same thing.
                  gridDelegate:
                      const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 150,
                        // The card's own ratio plus room for the caption.
                        childAspectRatio: 128 / 92,
                        mainAxisSpacing: 14,
                        crossAxisSpacing: 12,
                      ),
                  delegate: SliverChildBuilderDelegate(
                    (context, i) => _tile(services[i]),
                    childCount: services.length,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _tile(StreamingService s) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: StreamingServiceCard(
            key: ValueKey('service-${s.id}'),
            service: s,
            width: double.infinity,
            height: double.infinity,
            onTap: () => _open(s),
          ),
        ),
        const SizedBox(height: 6),
        // Named here but not in the Home rail: the rail shows the majors,
        // which are recognisable from the mark alone, while this is the whole
        // list and most of it is not.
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
