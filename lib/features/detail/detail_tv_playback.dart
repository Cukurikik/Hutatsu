// Playback launch, resume and watch history for the TV detail page.
import 'dart:async';

import '../../core/analytics/detail_funnel.dart';
import '../../core/playback/my_list.dart' show itemWithDetailYear;
import '../../core/playback/playback_launch_outcome.dart';
import '../../core/ui/app_toast.dart';
import '../../core/ui/episode_unavailable_dialog.dart';
import '../downloads/downloads_screen.dart';
import '../player/stremio_episode_links_sheet.dart';
import '../../core/di/injector.dart';
import '../../core/download/download_manager.dart';
import '../../core/models/episode.dart';
import '../../core/models/media_detail.dart';
import '../../core/models/video_source.dart';
import '../../core/models/provider_info.dart';
import '../../core/stremio/stremio_manager.dart';
import '../../core/stremio/stremio_ref.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/resume_store.dart';
import '../../core/playback/title_prefs.dart';
import '../../core/playback/watch_history.dart';
import '../../core/reading/chapter_nav.dart';
import '../../core/reading/read_history.dart';
import '../../core/reading/read_store.dart';
import '../../core/repository/catalogue_repository.dart';
import '../player/tv_playback_launch.dart';
import 'cubit/detail_cubit.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import 'detail_screen_tv.dart';

extension DetailScreenTvPlayback on DetailScreenTvState {

  /// Reads the newest history entry for this show into [history]: this
  /// entry first, else the same MAL id. Titles are not trusted: a remake or
  /// a live-action version shares the name but not the episodes.
  void loadHistory(MalId? malId) {
    if (!historyStale && malId == historyMalId) return;
    historyStale = false;
    historyMalId = malId;
    history = null;
    historySameEntry = false;
    if (!sl.isRegistered<WatchHistory>()) return;
    final item = widget.item;
    for (final h in sl<WatchHistory>().all()) {
      final sameEntry =
          h.sourceId == item.sourceId &&
          (h.showId == ShowId(item.url) ||
              h.showId == ShowId(item.id) ||
              h.showUrl == ShowUrl(item.url));
      if (sameEntry || (malId != null && h.malId == malId)) {
        history = h;
        historySameEntry = sameEntry;
        return;
      }
    }
  }

  /// Index in [eps] of the episode [h] was on: by id on the same source,
  /// else by episode number when it is unique in the list. Matches are by
  /// this entry or by MAL id, which is per season, so the number belongs to
  /// the same season. Null if not found, and null for this entry's own
  /// history when that episode is in the list: its resume marks are the
  /// truth there (unmarking episodes must reset the page).
  int? historyEpisode(List<Episode> eps, HistoryEntry h) {
    if (h.sourceId == widget.item.sourceId) {
      final i = eps.indexWhere((e) => e.id == EntityId(h.episodeId));
      if (i >= 0) return historySameEntry ? null : i;
    }
    final n = h.episodeNumber;
    if (n == null) return null;
    final hits = [
      for (var j = 0; j < eps.length; j++)
        if (eps[j].number == n) j,
    ];
    return hits.length == 1 ? hits.first : null;
  }

  /// Where the history says to resume: the episode it was on, or the next
  /// one when that episode was finished. Null with no matching history.
  int? historyResumeIndex(List<Episode> eps) {
    final h = history;
    if (h == null) return null;
    final i = historyEpisode(eps, h);
    if (i == null) return null;
    if (h.finished && i + 1 < eps.length) return i + 1;
    return i;
  }

  // ── Resume index (identical to _DetailViewState._resumeIndex) ─────────────
  int resumeIndex(List<Episode> eps) {
    final store = sl<ResumeStore>();
    final fromHistory = historyResumeIndex(eps);
    int? highestMarked;
    for (int j = 0; j < eps.length; j++) {
      final mark = store.get(widget.item.sourceId, ShowId(widget.item.url), EpisodeId(eps[j].id));
      if (mark != null) highestMarked = j;
    }
    if (highestMarked == null) return fromHistory ?? 0;
    final mark = store.get(
      widget.item.sourceId,
      ShowId(widget.item.url),
      EpisodeId(eps[highestMarked].id),
    )!;
    var local = highestMarked;
    if (mark.finished && highestMarked + 1 < eps.length) {
      local = highestMarked + 1;
    }
    // Watched further somewhere else (another source or entry) — go there.
    if (fromHistory != null && fromHistory > local) return fromHistory;
    return local;
  }

  /// Whether this show has anything to resume: a mark on this entry or a
  /// matching watch-history entry.
  bool hasResumePoint(List<Episode> eps) {
    final store = sl<ResumeStore>();
    return eps.any(
          (e) => store.get(widget.item.sourceId, ShowId(widget.item.url), EpisodeId(e.id)) != null,
        ) ||
        historyResumeIndex(eps) != null;
  }

  /// Resume target for Play (mirrors _DetailViewState._resumeTarget): local
  /// playback first, else the connected tracker's watched count (single-season).
  ({int index, bool hasResume}) resumeTarget(List<Episode> eps) {
    if (eps.isEmpty) return (index: 0, hasResume: false);
    if (hasResumePoint(eps)) {
      return (index: resumeIndex(eps), hasResume: true);
    }
    final p = trackerProgress;
    if (p != null && p > 0 && seasonsOf(eps).length <= 1) {
      for (var j = 0; j < eps.length; j++) {
        final n = eps[j].number?.toInt();
        if (n != null && n > p) return (index: j, hasResume: true);
      }
    }
    return (index: 0, hasResume: false);
  }

  /// Reading counterpart of [resumeTarget], mirroring the phone's
  /// read-resume rule: highest chapter carrying a saved reading
  /// position (advancing past it once finished, staying with its
  /// scanlation group), else the cloud-synced last-read chapter,
  /// else chapter 0. TV manga prefetch warms the chapter after this
  /// point, exactly like the phone.
  ({int index, bool hasResume}) readResumeIndex(
    List<Episode> chapters, {
    required SourceId sourceId,
  }) {
    if (chapters.isEmpty) return (index: 0, hasResume: false);
    if (!sl.isRegistered<ReadStore>()) {
      return (index: 0, hasResume: false);
    }
    final store = sl<ReadStore>();
    int? highestMarked;
    for (var j = 0; j < chapters.length; j++) {
      if (store.get(sourceId, ShowId(widget.item.id), ChapterId(chapters[j].id)) !=
          null) {
        highestMarked = j;
      }
    }
    if (highestMarked != null) {
      if (!store.finished(
        sourceId,
        ShowId(widget.item.id),
        ChapterId(chapters[highestMarked].id),
      )) {
        return (index: highestMarked, hasResume: true);
      }
      final next =
          adjacentChapterIndex(chapters, highestMarked, step: 1) ??
          highestMarked;
      return (index: next, hasResume: true);
    }
    if (!sl.isRegistered<ReadHistory>()) {
      return (index: 0, hasResume: false);
    }
    final entry = sl<ReadHistory>().get(sourceId, ShowId(widget.item.id));
    if (entry != null) {
      var idx = chapters.indexWhere((c) => c.id == EntityId(entry.chapterId));
      if (idx < 0) {
        idx = chapters.indexWhere((c) => c.url == WebUrl(entry.chapterUrl));
      }
      if (idx >= 0) {
        if (entry.finished) {
          idx = adjacentChapterIndex(chapters, idx, step: 1) ?? idx;
        }
        return (index: idx, hasResume: true);
      }
    }
    return (index: 0, hasResume: false);
  }

  /// Pick a link, then check that the episode and addon are still valid.
  Future<VideoSource?> pickStremioSource(
    List<Episode> episodes,
    int index,
    MediaDetail detail,
  ) async {
    if (stremioSheetOpen ||
        index < 0 ||
        index >= episodes.length ||
        !StremioRef.isRef(episodes[index].url)) {
      return null;
    }
    final ref = StremioRef.parse(episodes[index].url);
    final manager = sl<StremioManager>();
    final revision = manager.byId(EntityId(ref.installationId))?.revision;
    if (!manager.canOpen(ref)) {
      showAppToast(context, 'This addon is no longer installed');
      return null;
    }
    stremioSheetOpen = true;
    try {
      final title = episodes[index].title.isEmpty
          ? detail.title
          : '${detail.title} · ${episodes[index].title}';
      final picked = await showStremioEpisodeLinksSheet(
        context,
        manager: manager,
        ref: ref,
        title: title,
        bannerUrl: detail.banner ?? detail.cover,
        bannerHeaders: detail.coverHeaders,
      );
      if (!mounted || picked == null) return null;
      if (!manager.canOpen(ref, revision: revision)) {
        showAppToast(context, 'Addon changed — pick the link again');
        return null;
      }
      if (index >= episodes.length ||
          StremioRef.parse(episodes[index].url) != ref) {
        showAppToast(context, 'Episode changed — pick the link again');
        return null;
      }
      return picked;
    } catch (_) {
      if (mounted) showAppToast(context, 'Could not open Stremio links');
      return null;
    } finally {
      stremioSheetOpen = false;
    }
  }

  // ── Player launch (mirrors _DetailViewState._openPlayer exactly) ──────────
  Future<void> openPlayer(
    List<Episode> episodes,
    int index,
    MediaDetail detail,
    String category, {
    DetailFunnelOrigin origin = DetailFunnelOrigin.detail,
  }) async {
    final attempt = funnelAttempt(DetailFunnelAction.play, detail, origin);
    try {
      await openPlayerInner(episodes, index, detail, category, attempt: attempt);
    } catch (_) {
      attempt.settle(DetailFunnelOutcome.failure);
      rethrow;
    }
  }

  Future<void> openPlayerInner(
    List<Episode> episodes,
    int index,
    MediaDetail detail,
    String category, {
    required DetailFunnelAttempt attempt,
  }) async {
    // Same as the phone screen: a finished download plays from disk first.
    if (index >= 0 && index < episodes.length) {
      final ep = episodes[index];
      final dl = await sl<DownloadManager>().finishedForEpisode(
        sourceId: widget.item.sourceId,
        showId: ShowId(widget.item.id),
        episodeId: EpisodeId(ep.id),
        episodeUrl: EpisodeUrl(ep.url),
        malId: detail.malId ?? widget.item.malId,
        episodeNumber: ep.number,
      );
      if (dl != null) {
        if (!mounted) {
          attempt.settle(DetailFunnelOutcome.cancelled);
          return;
        }
        final outcome = await launchDownloadedEpisode(
          context,
          dl,
          episodes: episodes,
          startIndex: index,
          fallbackResolveSources: (url) => sl<CatalogueRepository>().sources(
            url,
            sourceId: widget.item.sourceId,
            fast: true,
          ),
          // Success at the handoff itself, not after the session.
          onLaunched: () => attempt.settle(DetailFunnelOutcome.success),
        );
        attempt.settle(switch (outcome) {
          PlaybackLaunchOutcome.launched => DetailFunnelOutcome.success,
          PlaybackLaunchOutcome.cancelled => DetailFunnelOutcome.cancelled,
          PlaybackLaunchOutcome.failed => DetailFunnelOutcome.failure,
        });
        return;
      }
    }
    if (!mounted) {
      attempt.settle(DetailFunnelOutcome.cancelled);
      return;
    }
    VideoSource? seed;
    if (usesStremioLinks(widget.item.sourceId)) {
      seed = await pickStremioSource(episodes, index, detail);
      if (seed == null || !mounted) {
        attempt.settle(DetailFunnelOutcome.cancelled);
        return;
      }
    }
    // Same as the phone screen: name the source that stops short of this
    // episode and let the viewer choose the sweep rather than imposing it
    // (see [Episode.unavailable]). Re-applied on top of the TV rewrite.
    if (index >= 0 && index < episodes.length && !episodes[index].available) {
      final sweep = await showEpisodeUnavailable(context, episodes[index]);
      if (!sweep || !mounted) {
        attempt.settle(DetailFunnelOutcome.cancelled);
        return;
      }
    }
    final available = <String>[
      if ((detail.subCount ?? 0) > 0) 'sub',
      if ((detail.dubCount ?? 0) > 0) 'dub',
    ];
    final availableCategories = available.isEmpty ? [category] : available;
    final preferred =
        sl<TitlePrefsStore>().category(widget.item.sourceId, ShowUrl(widget.item.url)) ??
        sl<PlaybackPrefs>().defaultCategory;
    final launchCategory =
        !showSubDubFor(detail) && availableCategories.contains(preferred)
        ? preferred
        : category;
    resolveSources(String u) {
      final picked = seed;
      if (picked != null && u == episodes[index].url) {
        seed = null;
        return Future.value([picked]);
      }
      return sl<CatalogueRepository>().sources(
        EpisodeUrl(u),
        sourceId: widget.item.sourceId,
        fast: true,
      );
    }

    final outcome = await launchTvPlayback(
      context: context,
      sourceId: widget.item.sourceId,
      episodes: episodes,
      startIndex: index,
      resume: sl<ResumeStore>(),
      resolveSources: resolveSources,
      pollSources: (url) async =>
          (await sl<CatalogueRepository>().polledSources(
            url,
            sourceId: widget.item.sourceId,
          )).sources,
      showUrl: ShowUrl(widget.item.url),
      showTitle: detail.title,
      cover: detail.cover ?? widget.item.cover,
      coverHeaders: detail.coverHeaders ?? widget.item.coverHeaders,
      loadingArtwork: detail.banner ?? widget.item.banner,
      category: launchCategory,
      availableCategories: availableCategories,
      malId: detail.malId ?? widget.item.malId,
      scrobbleTitle: detail.type == ProviderType.anime ? detail.title : null,
      tmdbId: detail.tmdbId ?? widget.item.tmdbId,
      tmdbIsTv: detail.tmdbIsTv,
      imdbId: detail.imdbId ?? widget.item.imdbId,
      // Auto-add saves this copy: enriched with the detail's
      // explicit year/adult evidence when the tapped row had none.
      listItem: itemWithDetailYear(widget.item, detail),
      synopsis: detail.description,
      year: detail.year,
      cast: detail.cast,
      // The episode the history says the viewer stopped in: start at that
      // spot when this entry has no resume mark of its own for it.
      startPosition: historyStart(episodes, index),
      startDuration: history?.duration,
      // Success at the handoff itself, not after the session.
      onLaunched: () => attempt.settle(DetailFunnelOutcome.success),
    );
    // A launch that never started settles its real outcome
    // (started == false/NoSourceMatch/unmounted = failure, the
    // install-sources prompt dismissed = cancelled); a throw
    // settles failure alone in the wrapper.
    attempt.settle(switch (outcome) {
      PlaybackLaunchOutcome.launched => DetailFunnelOutcome.success,
      PlaybackLaunchOutcome.cancelled => DetailFunnelOutcome.cancelled,
      PlaybackLaunchOutcome.failed => DetailFunnelOutcome.failure,
    });
    // The play just written new history: read it again on the next build.
    historyStale = true;
    if (mounted) setState(() {});
  }

  /// The history position for episode [index], when the newest history entry
  /// for this show stopped part-way through that same episode; else null.
  Duration? historyStart(List<Episode> episodes, int index) {
    final h = history;
    if (h == null || h.finished) return null;
    // This entry's own episode counts too: the history may hold a newer spot
    // from another device than this TV's resume mark.
    final own =
        h.sourceId == widget.item.sourceId &&
        index >= 0 &&
        index < episodes.length &&
        episodes[index].id == EntityId(h.episodeId);
    return own || historyEpisode(episodes, h) == index ? h.position : null;
  }
}
