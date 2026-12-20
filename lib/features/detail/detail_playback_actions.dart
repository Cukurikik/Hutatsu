// Playback/reader launching for the detail screen.
// Extracted from detail_screen.dart (god-file split round 2); behaviour unchanged.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/models/film.dart';
import '../../core/ui/episode_unavailable_dialog.dart';
import '../../core/zmode/playback_resolver.dart';
import 'episode_sources_sheet.dart';
import '../downloads/downloads_screen.dart';
import '../auth/auth_cubit.dart';
import '../player/stremio_episode_links_sheet.dart';
import '../../core/ui/jump_prompt.dart';
import '../../core/analytics/detail_funnel.dart';
import '../../core/playback/playback_launch_outcome.dart';
import '../../core/app_mode.dart';
import '../../core/di/injector.dart';
import '../../core/metadata/metadata_enrichment.dart';
import '../../core/download/download_manager.dart';
import '../../core/models/episode.dart';
import '../../core/models/media_detail.dart';
import '../../core/models/media_item.dart';
import '../../core/models/video_source.dart';
import '../../core/models/provider_info.dart';
import '../../core/models/watch_status.dart';
import '../../core/playback/list_status_store.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/playback/my_list.dart';
import '../../core/ui/episode_player_sheet.dart';
import '../../core/stremio/stremio_ref.dart';
import '../../core/stremio/stremio_stream_mapping.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/resume_store.dart';
import '../../core/playback/title_prefs.dart';
import '../../core/playback/watch_history.dart';
import '../../core/reading/read_history.dart';
import '../../core/repository/catalogue_repository.dart';
import '../player/player_screen.dart';
import '../reader/manga_reader_screen.dart';
import '../reader/novel_reader_screen.dart';
import 'cubit/detail_cubit.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/types/id_url_types.dart';



/// Playback and reader launching for the detail screen, extracted from
/// its state as its own class (god-file split round 2). Behaviour, text
/// and mounted checks are unchanged; everything the state owned arrives
/// as a field, getter or callback.
class DetailPlaybackActions {
  const DetailPlaybackActions({
    required this.contextOf,
    required this.mountedOf,
    required this.setState,
    required this.itemOf,
    required this.myList,
    required this.listStatus,
    required this.logoUrl,
    required this.pickStremioSource,
    required this.pickMirror,
    required this.rememberPick,
    required this.sendsToTv,
    required this.readingSourceIdOf,
    required this.readResumeIndex,
    required this.loadCloudReadHistory,
    required this.resumeIndex,
    required this.hasVideoResume,
    required this.refreshAfterReading,
  });

  final BuildContext Function() contextOf;
  final bool Function() mountedOf;

  /// The owning state's mounted flag, read live at each check.
  bool get mounted => mountedOf();
  final void Function(void Function()) setState;
  final MediaItem Function() itemOf;
  final MyListStore myList;
  final ListStatusStore listStatus;
  final ImageUrl? Function() logoUrl;
  final Future<VideoSource?> Function(List<Episode>, int, MediaDetail) pickStremioSource;
  final Future<VideoSource?> Function(Episode, String) pickMirror;
  final void Function(VideoSource) rememberPick;
  final bool Function({PlayerChoice? playerOverride, VideoSource? initialSource}) sendsToTv;
  final SourceId Function(MediaDetail) readingSourceIdOf;
  final ({int index, bool hasResume}) Function(List<Episode>, {required SourceId sourceId}) readResumeIndex;
  final Future<ReadEntry?> Function(SourceId) loadCloudReadHistory;
  final int Function(List<Episode>) resumeIndex;
  final bool Function(List<Episode>) hasVideoResume;
  final void Function(Object?) refreshAfterReading;

  DetailFunnelAttempt _attempt(
    MediaDetail detail,
    DetailFunnelOrigin origin,
  ) => DetailFunnelAttempt(
    action: DetailFunnelAction.play,
    type: detail.type,
    surface: DetailFunnelSurface.phone,
    origin: origin,
  );

  /// Funnel wrapper: creating the attempt records `started`; exactly
  /// one terminal outcome follows (see [DetailFunnelAttempt]).
  /// Recursive re-entry after a source/mirror pick — and the
  /// long-press picker sheets — pass the same [funnelAttempt] so one
  /// tap counts once. A throw settles `failure` alone (rethrown
  /// unchanged); `success` is settled only after the handoff inside
  /// actually accepted the launch.
  Future<void> openPlayer(
    List<Episode> episodes,
    int index,
    MediaDetail detail,
    String category, {
    PlayerChoice? playerOverride,
    VideoSource? initialSource,
    DetailFunnelOrigin origin = DetailFunnelOrigin.detail,
    DetailFunnelAttempt? funnelAttempt,
  }) async {
    final attempt = funnelAttempt ?? _attempt(detail, origin);
    try {
      await _openPlayerInner(
        episodes,
        index,
        detail,
        category,
        playerOverride: playerOverride,
        initialSource: initialSource,
        attempt: attempt,
      );
    } catch (_) {
      attempt.settle(DetailFunnelOutcome.failure);
      rethrow;
    }
  }

  Future<void> _openPlayerInner(
    List<Episode> episodes,
    int index,
    MediaDetail detail,
    String category, {

    /// Set only by the long-press sheet: play this one episode in this player,
    /// ignoring the Settings default. Null keeps the existing behaviour.
    PlayerChoice? playerOverride,

    /// A mirror picked from the long-press menu, opened instead of the
    /// adaptive default. One-shot — the cubit clears it after this episode.
    VideoSource? initialSource,
    required DetailFunnelAttempt attempt,
  }) async {
    // Live channels always use the Android player: it decrypts DRM channels and
    // has live controls, mpv has neither. iOS has no other player, so it stays
    // on mpv. An explicit long-press choice still wins.
    if (detail.isLive &&
        playerOverride == null &&
        Platform.isAndroid &&
        !sl<AppMode>().isTv) {
      playerOverride = (package: PlaybackPrefs.androidPlayerId, label: '');
    }
    // A finished download of this exact episode plays from disk — no sweep,
    // no links, no waiting. Exact keys first, then the source episode URL,
    // then MAL id + number — so a file saved from a source page is still
    // found from the metadata page and back.
    if (initialSource == null && index >= 0 && index < episodes.length) {
      final ep = episodes[index];
      final dl = await sl<DownloadManager>().finishedForEpisode(
        sourceId: itemOf().sourceId,
        showId: ShowId(itemOf().id),
        episodeId: EpisodeId(ep.id),
        episodeUrl: EpisodeUrl(ep.url),
        malId: detail.malId ?? itemOf().malId,
        episodeNumber: ep.number,
      );
      if (dl != null) {
        if (!mounted) {
          attempt.settle(DetailFunnelOutcome.cancelled);
          return;
        }
        final outcome = await launchDownloadedEpisode(
          contextOf(),
          dl,
          episodes: episodes,
          startIndex: index,
          fallbackResolveSources: (url) => sl<CatalogueRepository>().sources(
            url,
            sourceId: itemOf().sourceId,
            fast: true,
          ),
          pollSources: (url) => sl<CatalogueRepository>().polledSources(
            url,
            sourceId: itemOf().sourceId,
          ),
          playerOverride: playerOverride?.package,
          // Success at the handoff itself, not after the session.
          onLaunched: () => attempt.settle(DetailFunnelOutcome.success),
        );
        // A launch that never started settles its real outcome
        // (file gone/unmounted = failure, prompt dismissed =
        // cancelled); a throw settles failure alone in the wrapper.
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
    // Play on TV: the TV resolves and picks its own link, so skip the sheets.
    final toTv = sendsToTv(
      playerOverride: playerOverride,
      initialSource: initialSource,
    );
    // A Stremio link played before (this episode, or the show's release group)
    // is re-picked by the player itself, so the sheet only opens when there's
    // nothing remembered. Play mirror (long-press) is how you choose again.
    final stremioRemembered =
        index >= 0 &&
        index < episodes.length &&
        sl<TitlePrefsStore>().hasStremioPreference(
          EpisodeUrl(episodes[index].url),
          ShowUrl(itemOf().url),
        );
    if (!toTv &&
        !stremioRemembered &&
        usesStremioLinks(itemOf().sourceId, initialSource: initialSource)) {
      final picked = await pickStremioSource(episodes, index, detail);
      if (picked == null || !mounted) {
        attempt.settle(DetailFunnelOutcome.cancelled);
        return;
      }
      await openPlayer(
        episodes,
        index,
        detail,
        category,
        playerOverride: playerOverride,
        initialSource: picked,
        funnelAttempt: attempt,
      );
      return;
    }
    // Only another app needs a link choice before launch; both in-app players
    // keep their automatic launch.
    final playerPackage =
        playerOverride?.package ?? sl<PlaybackPrefs>().externalPlayerPackage;
    // "Choose link before playing": same sheet, for the built-in players too.
    // Live channels have no mirrors to choose between.
    // Once a server is remembered for this title the sheet steps aside and the
    // player re-picks it; Play mirror (long-press) is how you choose again.
    // Chapters open in the reader: there are no links to choose between.
    final reads =
        detail.type == ProviderType.novel || detail.type == ProviderType.manga;
    final askFirst =
        sl<PlaybackPrefs>().chooseLinkFirst &&
        !detail.isLive &&
        !reads &&
        sl<TitlePrefsStore>().sourceLabel(
              itemOf().sourceId,
              ShowUrl(itemOf().url),
            ) ==
            null;
    // Stremio has its own links sheet (above); a remembered Stremio link falls
    // through here, and must go straight to the player, not this sheet.
    if (!toTv &&
        !reads &&
        itemOf().sourceId != stremioSourceId &&
        initialSource == null &&
        index >= 0 &&
        index < episodes.length &&
        (askFirst ||
            (playerPackage.isNotEmpty &&
                playerPackage != PlaybackPrefs.androidPlayerId))) {
      final ep = episodes[index];
      final picked = await pickMirror(
        ep,
        ep.title.isEmpty ? detail.title : '${detail.title} · ${ep.title}',
      );
      if (picked == null || !mounted) {
        attempt.settle(DetailFunnelOutcome.cancelled);
        return;
      }
      rememberPick(picked);
      await openPlayer(
        episodes,
        index,
        detail,
        category,
        playerOverride: playerOverride,
        initialSource: picked,
        funnelAttempt: attempt,
      );
      return;
    }
    // The catalogue lists this episode but the one source we checked stops
    // short of it (see [Episode.unavailable]). Say which source, and let the
    // viewer decide whether to spend the sweep — asking every installed
    // source in turn is what measured 23 seconds of frozen UI, so it is
    // offered rather than imposed. Falling through means they asked for it.
    //
    // Every play path funnels through this method, so this one check covers
    // the row tap, the grid tile, the Play button and resume.
    if (index >= 0 && index < episodes.length && !episodes[index].available) {
      final sweep = await showEpisodeUnavailable(
        contextOf(),
        episodes[index],
        reading:
            detail.type == ProviderType.novel ||
            detail.type == ProviderType.manga,
      );
      if (!sweep || !mounted) {
        attempt.settle(DetailFunnelOutcome.cancelled);
        return;
      }
      // They asked for it, so do it HERE rather than by dropping them into
      // the player and letting it find out. Falling through only happens once
      // something playable is known to exist — and the resolver caches that
      // winner, so the player then opens straight onto it.
      if (!await sweepForEpisode(episodes[index]) || !mounted) {
        attempt.settle(DetailFunnelOutcome.cancelled);
        return;
      }
    }

    // Opening something other than where they left off? Offer to look at it
    // without moving their place. Asked here, before the reading/video split,
    // so all three kinds behave the same. Dismissing means "never mind" —
    // neither answer is assumed, and nothing opens.
    final reading =
        detail.type == ProviderType.novel ||
        detail.type == ProviderType.manga ||
        itemOf().type == ProviderType.novel ||
        itemOf().type == ProviderType.manga;
    final readingSourceId = readingSourceIdOf(detail);
    if (reading) {
      await loadCloudReadHistory(SourceId(readingSourceId));
      if (!mounted) {
        attempt.settle(DetailFunnelOutcome.cancelled);
        return;
      }
    }
    final resume = reading
        ? readResumeIndex(episodes, sourceId: SourceId(readingSourceId))
        : (index: resumeIndex(episodes), hasResume: hasVideoResume(episodes));
    var peek = false;
    if (shouldAskBeforeJump(
      resumeIndex: resume.index,
      targetIndex: index,
      hasResume: resume.hasResume,
      askEnabled: jumpPromptEnabled,
    )) {
      final choice = await showJumpPrompt(contextOf(), reading: reading);
      if (choice == null || !mounted) {
        // dismissed — open nothing
        attempt.settle(DetailFunnelOutcome.cancelled);
        return;
      }
      peek = choice == JumpChoice.peek;
    }

    // Reading types never touch the player — route to the reader instead.
    // Both tap paths (Play button + episode-row onTap) call this same
    // function, so gating it here covers both in one place. Safety-critical:
    // a manga/novel title must never try to resolve video sources. Checks
    // BOTH the loaded detail's type and the search-result item's type —
    // provider JSON isn't normalized, so a source that disagrees between the
    // two still can't reach the player.
    final t = detail.type;
    final it = itemOf().type;
    if (t == ProviderType.novel ||
        t == ProviderType.manga ||
        it == ProviderType.novel ||
        it == ProviderType.manga) {
      // Same auto-add as the video path below — reading titles route out
      // through this early return, so without this they never got it.
      if (sl<AuthCubit>().state.isLoggedIn &&
          sl<PlaybackPrefs>().autoAddToMyList &&
          !IncognitoMode.on) {
        // Saved copy carries the detail's explicit year/adult
        // evidence when the tapped row had none. Already listed:
        // add() only heals that evidence — status stays as the
        // user left it, never reset to Watching by a play.
        final saveItem = itemOf().withDetailReleaseYear(detail);
        final alreadyListed = myList.contains(itemOf());
        myList.add(saveItem);
        if (!alreadyListed) {
          listStatus.setStatus(saveItem, WatchStatus.watching);
        }
      }
      openReader(episodes, index, detail, peek: peek);
      attempt.settle(DetailFunnelOutcome.success);
      return;
    }

    // Auto-add this title to My List (as Watching) on play, if the user opted
    // in — mirrors the tracker auto-scrobble. Skipped in incognito and when it's
    // already listed; fire-and-forget so it never delays playback.
    if (sl<AuthCubit>().state.isLoggedIn &&
        sl<PlaybackPrefs>().autoAddToMyList &&
        !IncognitoMode.on) {
      // Already listed: add() heals year/adult evidence only;
      // the user's status is not reset by playing.
      final saveItem = itemOf().withDetailReleaseYear(detail);
      final alreadyListed = myList.contains(itemOf());
      myList.add(saveItem);
      if (!alreadyListed) {
        listStatus.setStatus(saveItem, WatchStatus.watching);
      }
    }

    // The player uses these counts to offer its own version switch.
    final available = <String>[
      if ((detail.subCount ?? 0) > 0) 'sub',
      if ((detail.dubCount ?? 0) > 0) 'dub',
    ];
    final availableCategories = available.isEmpty ? [category] : available;

    // Titles with a picker launch the version shown in the episode list.
    final preferred =
        sl<TitlePrefsStore>().category(itemOf().sourceId, ShowUrl(itemOf().url)) ??
        sl<PlaybackPrefs>().defaultCategory;
    final launchCategory =
        !showSubDubFor(detail) && availableCategories.contains(preferred)
        ? preferred
        : category;

    // Scrobble ids. A movie-typed title from a movie source (e.g. MovieBox) may
    // actually be anime — resolve its MAL id here so AniList/MAL scrobble. We
    // await the detail's in-flight promotion (started on load); if Play beat it,
    // resolve inline. Best-effort — a miss just leaves it a movie.
    var malId = detail.malId ?? itemOf().malId;
    var scrobbleTitle = detail.type == ProviderType.anime ? detail.title : null;
    if (malId == null && detail.type == ProviderType.movie) {
      try {
        final promoted =
            await (contextOf().read<DetailCubit>().animePromotion ??
                sl<MetadataEnrichment>().promoteMovieToAnimeMalId(detail));
        if (promoted != null) {
          malId = MalId(promoted);
          scrobbleTitle = detail.title;
        }
      } catch (_) {
        /* leave as a movie */
      }
    }
    if (!mounted) {
      attempt.settle(DetailFunnelOutcome.cancelled);
      return;
    }

    Navigator.of(contextOf())
        .pushPlayer<void>(PlayerRouteArgs(builder: (_) => PlayerScreen(
              playerOverride: playerOverride?.package,
              initialSource: initialSource,
              sourceId: itemOf().sourceId,
              episodes: episodes,
              startIndex: index,
              resume: sl<ResumeStore>(),
              resolveSources: (u) => sl<CatalogueRepository>().sources(
                u,
                sourceId: itemOf().sourceId,
                fast: true,
              ),
              // The resolve above returns on the first usable link so playback
              // starts fast; the remaining mirrors keep resolving natively. This
              // lets the Sources sheet pick them up once they land.
              pollSources: (u) => sl<CatalogueRepository>().polledSources(
                u,
                sourceId: itemOf().sourceId,
              ),
              history: sl<WatchHistory>(),
              showTitle: detail.title,
              showGenres: detail.genres.isNotEmpty
                  ? detail.genres
                  : itemOf().genres,
              showIsAdult: detail.isAdult || itemOf().isAdult,
              showDescription: detail.description,
              cover: detail.cover ?? itemOf().cover,
              loadingLogo: logoUrl() ?? itemOf().titleLogo,
              loadingBackdrop: detail.banner ?? itemOf().banner,
              coverHeaders: detail.coverHeaders ?? itemOf().coverHeaders,
              showUrl: ShowUrl(itemOf().url),
              downloadShowId: ShowId(itemOf().id),
              category: launchCategory,
              malId: malId,
              scrobbleTitle: scrobbleTitle,
              tmdbId: detail.tmdbId ?? itemOf().tmdbId,
              tmdbIsTv: detail.tmdbIsTv,
              imdbId: detail.imdbId ?? itemOf().imdbId,
              availableCategories: availableCategories,
              peek: peek,
              isMovie: detail.isFilm,
            ), nativeHandoff: Platform.isAndroid &&
                stremioPlayerPackage(
                      itemOf().sourceId,
                      initialSource,
                      playerOverride?.package ??
                          sl<PlaybackPrefs>().externalPlayerPackage,
                    ) ==
                    PlaybackPrefs.androidPlayerId))
        // Same reason as the reader's [refreshAfterReading]: ResumeStore has no
        // change notification and this push was fire-and-forget, so a finished
        // episode stayed un-greyed until something else rebuilt the screen.
        //
        // Unlike the reader there is no key mismatch here — the player writes
        // under (item.sourceId, item.url) and the list reads the same pair — so
        // this is the whole fix. The list is a SliverList.builder, so the
        // rebuild touches the visible rows, not the full episode count.
        .then(refreshAfterReading);
    // The push call returned without throwing: the player route
    // accepted the handoff. A synchronous throw above settles
    // failure alone in the wrapper instead.
    attempt.settle(DetailFunnelOutcome.success);
  }

  /// Asks every installed source for this episode and shows them answering.
  /// True once the viewer has picked one that can play it.
  ///
  /// A sheet rather than a spinner: the sweep takes seconds on a real library,
  /// and if someone is going to wait they should see who is being asked, which
  /// sources have it, and get to take one — rather than watch a spinner and be
  /// handed whichever source happened to answer first.
  Future<bool> sweepForEpisode(Episode ep) async {
    final picked = await showEpisodeSourcesSheet(contextOf(), episode: ep);
    if (picked == null || !mounted) return false;
    // Hand the resolver the result the sheet already has, so opening the
    // player doesn't repeat the work the viewer just watched happen.
    await sl<PlaybackResolver>().useProbed(EpisodeUrl(ep.url), picked);
    return mounted;
  }

  /// Routes a reading-type title (manga/novel) to its reader instead of the
  /// player. [chapters] mirrors [openPlayer]'s `episodes` list; [index] is
  /// the tapped/resume chapter. Prefers `detail.type`; falls back to
  /// `itemOf().type` for the disagreeing-provider-JSON case the guard
  /// above also covers, so a mismatch still lands on the right reader

  void openReader(
    List<Episode> chapters,
    int index,
    MediaDetail detail, {
    bool peek = false,
  }) {
    final readingType =
        (detail.type == ProviderType.novel || detail.type == ProviderType.manga)
        ? detail.type
        : itemOf().type;
    switch (readingType) {
      case ProviderType.novel:
        Navigator.of(contextOf())
            .pushReader<void>(PageBuilderRouteArgs(builder: (_) => NovelReaderScreen(
                  sourceId: SourceId(readingSourceIdOf(detail)),
                  // item.id, NOT detail.id: the chapter list and the action
                  // sheet both read this title's marks under item.id, so writing
                  // them under the source's own id put them where nothing looks.
                  // In Z Mode the two differ (canonical `mal:…` vs the matched
                  // source's show id), which is why a chapter dimmed on some
                  // titles and never on others.
                  showId: ShowId(itemOf().id),
                  showUrl: ShowUrl(itemOf().url),
                  showTitle: detail.title,
                  cover: detail.cover ?? itemOf().cover,
                  chapters: chapters,
                  startIndex: index,
                  malId: detail.malId ?? itemOf().malId,
                  peek: peek,
                )))
            .then(refreshAfterReading);
        return;
      case ProviderType.manga:
        Navigator.of(contextOf())
            .pushReader<void>(PageBuilderRouteArgs(builder: (_) => MangaReaderScreen(
                  sourceId: SourceId(readingSourceIdOf(detail)),
                  // item.id, NOT detail.id: the chapter list and the action
                  // sheet both read this title's marks under item.id, so writing
                  // them under the source's own id put them where nothing looks.
                  // In Z Mode the two differ (canonical `mal:…` vs the matched
                  // source's show id), which is why a chapter dimmed on some
                  // titles and never on others.
                  showId: ShowId(itemOf().id),
                  showUrl: ShowUrl(itemOf().url),
                  showTitle: detail.title,
                  cover: detail.cover ?? itemOf().cover,
                  chapters: chapters,
                  startIndex: index,
                  malId: detail.malId ?? itemOf().malId,
                  peek: peek,
                )))
            .then(refreshAfterReading);
        return;
      case ProviderType.anime:
      case ProviderType.movie:
        return; // unreachable — openPlayer only calls this for reading types
    }
  }

  /// Push the in-app trailer player for a resolved YouTube id.
  void openTrailer(VideoId videoId) {
    Navigator.of(
      contextOf(),
    ).pushTrailer<void>(TrailerRouteArgs(videoId: videoId));
  }
}
