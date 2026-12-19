// Sheets and actions (search, My List, tracking, download) for the TV
// detail page.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/analytics/detail_funnel.dart';
import 'detail_batch_download_plan.dart';
import 'detail_download_actions.dart'
    show batchEpisodeSets, batchGateForDetail;
import 'detail_media_gallery.dart';
import '../../core/playback/my_list.dart';
import 'open_related.dart';
import '../downloads/episode_download_source_sheet.dart';
import '../downloads/metered_download_gate.dart';
import '../../core/di/injector.dart';
import '../../core/download/download_manager.dart';
import '../../core/models/episode.dart';
import '../../core/models/media_detail.dart';
import '../../core/models/media_extras.dart';
import '../../core/models/provider_info.dart';
import '../../core/playback/filler_service.dart';
import '../../core/ui/list_status_sheet.dart';
import '../../core/ui/tracker_sync_sheet.dart';
import '../../core/tracker/tracker_binding_store.dart';
import '../../core/tracker/tracker_hub.dart';
import '../../core/repository/catalogue_repository.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../player/tv_playback_launch.dart';
import 'cubit/detail_cubit.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import 'detail_sheets.dart';

import 'detail_screen_tv.dart';

extension DetailScreenTvActions on DetailScreenTvState {
  void ensureFiller(MalId? malId) {
    if (malId == fillerForMal) return;
    fillerForMal = malId;
    fillerEps = malId == null
        ? const {}
        : FillerService.instance.peekCache(malId) ?? const {};
    if (malId == null) return;
    FillerService.instance.fillerEpisodes(malId).then((s) {
      if (mounted && fillerForMal == malId && s.isNotEmpty) {
        setState(() => fillerEps = s);
      }
    });
  }

  Future<void> openEpisodeSearch() async {
    final ctrl = TextEditingController(text: epQuery);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(ctx.l10n.searchEpisodes),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: AppText.body,
          cursorColor: AppColors.accent,
          decoration: InputDecoration(
            hintText: ctx.l10n.titleOrEpisodeNumber,
            hintStyle: AppText.body.copyWith(color: AppColors.textSecondary),
          ),
          onSubmitted: (q) => Navigator.pop(ctx, q),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, ''),
            child: Text(ctx.l10n.clear),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            style: TextButton.styleFrom(foregroundColor: AppColors.accent),
            child: Text(ctx.l10n.search),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (result == null || !mounted) return; // dismissed — keep current query
    setState(() => epQuery = result.trim());
  }

  Future<void> openListSheet(MediaDetail detail) async {
    funnel(
      DetailFunnelAction.favorite,
      DetailFunnelOutcome.started,
      detail,
      DetailFunnelOrigin.hero,
    );
    var changed = false;
    try {
      await showListStatusSheet(
        context,
        item: itemWithDetailYear(widget.item, detail),
        malId: detail.malId ?? widget.item.malId,
        tmdbId: detail.tmdbId ?? widget.item.tmdbId,
        tmdbIsTv: detail.tmdbIsTv,
        imdbId: detail.imdbId ?? widget.item.imdbId,
        onChanged: () {
          changed = true;
          if (!mounted) return;
          setState(() {
            status = listStatus.statusOf(widget.item);
            inMyList = status != null || myList.contains(widget.item);
          });
        },
      );
    } catch (_) {
      funnel(
        DetailFunnelAction.favorite,
        DetailFunnelOutcome.failure,
        detail,
        DetailFunnelOrigin.hero,
      );
      rethrow;
    }
    funnel(
      DetailFunnelAction.favorite,
      changed ? DetailFunnelOutcome.success : DetailFunnelOutcome.cancelled,
      detail,
      DetailFunnelOrigin.hero,
    );
  }

  void maybeFetchTrackerProgress(MediaDetail detail) {
    if (trackerFetchStarted) return;
    trackerFetchStarted = true;
    // Detail refresh backfill (mirrors phone): fill-if-unknown only.
    unawaited(() async {
      try {
        await myList.fillReleaseYearIfUnknown(
          widget.item,
          detailReleaseYearFor(widget.item, detail),
          automatic: true,
        );
      } catch (_) {
        // Best-effort backfill; the page never pays for it.
      }
    }());
    final hub = sl<TrackerHub>();
    if (!hub.anyConnected) return;
    final isAnime = detail.type == ProviderType.anime;
    final pins = sl<TrackerBindingStore>().get(
      TrackerBindingStore.keyOf(widget.item.sourceId, ShowUrl(widget.item.url)),
    );
    hub
        .fetchEntry(
          malId: detail.malId ?? widget.item.malId,
          title: isAnime ? detail.title : null,
          tmdbId: detail.tmdbId ?? widget.item.tmdbId,
          tmdbIsTv: detail.tmdbIsTv,
          imdbId: detail.imdbId ?? widget.item.imdbId,
          pinnedIds: pins.isEmpty
              ? null
              : pins.map((k, v) => MapEntry(k, EntityId(v))),
        )
        .then((e) {
          if (!mounted) return;
          final p = e?.progress;
          setState(() {
            tracked = e?.onList ?? false;
            if (p != null && p > 0) trackerProgress = p;
          });
        });
  }

  /// Whether the Tracking action should show — same rule as the phone view: a
  /// tracker is connected AND it can track this title (anime always; movies/TV
  /// only via Simkl with a tmdb/imdb id).
  bool trackingAvailable(MediaDetail detail) {
    final hub = sl<TrackerHub>();
    if (!hub.anyConnected) return false;
    if (detail.type == ProviderType.anime) return true;
    final simklOn = hub.connected.any((t) => t.displayName == 'Simkl');
    final hasId =
        (detail.tmdbId ?? widget.item.tmdbId) != null ||
        ((detail.imdbId ?? widget.item.imdbId)?.isNotEmpty ?? false);
    return simklOn && hasId;
  }

  /// Open the tracker sync sheet (status / score / episode progress) on TV.
  Future<void> openTrackingSheet(MediaDetail detail) async {
    final applied = await showTrackerSyncSheet(
      context,
      title: detail.title,
      isAnime: detail.type == ProviderType.anime,
      malId: detail.malId ?? widget.item.malId,
      tmdbId: detail.tmdbId ?? widget.item.tmdbId,
      tmdbIsTv: detail.tmdbIsTv,
      imdbId: detail.imdbId ?? widget.item.imdbId,
      bindingKey: TrackerBindingStore.keyOf(
        widget.item.sourceId,
        ShowUrl(widget.item.url),
      ),
    );
    if (applied != null && mounted && applied > (trackerProgress ?? 0)) {
      setState(() => trackerProgress = applied);
    }
    // Re-read: the sheet may have added or removed tracking, and a removal
    // applies nothing for [applied] to report.
    if (!mounted) return;
    trackerFetchStarted = false;
    maybeFetchTrackerProgress(detail);
  }

  Future<void> openDownloadSheet({
    required MediaDetail detail,
    required String category,
    required Map<int, List<Episode>> episodesBySeason,
    required int initialSeason,
  }) async {
    final attempt = funnelAttempt(
      DetailFunnelAction.download,
      detail,
      DetailFunnelOrigin.hero,
    );
    final bool sourcesReady;
    try {
      sourcesReady = await ensureTvPlaybackSourcesOrPrompt(
        context,
        showUrl: ShowUrl(widget.item.url),
      );
    } catch (_) {
      attempt.settle(DetailFunnelOutcome.failure);
      rethrow;
    }
    if (!sourcesReady) {
      attempt.settle(DetailFunnelOutcome.cancelled);
      return;
    }
    if (!mounted) {
      attempt.settle(DetailFunnelOutcome.cancelled);
      return;
    }
    final total = episodesBySeason.values.fold<int>(0, (a, b) => a + b.length);
    if (total == 0) {
      attempt.settle(DetailFunnelOutcome.failure);
      snack(context.l10n.noEpisodesToDownload);
      return;
    }
    final gateBlock = total > 1 ? batchGateForDetail(detail) : null;
    if (gateBlock != null) {
      attempt.settle(DetailFunnelOutcome.cancelled);
      snack(
        gateBlock == BatchDownloadGateBlock.nsfwNotAllowed ||
                gateBlock == BatchDownloadGateBlock.identityUnloaded
            ? context.l10n.downloadBlockedAdult
            : context.l10n.downloadBlockedKids,
      );
      return;
    }
    if (total == 1) {
      try {
        await pickSourceAndDownload(
          episodesBySeason.values.first.first,
          detail,
          category,
          origin: DetailFunnelOrigin.hero,
          funnelAttempt: attempt,
        );
      } catch (_) {
        attempt.settle(DetailFunnelOutcome.failure);
        rethrow;
      }
      return;
    }
    final availableCategories = <String>[
      if ((detail.subCount ?? 0) > 0) 'sub',
      if ((detail.dubCount ?? 0) > 0) 'dub',
    ];
    final sets = batchEpisodeSets(
      widget.item,
      episodesBySeason.values.expand((eps) => eps),
    );
    final ({String quality, String category, List<Episode> episodes})? res;
    try {
      res = await showModalBottomSheet<
        ({String quality, String category, List<Episode> episodes})
      >(
          context: context,
          backgroundColor: AppColors.surface,
          isScrollControlled: true,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          builder: (_) => DownloadSheet(
            title: detail.title,
            episodesBySeason: episodesBySeason,
            initialSeason: initialSeason,
            initialCategory: category,
            availableCategories: availableCategories,
            coverUrl: ImageUrl(detail.cover ?? widget.item.cover ?? ''),
            coverHeaders: detail.coverHeaders ?? widget.item.coverHeaders,
            resolve: (ep) => sl<CatalogueRepository>().sources(
              EpisodeUrl(ep.url),
              sourceId: widget.item.sourceId,
            ),
            resolveEpisodes: episodesByCategory,
            finishedIds: sets.finished,
            inProgressIds: sets.inProgress,
            unavailableIds: sets.unavailable,
          ),
        );
    } catch (_) {
      attempt.settle(DetailFunnelOutcome.failure);
      rethrow;
    }
    if (res == null || !mounted) {
      attempt.settle(DetailFunnelOutcome.cancelled);
      return;
    }
    startDownload(
      detail,
      res.category,
      res.quality,
      res.episodes,
      funnelAttempt: attempt,
    );
  }

  Future<Map<int, List<Episode>>> episodesByCategory(String category) async {
    final d = await sl<CatalogueRepository>().detail(
      widget.item.url,
      category: category,
      sourceId: widget.item.sourceId,
    );
    final byS = <int, List<Episode>>{};
    for (final e in d.episodes) {
      (byS[seasonOf(e) ?? 1] ??= <Episode>[]).add(e);
    }
    if (byS.isEmpty) byS[1] = d.episodes;
    return byS;
  }

  Future<void> pickSourceAndDownload(
    Episode ep,
    MediaDetail detail,
    String category, {
    DetailFunnelOrigin origin = DetailFunnelOrigin.episode,
    DetailFunnelAttempt? funnelAttempt,
  }) async {
    final attempt =
        funnelAttempt ??
        this.funnelAttempt(DetailFunnelAction.download, detail, origin);
    final item = widget.item;
    final SingleEpisodeDownloadChoice? res;
    try {
      res = await showModalBottomSheet<SingleEpisodeDownloadChoice>(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => EpisodeDownloadSourceSheet(
        title: ep.title.trim().isNotEmpty ? ep.title : detail.title,
        category: category,
        episode: ep,
        availableCategories: [
          if ((detail.subCount ?? 0) > 0) 'sub',
          if ((detail.dubCount ?? 0) > 0) 'dub',
        ],
        resolveEpisodes: episodesByCategory,
        resolve: (episode) => sl<CatalogueRepository>().sources(
          EpisodeUrl(episode.url),
          sourceId: item.sourceId,
        ),
      ),
      );
    } catch (_) {
      attempt.settle(DetailFunnelOutcome.failure);
      rethrow;
    }
    if (res == null || !mounted) {
      attempt.settle(DetailFunnelOutcome.cancelled);
      return;
    }
    if (!await confirmMeteredDownload(context) || !mounted) {
      attempt.settle(DetailFunnelOutcome.cancelled);
      return;
    }
    try {
      attempt.track(
        sl<DownloadManager>().enqueueSource(
        sourceId: item.sourceId,
        showId: ShowId(item.id),
        showTitle: detail.title,
        cover: detail.cover ?? item.cover,
        coverHeaders: detail.coverHeaders ?? item.coverHeaders,
        showUrl: ShowUrl(item.url),
        category: res.category,
        episode: res.episode,
        source: res.chosen,
        qualityLabel: res.chosen.quality ?? 'auto',
        fallbacks: res.all,
        nowMs: DateTime.now().millisecondsSinceEpoch,
        malId: detail.malId ?? item.malId,
        allowMeteredOverride: true,
        ),
      );
    } catch (_) {
      attempt.settle(DetailFunnelOutcome.failure);
      rethrow;
    }
    snack(context.l10n.addedToDownloads);
  }

  Future<void> startDownload(
    MediaDetail detail,
    String category,
    String quality,
    List<Episode> episodes, {
    DetailFunnelAttempt? funnelAttempt,
  }) async {
    final attempt =
        funnelAttempt ??
        this.funnelAttempt(
          DetailFunnelAction.download,
          detail,
          DetailFunnelOrigin.hero,
        );
    if (episodes.length > 1) {
      final gateBlock = batchGateForDetail(detail);
      if (gateBlock != null) {
        snack(
          gateBlock == BatchDownloadGateBlock.nsfwNotAllowed ||
                  gateBlock == BatchDownloadGateBlock.identityUnloaded
              ? context.l10n.downloadBlockedAdult
              : context.l10n.downloadBlockedKids,
        );
        attempt.settle(DetailFunnelOutcome.cancelled);
        return;
      }
    }
    if (!await confirmMeteredDownload(context) || !mounted) {
      attempt.settle(DetailFunnelOutcome.cancelled);
      return;
    }
    final item = widget.item;
    try {
      attempt.track(
        sl<DownloadManager>().enqueueEpisodes(
        sourceId: item.sourceId,
        showId: ShowId(item.id),
        showTitle: detail.title,
        cover: detail.cover ?? item.cover,
        coverHeaders: detail.coverHeaders ?? item.coverHeaders,
        showUrl: ShowUrl(item.url),
        category: category,
        quality: quality,
        episodes: episodes,
        nowMs: DateTime.now().millisecondsSinceEpoch,
        malId: detail.malId ?? item.malId,
        allowMeteredOverride: true,
        ),
      );
    } catch (_) {
      attempt.settle(DetailFunnelOutcome.failure);
      rethrow;
    }
    snack(
      episodes.length == 1
          ? context.l10n.addedToDownloads
          : context.l10n.downloadingNEpisodes(episodes.length),
    );
  }

  /// Opens a related title the same way the phone does: the metadata page
  /// or the source, by what the relation is.
  Future<void> openRelation(MediaRelation r) {
    // Re-check at open time: a gate that closed after the row was built
    // (but before the rebuild lands) still refuses.
    final detail = context.read<DetailCubit>().state.detail;
    if (!detailSensitiveMediaAllowedNow(
      isAdult: (detail?.isAdult ?? false) || widget.item.isAdult,
    )) {
      return Future.value();
    }
    return openRelatedTitle(
    context,
    title: r.title,
    romaji: r.romaji,
    cover: r.cover,
    isReading: r.isReading,
    malId: r.malId,
    anilistId: r.anilistId,
    tmdbId: r.tmdbId,
    tmdbIsTv: r.tmdbIsTv,
    sourceId: widget.item.sourceId,
    fromReadingPage:
        widget.item.type == ProviderType.manga ||
        widget.item.type == ProviderType.novel,
    );
  }

  void snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            msg,
            style: AppText.caption.copyWith(color: Colors.white),
          ),
          backgroundColor: AppColors.surface2,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }
}
