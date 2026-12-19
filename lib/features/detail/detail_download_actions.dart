// Download actions and resume helpers for the detail screen.
// Extracted from detail_screen.dart (god-file split round 2); behaviour unchanged.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/models/film.dart';
import '../downloads/episode_download_source_sheet.dart';
import '../downloads/metered_download_gate.dart';
import '../../core/analytics/detail_funnel.dart';
import '../../core/app_mode.dart';
import '../../core/di/injector.dart';
import '../../core/metadata/episode_metadata_service.dart';
import '../../core/download/chapter_downloader.dart';
import '../../core/download/download_manager.dart';
import '../../core/mode/content_mode.dart';
import '../../core/models/episode.dart';
import '../../core/models/media_detail.dart';
import '../../core/models/media_item.dart';
import '../../core/models/provider_info.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/resume_store.dart';
import '../../core/download/download_record.dart';
import '../../core/profiles/viewer_profile.dart';
import 'detail_batch_download_plan.dart';
import '../../core/reading/chapter_nav.dart';
import '../../core/reading/read_history.dart';
import '../../core/reading/read_store.dart';
import '../../core/repository/catalogue_repository.dart';
import '../../core/theme/app_colors.dart';
import '../reader/novel_reader_screen.dart';
import 'cubit/detail_cubit.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';


import 'detail_sheets.dart';

/// Download actions and resume helpers for the detail screen, extracted
/// from its state as their own class (god-file split round 2). Behaviour,
/// text and mounted checks are unchanged; everything the state owned
/// arrives as a field, getter or callback.

/// Kids/NSFW gate for a batch download of [detail], read live from the
/// active profile and the 18+ toggles. Fail-closed where it matters:
/// an adult title needs a loaded identity, so no profile store blocks
/// it; a non-adult title is only Kids-blocked when a real Kids profile
/// is active (the store is always registered in the app).
BatchDownloadGateBlock? batchGateForDetail(MediaDetail detail) {
  final store = sl.isRegistered<ViewerProfileStore>()
      ? sl<ViewerProfileStore>()
      : null;
  final prefs = sl.isRegistered<PlaybackPrefs>() ? sl<PlaybackPrefs>() : null;
  return batchDownloadGate(
    isKids: store?.activeProfile.isKids ?? false,
    identityLoaded: store?.isLoadedForCurrentUser ?? false,
    isAdult: detail.isAdult,
    adultFlagReported: detail.adultFlagReported,
    // Either explicit 18+ opt-in counts: adult catalogue titles or
    // NSFW sources. Both default off behind a confirmation. A prefs
    // box that is not open yet reads as off (fail-closed), never a crash.
    nsfwAllowed: _nsfwOptIn(prefs),
  );
}

bool _nsfwOptIn(PlaybackPrefs? prefs) {
  try {
    return (prefs?.nsfwSources ?? false) || (prefs?.adultMetadata ?? false);
  } catch (_) {
    return false;
  }
}

/// Finished / in-progress / already-downloaded episode ids for the
/// batch sheet's unwatched-first plan, keyed the same way resume marks
/// and download records are written.
({Set<EntityId> finished, Set<EntityId> inProgress, Set<EntityId> unavailable})
batchEpisodeSets(MediaItem item, Iterable<Episode> episodes) {
  final finished = <EntityId>{};
  final inProgress = <EntityId>{};
  final unavailable = <EntityId>{};
  final resume = sl.isRegistered<ResumeStore>() ? sl<ResumeStore>() : null;
  final downloads = sl.isRegistered<DownloadManager>()
      ? sl<DownloadManager>()
      : null;
  for (final ep in episodes) {
    ResumeMark? mark;
    try {
      mark = resume?.get(item.sourceId, ShowId(item.url), EpisodeId(ep.id));
    } catch (_) {
      mark = null; // resume box not open yet: no marks, not a crash
    }
    if (mark != null) {
      (mark.finished ? finished : inProgress).add(ep.id);
    }
    final rec = downloads?.recordFor(item.sourceId, ShowId(item.id), EpisodeId(ep.id));
    if (rec != null &&
        rec.status != DownloadStatus.failed &&
        rec.status != DownloadStatus.canceled) {
      unavailable.add(ep.id);
    }
  }
  return (finished: finished, inProgress: inProgress, unavailable: unavailable);
}

class DetailDownloadActions {
  const DetailDownloadActions({
    required this.contextOf,
    required this.mountedOf,
    required this.setState,
    required this.itemOf,
    required this.snack,
    required this.trackerProgress,
    required this.cloudReadHistoryLookups,
    required this.cloudReadHistoryChecked,
  });

  final BuildContext Function() contextOf;
  final bool Function() mountedOf;

  /// The owning state's mounted flag, read live at each check.
  bool get mounted => mountedOf();
  final void Function(void Function()) setState;
  final MediaItem Function() itemOf;
  final void Function(String) snack;
  final int? Function() trackerProgress;
  final Map<(String, String), Future<ReadEntry?>> cloudReadHistoryLookups;
  final Set<(String, String)> cloudReadHistoryChecked;


  /// Netflix-style download label for the FIRST episode of the current season,
  /// e.g. "Download S1:E1". Falls back to a plain "Download" when there are no
  /// episodes to reference. (No downloads yet — label only; the button snacks.)
  String downloadLabel(
    AppLocalizations l10n,
    List<Episode> seasonEps,
    bool hasMultipleSeasons,
    int currentSeason,
  ) {
    if (seasonEps.isEmpty) return l10n.download;
    final first = seasonEps.first;
    final epNum = first.number?.toInt() ?? 1;
    if (hasMultipleSeasons) {
      return l10n.downloadSeasonEpisode(currentSeason, epNum);
    }
    return l10n.downloadEpisodeLabel(epNum);
  }

  /// Whether video progress exists at all for this title — the jump prompt has
  /// nothing to protect on a title that's never been opened, and
  /// [resumeIndex] alone can't say, since it returns 0 both for "start over"
  /// and for "you stopped in episode 1".
  bool hasVideoResume(List<Episode> eps) {
    final store = sl<ResumeStore>();
    for (final e in eps) {
      if (store.get(itemOf().sourceId, ShowId(itemOf().url), EpisodeId(e.id)) != null) {
        return true;
      }
    }
    return false;
  }

  /// A film shows "Movie · 1h 52m" where an episode list would be.
  String? filmMeta(MediaDetail detail) {
    if (!detail.isFilm) return null;
    final m = detail.durationMins;
    if (m == null || m <= 0) return contextOf().l10n.movie;
    return m >= 60
        ? '${contextOf().l10n.movie} · ${m ~/ 60}h ${m % 60}m'
        : '${contextOf().l10n.movie} · $m min';
  }

  /// Walk episodes and return the best resume target index. PRESERVED.
  int resumeIndex(List<Episode> eps) {
    final store = sl<ResumeStore>();
    int? highestMarked;
    ResumeMark? highestMark;
    for (int j = 0; j < eps.length; j++) {
      final mark = store.get(itemOf().sourceId, ShowId(itemOf().url), EpisodeId(eps[j].id));
      if (mark != null) {
        highestMarked = j;
        highestMark = mark;
      }
    }
    if (highestMarked == null) return 0;
    // The mark from the scan itself; re-reading it was one extra store
    // get for a value already in hand (same synchronous pass, no await
    // between, so it cannot have changed).
    if (!highestMark!.finished) return highestMarked;
    if (highestMarked + 1 < eps.length) return highestMarked + 1;
    return highestMarked;
  }

  /// Which episode Play opens, and whether that reads as "Continue". Local
  /// playback wins when present (unchanged behaviour); with NO local marks it
  /// falls back to the connected tracker's watched count — resume the first
  /// episode beyond it — so a title you've only progressed on AniList/MAL/Simkl
  /// still says "Continue". Single-season only, same limit as the grey-out.
  ({int index, bool hasResume}) resumeTarget(List<Episode> eps) {
    final scan = resumeTargetWithMark(eps);
    return (index: scan.index, hasResume: scan.hasResume);
  }

  /// [resumeTarget] plus whether any local mark exists, from ONE store
  /// scan. The detail body needs both on every rebuild; computing them
  /// separately walked the episode list up to three times per build
  /// (any-mark probe + resume scan + the body's own any-mark probe),
  /// each step a Hive get with a freshly built key. Behaviour is
  /// identical: local marks win, tracker fallback only with no local
  /// mark, and [hasAnyMark] is exactly "a local mark exists" (the
  /// tracker fallback does not set it). When [hasAnyMark] is true,
  /// [index] is the same value [resumeIndex] returns, so callers can
  /// hand it to the episode rows instead of rescanning per row.
  ({int index, bool hasResume, bool hasAnyMark}) resumeTargetWithMark(
    List<Episode> eps,
  ) {
    if (eps.isEmpty) return (index: 0, hasResume: false, hasAnyMark: false);
    final store = sl<ResumeStore>();
    int? highestMarked;
    ResumeMark? highestMark;
    for (var j = 0; j < eps.length; j++) {
      final mark = store.get(
        itemOf().sourceId,
        ShowId(itemOf().url),
        EpisodeId(eps[j].id),
      );
      if (mark != null) {
        highestMarked = j;
        highestMark = mark;
      }
    }
    if (highestMarked != null) {
      final index = !highestMark!.finished
          ? highestMarked
          : (highestMarked + 1 < eps.length
                ? highestMarked + 1
                : highestMarked);
      return (index: index, hasResume: true, hasAnyMark: true);
    }
    final p = trackerProgress();
    if (p != null && p > 0 && seasonsOf(eps).length <= 1) {
      for (var j = 0; j < eps.length; j++) {
        final n = eps[j].number?.toInt();
        if (n != null && n > p) {
          return (index: j, hasResume: true, hasAnyMark: false);
        }
      }
    }
    return (index: 0, hasResume: false, hasAnyMark: false);
  }

  /// Reading counterpart of [resumeTarget]: walks the chapters for the
  /// highest one carrying a saved reading position (per-chapter, from
  /// [ReadStore] — the reader's own scroll/page progress), advancing past it
  /// once it's finished — same rule [resumeIndex] applies to video resume
  /// marks. Keyed the same way [NovelReaderScreen] saves them: showId is
  /// [MediaItem.id], not the show url (see `openReader`).
  ///
  /// With NO local mark (e.g. this device never opened a chapter, or the
  /// reader's per-chapter position was never saved) it falls back to
  /// [ReadHistory] — the cloud-synced last-read chapter — the same way
  /// [resumeTarget] falls back to the tracker's watched count for video.
  /// Only when both come up empty does this say "start over" (chapter 0).
  SourceId readingSourceId(MediaDetail detail) =>
      detail.sourceId.isNotEmpty ? detail.sourceId : itemOf().sourceId;

  ({int index, bool hasResume}) readResumeIndex(
    List<Episode> chapters, {
    required SourceId sourceId,
  }) {
    if (chapters.isEmpty) return (index: 0, hasResume: false);
    final store = sl<ReadStore>();
    int? highestMarked;
    for (var j = 0; j < chapters.length; j++) {
      if (store.get(sourceId, ShowId(itemOf().id), ChapterId(chapters[j].id)) != null) {
        highestMarked = j;
      }
    }
    if (highestMarked != null) {
      if (!store.finished(
        sourceId,
        ShowId(itemOf().id),
        ChapterId(chapters[highestMarked].id),
      )) {
        return (index: highestMarked, hasResume: true);
      }
      // Not highestMarked + 1: a multi-group source lists every group's
      // release in one list, so the next ROW is the same chapter again from
      // another group. Stay with the group that was read.
      final next =
          adjacentChapterIndex(chapters, highestMarked, step: 1) ??
          highestMarked;
      return (index: next, hasResume: true);
    }
    final entry = sl<ReadHistory>().get(sourceId, ShowId(itemOf().id));
    if (entry != null) {
      var idx = chapters.indexWhere((c) => c.id == EntityId(entry.chapterId));
      if (idx < 0) idx = chapters.indexWhere((c) => c.url == WebUrl(entry.chapterUrl));
      if (idx >= 0) {
        if (entry.finished) {
          idx = adjacentChapterIndex(chapters, idx, step: 1) ?? idx;
        }
        return (index: idx, hasResume: true);
      }
    }
    return (index: 0, hasResume: false);
  }

  Future<ReadEntry?> loadCloudReadHistory(SourceId sourceId) {
    final history = sl<ReadHistory>();
    final showId = itemOf().id;
    final key = (sourceId, showId);
    final pending = cloudReadHistoryLookups[key];
    if (pending != null) return pending;
    if (!cloudReadHistoryChecked.add(key)) {
      return Future.value(history.get(sourceId, ShowId(showId)));
    }

    final future = () async {
      try {
        final entry = await history.refreshFromCloud(sourceId, ShowId(showId));
        if (entry != null && mounted) setState(() {});
        return entry;
      } catch (_) {
        return null;
      } finally {
        cloudReadHistoryLookups.remove(key);
      }
    }();
    cloudReadHistoryLookups[key] = future;
    return future;
  }

  // ── Downloads ─────────────────────────────────────────────────────────────

  /// The main Download button. A single movie/episode goes straight to the
  /// server picker; a multi-episode title opens the batch sheet (season chips +
  /// tappable episode selection + quality).
  DetailFunnelAttempt _attempt(
    MediaDetail detail,
    DetailFunnelOrigin origin,
  ) => DetailFunnelAttempt(
    action: DetailFunnelAction.download,
    type: detail.type,
    surface: DetailFunnelSurface.phone,
    origin: origin,
  );

  Future<void> openDownloadSheet({
    required MediaDetail detail,
    required String category,
    required Map<int, List<Episode>> episodesBySeason,
    required int initialSeason,
    DetailFunnelOrigin origin = DetailFunnelOrigin.hero,
  }) async {
    final attempt = _attempt(detail, origin);
    final total = episodesBySeason.values.fold<int>(0, (a, b) => a + b.length);
    if (total == 0) {
      attempt.settle(DetailFunnelOutcome.failure);
      snack(contextOf().l10n.noEpisodesToDownload);
      return;
    }
    final gateBlock = total > 1 ? batchGateForDetail(detail) : null;
    if (gateBlock != null) {
      snack(
        gateBlock == BatchDownloadGateBlock.nsfwNotAllowed ||
            gateBlock == BatchDownloadGateBlock.identityUnloaded
            ? contextOf().l10n.downloadBlockedAdult
            : contextOf().l10n.downloadBlockedKids,
      );
      return;
    }
    if (total == 1) {
      try {
        await pickSourceAndDownload(
          episodesBySeason.values.first.first,
          detail,
          category,
          origin: origin,
          funnelAttempt: attempt,
        );
      } catch (_) {
        attempt.settle(DetailFunnelOutcome.failure);
        rethrow;
      }
      return;
    }
    // Sub/Dub the title actually offers; the sheet only shows the toggle when
    // there's more than one. Defaults to the page's current category (seeded
    // from the per-title remembered choice).
    final availableCategories = <String>[
      if ((detail.subCount ?? 0) > 0) 'sub',
      if ((detail.dubCount ?? 0) > 0) 'dub',
    ];
    final sets = batchEpisodeSets(
      itemOf(),
      episodesBySeason.values.expand((eps) => eps),
    );
    final ({String quality, String category, List<Episode> episodes})? res;
    try {
      res = await showModalBottomSheet<
        ({String quality, String category, List<Episode> episodes})
      >(
          context: contextOf(),
          backgroundColor: AppColors.surface,
          isScrollControlled: true,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          builder: (_) => DownloadSheet(
            // Phone-only Minimal wheel (Settings → Interface). TV stays on the
            // well-tested Classic grid regardless of the pref.
            minimal:
                !sl<AppMode>().isTv &&
                sl<PlaybackPrefs>().batchDownloadStyle == 'minimal',
            title: detail.title,
            episodesBySeason: episodesBySeason,
            initialSeason: initialSeason,
            initialCategory: category,
            availableCategories: availableCategories,
            coverUrl: ImageUrl(detail.cover ?? itemOf().cover ?? ''),
            coverHeaders: detail.coverHeaders ?? itemOf().coverHeaders,
            resolve: (ep) => sl<CatalogueRepository>().sources(
              EpisodeUrl(ep.url),
              sourceId: itemOf().sourceId,
            ),
            resolveEpisodes: episodesByCategory,
            finishedIds: sets.finished,
            inProgressIds: sets.inProgress,
            unavailableIds: sets.unavailable,
          ),
        );
    } catch (_) {
      // Sheet threw: failure alone, never an orphaned started.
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
      origin: origin,
      funnelAttempt: attempt,
    );
  }

  /// Re-resolve a title's episodes for a given sub/dub [category] (without
  /// touching the detail page's own toggle), grouped by season.
  Future<Map<int, List<Episode>>> episodesByCategory(String category) async {
    final d = await sl<CatalogueRepository>().detail(
      itemOf().url,
      category: category,
      sourceId: itemOf().sourceId,
    );
    // Best-effort per-episode descriptions on a category switch. Prefer the
    // cubit's resolved detail (promoted malId for movie-source anime).
    var eps = d.episodes;
    if (mounted) {
      final cd = contextOf().read<DetailCubit>().state.detail ?? d;
      eps = await sl<EpisodeMetadataService>().enrich(
        episodes: eps,
        type: cd.type,
        malId: cd.malId,
        tmdbId: cd.tmdbId,
        tmdbIsTv: cd.tmdbIsTv,
      );
    }
    final byS = <int, List<Episode>>{};
    for (final e in eps) {
      (byS[seasonOf(e) ?? 1] ??= <Episode>[]).add(e);
    }
    if (byS.isEmpty) byS[1] = eps;
    return byS;
  }

  /// Per-episode / movie download → resolve sources, let the user pick a
  /// server/mirror, then download that exact url + headers.
  Future<void> downloadSingle(
    Episode ep,
    MediaDetail detail,
    String category,
  ) => pickSourceAndDownload(ep, detail, category);

  /// Manga/novel chapter → straight to the chapter downloader. No source
  /// picker here: a chapter has one url, not a list of mirrors to choose from.
  Future<void> downloadChapter(Episode ep, MediaDetail detail) =>
      downloadChapters([ep], detail);

  /// Same thing for a batch — one queue write for the lot rather than one per
  /// chapter, which is what a "download all" on a long series needs.
  Future<void> downloadChapters(List<Episode> eps, MediaDetail detail) async {
    final gateBlock = eps.length > 1 ? batchGateForDetail(detail) : null;
    if (gateBlock != null) {
      snack(
        gateBlock == BatchDownloadGateBlock.nsfwNotAllowed ||
                gateBlock == BatchDownloadGateBlock.identityUnloaded
            ? contextOf().l10n.downloadBlockedAdult
            : contextOf().l10n.downloadBlockedKids,
      );
      return;
    }
    final attempt = _attempt(detail, DetailFunnelOrigin.episode);
    try {
      final item = itemOf();
      // The SOURCE that owns these chapters, not the item's id. A metadata
      // title's item is the `zm` pseudo-source, and the queue later asks
      // `pages(chapterUrl, sourceId:)` — with `zm` that reaches the source
      // registry, which has no such source, so every manga download failed.
      // The reader already opens with `detail.sourceId` for the same reason.
      final sourceId = detail.sourceId.isNotEmpty
          ? detail.sourceId
          : item.sourceId;
      await sl<ChapterDownloader>().enqueueMany(
        chapters: eps,
        sourceId: sourceId,
        showId: ShowId(item.id),
        showTitle: detail.title,
        cover: detail.cover ?? item.cover,
        mode: detail.type == ProviderType.novel
            ? ContentMode.novel
            : ContentMode.manga,
      );
    } catch (_) {
      attempt.settle(DetailFunnelOutcome.failure);
      rethrow;
    }
    attempt.settle(DetailFunnelOutcome.success);
  }

  Future<void> pickSourceAndDownload(
    Episode ep,
    MediaDetail detail,
    String category, {
    DetailFunnelOrigin origin = DetailFunnelOrigin.episode,
    DetailFunnelAttempt? funnelAttempt,
  }) async {
    final attempt = funnelAttempt ?? _attempt(detail, origin);
    final item = itemOf();
    final SingleEpisodeDownloadChoice? res;
    try {
      res = await showModalBottomSheet<SingleEpisodeDownloadChoice>(
      context: contextOf(),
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
    if (!await confirmMeteredDownload(contextOf()) || !mounted) {
      attempt.settle(DetailFunnelOutcome.cancelled);
      return;
    }
    // Success only once the enqueue future completes; a throw
    // settles failure alone. Snack timing is unchanged.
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
    snack(contextOf().l10n.addedToDownloads);
  }

  Future<void> startDownload(
    MediaDetail detail,
    String category,
    String quality,
    List<Episode> episodes, {
    DetailFunnelOrigin origin = DetailFunnelOrigin.hero,
    DetailFunnelAttempt? funnelAttempt,
  }) async {
    final attempt = funnelAttempt ?? _attempt(detail, origin);
    if (episodes.length > 1) {
      final gateBlock = batchGateForDetail(detail);
      if (gateBlock != null) {
        snack(
          gateBlock == BatchDownloadGateBlock.nsfwNotAllowed ||
                  gateBlock == BatchDownloadGateBlock.identityUnloaded
              ? contextOf().l10n.downloadBlockedAdult
              : contextOf().l10n.downloadBlockedKids,
        );
        attempt.settle(DetailFunnelOutcome.cancelled);
        return;
      }
    }
    if (!await confirmMeteredDownload(contextOf()) || !mounted) {
      attempt.settle(DetailFunnelOutcome.cancelled);
      return;
    }
    final item = itemOf();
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
          ? contextOf().l10n.addedToDownloads
          : contextOf().l10n.downloadingNEpisodes(episodes.length),
    );
  }
}
